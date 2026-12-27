require "rubygems/version"
require "rubygems/requirement"
require "rubygems/dependency"
require "rubygems/platform"
require "rubygems/errors"
require "rubygems/deprecate"
require "rubygems/basic_specification"
require "rubygems/specification_record"
require "rubygems/name_tuple"

module Gem
  class Specification < BasicSpecification
    NONEXISTENT_SPECIFICATION_VERSION = -1

    CURRENT_SPECIFICATION_VERSION = 4

    SPECIFICATION_VERSION_HISTORY = {
      -1 => ["(RubyGems versions up to and including 0.7 did not have versioned specifications)"],
      1 => [
        'Deprecated "test_suite_file" in favor of the new, but equivalent, "test_files"',
        '"test_file=x" is a shortcut for "test_files=[x]"',
      ],
      2 => [
        'Added "required_rubygems_version"',
        "Now forward-compatible with future versions",
      ],
      3 => [
        "Added Fixnum validation to the specification_version",
      ],
      4 => [
        "Added sandboxed freeform metadata to the specification version.",
      ],
    }.freeze

    MARSHAL_FIELDS = {
      -1 => 16,
      1 => 16,
      2 => 16,
      3 => 17,
      4 => 18,
    }.freeze

    today = Time.now.utc
    TODAY = Time.utc(today.year, today.month, today.day)

    @load_cache = {}
    @load_cache_mutex = Thread::Mutex.new

    VALID_NAME_PATTERN = /\A[a-zA-Z0-9\.\-\_]+\z/

    @@required_attributes = [:rubygems_version,
                             :specification_version,
                             :name,
                             :version,
                             :date,
                             :summary,
                             :require_paths]

    @@default_value = {
      authors: [],
      autorequire: nil,
      bindir: "bin",
      cert_chain: [],
      date: nil,
      dependencies: [],
      description: nil,
      email: nil,
      executables: [],
      extensions: [],
      extra_rdoc_files: [],
      files: [],
      homepage: nil,
      licenses: [],
      metadata: {},
      name: nil,
      platform: Gem::Platform::RUBY,
      post_install_message: nil,
      rdoc_options: [],
      require_paths: ["lib"],
      required_ruby_version: Gem::Requirement.default,
      required_rubygems_version: Gem::Requirement.default,
      requirements: [],
      rubygems_version: Gem::VERSION,
      signing_key: nil,
      specification_version: CURRENT_SPECIFICATION_VERSION,
      summary: nil,
      test_files: [],
      version: nil,
    }.freeze

    INITIALIZE_CODE_FOR_DEFAULTS = {}

    @@default_value.each do |k, v|
      INITIALIZE_CODE_FOR_DEFAULTS[k] = case v
                                        when [], {}, true, false, nil, Numeric, Symbol
                                          v.inspect
                                        when String
                                          v.dump
                                        else
                                          "default_value(:#{k}).dup"
      end
    end

    @@attributes = @@default_value.keys.sort_by(&:to_s)
    @@array_attributes = @@default_value.select { |_k, v| v.is_a?(Array) }.keys
    @@nil_attributes, @@non_nil_attributes = @@default_value.keys.partition do |k|
      @@default_value[k].nil?
    end

    NOT_FOUND = Struct.new(:to_spec, :this).new
    deprecate_constant :NOT_FOUND

    REMOVED_METHODS = [:rubyforge_project=, :mark_version].freeze

    RECORD_IVARS = %w[name content_address summary description authors email homepage licenses metadata executables extensions bindir full_require_paths full_gem_path gem_dir gems_dir base_dir spec_dir spec_file extension_dir extensions_dir loaded_from bin_dir post_install_message requirements rdoc_options extra_rdoc_files autorequire rubygems_version specification_version].freeze

    def removed_method_calls
      @removed_method_calls ||= []
    end

    attr_accessor :name

    attr_reader :version

    attr_reader :summary

    def files
      raise_if_recorded(:files)
      @files = [@files,
                @test_files,
                add_bindir(@executables),
                @extra_rdoc_files,
                @extensions].flatten.compact.uniq.sort
    end

    def authors=(value)
      @authors = Array(value).flatten.grep(String)
    end

    attr_reader :required_ruby_version

    attr_reader :description

    attr_accessor :email

    attr_accessor :homepage

    def license=(o)
      self.licenses = [o]
    end

    def licenses=(licenses)
      @licenses = Array licenses
    end

    attr_accessor :metadata

    attr_accessor :content_address

    def author=(o)
      self.authors = [o]
    end

    attr_accessor :bindir

    def cert_chain
      raise_if_recorded(:cert_chain)
      @cert_chain
    end

    attr_writer :cert_chain

    attr_accessor :post_install_message

    def platform=(platform)
      @original_platform = platform

      case platform
      when Gem::Platform::CURRENT then
        @new_platform = Gem::Platform.local
        @original_platform = @new_platform.to_s

      when Gem::Platform then
        @new_platform = platform

      when nil, Gem::Platform::RUBY then
        @new_platform = Gem::Platform::RUBY

      when "mswin32" then
        @new_platform = Gem::Platform.new "x86-mswin32"

      when "i586-linux" then
        @new_platform = Gem::Platform.new "x86-linux"

      when "powerpc-darwin" then
        @new_platform = Gem::Platform.new "ppc-darwin"

      else
        @new_platform = Gem::Platform.new platform
      end

      @platform = @new_platform.to_s
    end

    def require_paths=(val)
      @require_paths = Array(val)
    end

    attr_reader :required_rubygems_version

    attr_accessor :signing_key

    def add_development_dependency(gem, *requirements) = add_dependency_with_type(gem, :development, requirements)

    def add_dependency(gem, *requirements)
      if requirements.uniq.size != requirements.size
        warn "WARNING: duplicated #{gem} dependency #{requirements}"
      end

      add_dependency_with_type(gem, :runtime, requirements)
    end

    def ruby_abi = Gem::ContentAddress.ruby_abi_for(required_ruby_version)

    def executables
      @executables ||= []
    end

    def extensions
      @extensions ||= []
    end

    def extra_rdoc_files
      @extra_rdoc_files ||= []
    end

    def installed_by_version
      @installed_by_version ||= Gem::Version.new(0)
    end

    def installed_by_version=(version)
      @installed_by_version = Gem::Version.new version
    end

    def rdoc_options
      @rdoc_options ||= []
    end

    LATEST_RUBY_WITHOUT_PATCH_VERSIONS = Gem::Version.new("2.1")

    def required_ruby_version=(req)
      @required_ruby_version = Gem::Requirement.create req

      @required_ruby_version.requirements.map! do |op, v|
        if v >= LATEST_RUBY_WITHOUT_PATCH_VERSIONS && v.release.segments.size == 4
          [op == "~>" ? "=" : op, Gem::Version.new(v.segments.tap { it.delete_at(3) }.join("."))]
        else
          [op, v]
        end
      end
    end

    def required_rubygems_version=(req)
      @required_rubygems_version = Gem::Requirement.create req
    end

    def requirements
      @requirements ||= []
    end

    def test_files=(files)
      @test_files = Array files
    end

    attr_accessor :rubygems_version

    def extensions_dir
      @extensions_dir ||= super
    end

    attr_accessor :activated

    alias_method :activated?, :activated

    attr_accessor :autorequire

    attr_writer :original_platform

    attr_accessor :specification_version

    def self.clear_load_cache
      @load_cache_mutex.synchronize do
        @load_cache.clear
      end
    end

    private_class_method :clear_load_cache

    def self.gem_path = Gem.path

    private_class_method :gem_path

    def self._resort!(specs)
      specs.sort! do |a, b|
        names = a.name <=> b.name
        next names if names.nonzero?
        versions = b.version <=> a.version
        next versions if versions.nonzero?
        platforms = Gem::Platform.sort_priority(b.platform) <=> Gem::Platform.sort_priority(a.platform)
        next platforms if platforms.nonzero?
        default_gem = a.default_gem_priority <=> b.default_gem_priority
        next default_gem if default_gem.nonzero?
        a.base_dir_priority(gem_path) <=> b.base_dir_priority(gem_path)
      end
    end

    def self.array_attributes = @@array_attributes.dup

    def self.attribute_names = @@attributes.dup

    def self._latest_specs(specs, prerelease = false)
      result = {}

      specs.reverse_each do |spec|
        unless prerelease
          next if spec.version.prerelease?
        end
        result[spec.name] = spec
      end

      result.flat_map(&:last).sort_by(&:name)
    end

    def self.load(file)
      return unless file

      spec = @load_cache_mutex.synchronize { @load_cache[file] }
      return spec if spec

      return unless File.file?(file)

      code = Gem.open_file(file, "r:UTF-8:-", &:read)

      begin
        spec = eval code, binding, file

        if Gem::Specification === spec
          spec.loaded_from = File.expand_path file.to_s
          @load_cache_mutex.synchronize do
            prev = @load_cache[file]
            if prev
              spec = prev
            else
              @load_cache[file] = spec
            end
          end
          return spec
        end

        warn "[#{file}] isn't a Gem::Specification (#{spec.class} instead)."
      rescue SignalException, SystemExit
        raise
      rescue SyntaxError, StandardError => e
        warn "Invalid gemspec in [#{file}]: #{e}"
      end

      nil
    end

    def self.non_nil_attributes = @@non_nil_attributes.dup

    def self.normalize_yaml_input(input)
      result = input.respond_to?(:read) ? input.read : input
      result = "--- " + result unless result.start_with?("--- ")
      result = result.dup
      result.gsub!(/ !!null \n/, " \n")
      result.gsub!(/^(date: \d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d+?)Z/, '\1 Z')
      result
    end

    def self.required_attribute?(name)
      @@required_attributes.include? name.to_sym
    end

    def self.required_attributes = @@required_attributes.dup

    def self.unresolved_deps
      @unresolved_deps ||= Hash.new { |h, n| h[n] = Gem::Dependency.new n }
    end

    def <=>(other) = sort_obj <=> other.sort_obj

    def ==(other)
      self.class === other &&
        name == other.name &&
        version == other.version &&
        platform == other.platform &&
        content_address == other.content_address
    end

    def abbreviate
      self.files = []
      self.test_files = []
      self.rdoc_options = []
      self.extra_rdoc_files = []
      self.cert_chain = []
    end

    def sanitize
      self.summary              = sanitize_string(summary)
      self.description          = sanitize_string(description)
      self.post_install_message = sanitize_string(post_install_message)
      self.authors              = authors.collect { sanitize_string(it) }
    end

    def sanitize_string(string)
      return string unless string

      string.to_s
    end

    def add_bindir(executables)
      return nil if executables.nil?

      if @bindir
        Array(executables).map { File.join(@bindir, it) }
      else
        executables
      end
    rescue StandardError
      nil
    end

    def add_dependency_with_type(dependency, type, requirements)
      requirements = if requirements.empty?
        Gem::Requirement.default
      else
        requirements.flatten
      end

      unless dependency.respond_to?(:name) &&
             dependency.respond_to?(:requirement)
        dependency = Gem::Dependency.new(dependency.to_s, requirements, type)
      end

      dependencies << dependency
    end

    private :add_dependency_with_type

    alias_method :add_runtime_dependency, :add_dependency

    def author = (val = authors) && val.first

    def authors
      @authors ||= []
    end

    def bin_dir
      @bin_dir ||= File.join gem_dir, bindir
    end

    def bin_file(name)
      File.join bin_dir, name
    end

    def build_info_dir
      File.join base_dir, "build_info"
    end

    def build_info_file
      File.join build_info_dir, "#{full_name}.info"
    end

    def cache_dir
      File.join base_dir, "cache"
    end

    def cache_file
      File.join cache_dir, "#{full_name}.gem"
    end

    def date
      @date ||= Time.utc(*Gem.source_date_epoch.utc.to_a[3..5].reverse)
    end

    DateLike = Object.new

    def DateLike.===(obj) = defined?(::Date) && Date === obj

    DateTimeFormat =
      /\A
       (\d{4})-(\d{2})-(\d{2})
       (\s+ \d{2}:\d{2}:\d{2}\.\d+ \s* (Z | [-+]\d\d:\d\d) )?
       \Z/x

    def date=(date)
      @date = case date
              when String then
                if DateTimeFormat =~ date
                  Time.utc($1.to_i, $2.to_i, $3.to_i)
                else
                  raise(Gem::InvalidSpecificationException,
                        "invalid date format in specification: #{date.inspect}")
                end
              when Time, DateLike then
                Time.utc(date.year, date.month, date.day)
              else
                TODAY
      end
    end

    def default_value(name) = @@default_value[name]

    def dependencies
      @dependencies ||= []
    end

    def description=(str)
      @description = str.to_s
    end

    def development_dependencies = dependencies.select { it.type == :development }

    def doc_dir(type = nil)
      @doc_dir ||= File.join base_dir, "doc", full_name

      if type
        File.join @doc_dir, type
      else
        @doc_dir
      end
    end

    def eql?(other) = self.class === other && same_attributes?(other)

    def executable = (val = executables) && val.first

    def executable=(o)
      self.executables = [o]
    end

    def executables=(value)
      @executables = Array(value)
    end

    def extensions=(extensions)
      @extensions = Array extensions
    end

    def extra_rdoc_files=(files)
      @extra_rdoc_files = Array files
    end

    def file_name = "#{full_name}.gem"

    def files=(files)
      @files = Array files
    end

    def for_cache
      spec = dup

      spec.files = nil
      spec.test_files = nil

      spec
    end

    def gem_dir = super

    def gems_dir
      @gems_dir ||= File.join(base_dir, "gems")
    end

    def has_unit_tests? = !test_files.empty?

    alias_method :has_test_suite?, :has_unit_tests?

    def hash = [name, version, platform, content_address].hash

    eval <<-RUBY, binding, __FILE__, __LINE__ + 1
      def set_nil_attributes_to_nil
        #{@@nil_attributes.map { "@#{it} = nil" }.join "; "}
      end
      private :set_nil_attributes_to_nil

      def set_not_nil_attributes_to_default_values
        #{@@non_nil_attributes.map { "@#{it} = #{INITIALIZE_CODE_FOR_DEFAULTS[it]}" }.join ";"}
      end
      private :set_not_nil_attributes_to_default_values
    RUBY

    def initialize(name = nil, version = nil)
      super()
      @gems_dir              = nil
      @base_dir              = nil
      @loaded = false
      @activated = false
      @loaded_from = nil
      @original_platform = nil
      @installed_by_version = nil
      @content_address = nil

      set_nil_attributes_to_nil
      set_not_nil_attributes_to_default_values

      @new_platform = Gem::Platform::RUBY

      self.name = name if name
      self.version = version if version

      if (platform = Gem.platforms.last) && platform != Gem::Platform::RUBY && platform != Gem::Platform.local
        self.platform = platform
      end

      yield self if block_given?
    end

    def initialize_copy(other_spec)
      self.class.array_attributes.each do |name|
        name = :"@#{name}"
        next unless other_spec.instance_variable_defined? name

        begin
          val = other_spec.instance_variable_get(name)
          if val
            instance_variable_set name, val.dup
          end
        rescue TypeError
          e = Gem::FormatException.new \
            "#{full_name} has an invalid value for #{name}"

          e.file_path = loaded_from
          raise e
        end
      end

      @required_ruby_version = other_spec.required_ruby_version.dup
      @required_rubygems_version = other_spec.required_rubygems_version.dup
    end

    def base_dir
      return Gem.dir unless loaded_from

      @base_dir ||= if default_gem? || loaded_from_abi_scoped_spec_dir?
        File.dirname File.dirname File.dirname loaded_from
      else
        File.dirname File.dirname loaded_from
      end
    end

    def loaded_from_abi_scoped_spec_dir?
      !loaded_from.nil? &&
        Gem::SpecificationRecord.abi_scoped_spec_dir?(File.dirname(loaded_from))
    end

    private :loaded_from_abi_scoped_spec_dir?

    def inspect
      if $DEBUG
        super
      else
        "#{super[0..-2]} #{full_name}>"
      end
    end

    def license = licenses.first

    def licenses
      @licenses ||= []
    end

    def internal_init
      super
      @bin_dir       = nil
      @doc_dir       = nil
      @ri_dir        = nil
      @spec_dir      = nil
      @spec_file     = nil
    end

    def method_missing(sym, *a, &b)
      if REMOVED_METHODS.include?(sym)
        removed_method_calls << sym
        return
      end

      if @specification_version > CURRENT_SPECIFICATION_VERSION &&
         sym.to_s.end_with?("=")
        warn "ignoring #{sym} loading #{full_name}" if $DEBUG
      else
        super
      end
    end

    def normalize
      if defined?(@extra_rdoc_files) && @extra_rdoc_files
        @extra_rdoc_files.uniq!
        @files ||= []
        @files.concat(@extra_rdoc_files)
      end

      @files            = @files.uniq.sort if @files
      @extensions       = @extensions.uniq.sort if @extensions
      @test_files       = @test_files.uniq.sort if @test_files
      @executables      = @executables.uniq.sort if @executables
      @extra_rdoc_files = @extra_rdoc_files.uniq.sort if @extra_rdoc_files
    end

    def name_tuple
      Gem::NameTuple.new name, version, original_platform, content_address: content_address
    end

    def original_name
      if platform == Gem::Platform::RUBY || platform.nil?
        "#{@name}-#{@version}"
      else
        "#{@name}-#{@version}-#{@original_platform}"
      end
    end

    def original_platform
      @original_platform ||= platform
    end

    def platform
      @new_platform ||= Gem::Platform::RUBY
    end

    def rdoc_options=(options)
      @rdoc_options = Array(options).flat_map do |opt|
        opt.is_a?(Hash) ? opt.to_a.flatten.map(&:to_s) : opt
      end
    end

    def require_path = (val = require_paths) && val.first

    def require_path=(path)
      self.require_paths = Array(path)
    end

    def requirements=(req)
      @requirements = Array req
    end

    def respond_to_missing?(m, include_private = false) = false

    def ri_dir
      @ri_dir ||= File.join base_dir, "ri", full_name
    end

    def ruby_code(obj)
      case obj
      when String             then obj.dump + ".freeze"
      when Array              then "[" + obj.map { ruby_code it }.join(", ") + "]"
      when Hash               then
        seg = obj.keys.sort.map { "#{it.to_s.dump} => #{obj[it].to_s.dump}" }
        "{ #{seg.join(", ")} }"
      when Gem::Version       then ruby_code(obj.to_s)
      when DateLike           then obj.strftime("%Y-%m-%d").dump
      when Time               then obj.strftime("%Y-%m-%d").dump
      when Numeric            then obj.inspect
      when true, false, nil   then obj.inspect
      when Gem::Platform      then "Gem::Platform.new(#{ruby_code obj.to_a})"
      when Gem::Requirement   then
        list = obj.as_list
        "Gem::Requirement.new(#{ruby_code(list.size == 1 ? obj.to_s : list)})"
      else raise Gem::Exception, "ruby_code case not handled: #{obj.class}"
      end
    end

    private :ruby_code

    def runtime_dependencies = dependencies.select(&:runtime?)

    def same_attributes?(spec)
      @@attributes.all? { |name, _default| send(name) == spec.send(name) } &&
        content_address == spec.content_address
    end

    private :same_attributes?

    def satisfies_requirement?(dependency)
      @name == dependency.name &&
        dependency.requirement.satisfied_by?(@version)
    end

    def sort_obj = [@name, @version, Gem::Platform.sort_priority(@new_platform)]

    def source = Gem::Source::Installed.new

    def spec_dir
      @spec_dir ||= if loaded_from && Gem::ContentAddress.content_addressed?(self)
        File.dirname loaded_from
      else
        Gem::SpecificationRecord.specification_dir_for(self, base_dir)
      end
    end

    def spec_file
      @spec_file ||= File.join spec_dir, "#{full_name}.gemspec"
    end

    def spec_name = "#{full_name}.gemspec"

    def summary=(str)
      @summary = str.to_s.strip.
        gsub(/(\w-)\n[ \t]*(\w)/, '\1\2').gsub(/\n[ \t]*/, " ")
    end

    def test_file = (val = test_files) && val.first

    def test_file=(file)
      self.test_files = [file]
    end

    def test_files
      raise_if_recorded(:test_files)
      if defined? @test_suite_file
        @test_files = [@test_suite_file].flatten
        @test_suite_file = nil
      end
      if defined?(@test_files) && @test_files
        @test_files
      else
        @test_files = []
      end
    end

    def to_ruby
      content_addressed = Gem::ContentAddress.content_addressed?(self)
      gem_suffix = content_addressed ? content_address : platform
      result = []
      result << "# -*- encoding: utf-8 -*-"
      result << "#{Gem::StubSpecification::PREFIX}#{name} #{version} #{gem_suffix} #{raw_require_paths.join("\0")}"
      result << "#{Gem::StubSpecification::PREFIX}#{extensions.join "\0"}" unless
        extensions.empty?
      result << "#{Gem::StubSpecification::TARGET_PREFIX}platform=#{platform}" if content_addressed
      result.each do |line|
        raise Gem::Exception, "stub line #{line.dump} contains a newline" if line.include?("\n")
      end
      result << nil
      result << "Gem::Specification.new do |s|"

      result << "  s.name = #{ruby_code name}"
      result << "  s.version = #{ruby_code version}"
      unless platform.nil? || platform == Gem::Platform::RUBY
        result << "  s.platform = #{ruby_code original_platform}"
      end
      result << "  s.content_address = #{ruby_code content_address} if s.respond_to? :content_address=" if content_addressed
      result << ""

      result << "  s.required_rubygems_version = #{ruby_code required_rubygems_version} if s.respond_to? :required_rubygems_version="

      if metadata && !metadata.empty?
        result << "  s.metadata = #{ruby_code metadata} if s.respond_to? :metadata="
      end
      result << "  s.require_paths = #{ruby_code raw_require_paths}"

      handled = [
        :dependencies,
        :name,
        :platform,
        :require_paths,
        :required_rubygems_version,
        :specification_version,
        :version,
        :metadata,
        :signing_key,
      ]

      @@attributes.each do |attr_name|
        next if handled.include? attr_name
        current_value = send(attr_name)
        if current_value != default_value(attr_name) || self.class.required_attribute?(attr_name)
          result << "  s.#{attr_name} = #{ruby_code current_value}"
        end
      end

      if String === signing_key
        result << "  s.signing_key = #{ruby_code signing_key}"
      end

      if @installed_by_version
        result << nil
        result << "  s.installed_by_version = #{ruby_code Gem::VERSION}"
      end

      unless dependencies.empty?
        unless Integer === specification_version
          raise Gem::Exception, "invalid specification_version: #{specification_version.inspect}"
        end

        result << nil
        result << "  s.specification_version = #{specification_version}"
        result << nil

        dependencies.each do |dep|
          dep.instance_variable_set :@type, :runtime if dep.type.nil?
          unless Gem::Dependency::TYPES.include?(dep.type)
            raise Gem::Exception, "invalid dependency type: #{dep.type.inspect}"
          end
          result << "  s.add_#{dep.type}_dependency(#{ruby_code dep.name}, #{ruby_code dep.requirements_list})"
        end
      end

      result << "end"
      result << nil

      result.join "\n"
    end

    def to_ruby_for_cache = for_cache.to_ruby

    def to_s = "#<Gem::Specification name=#{@name} version=#{@version}>"

    def keep_only_files_and_directories
      @executables.delete_if      { File.directory?(File.join(@bindir, it)) }
      @extensions.delete_if       { File.directory?(it) && !File.symlink?(it) }
      @extra_rdoc_files.delete_if { File.directory?(it) && !File.symlink?(it) }
      @files.delete_if            { File.directory?(it) && !File.symlink?(it) }
      @test_files.delete_if       { File.directory?(it) && !File.symlink?(it) }
    end

    def version=(version)
      @version = version.nil? ? version : Gem::Version.create(version)
    end

    def stubbed? = false

    def reset_nil_attributes_to_default
      nil_attributes = self.class.non_nil_attributes.find_all do |name|
        !instance_variable_defined?("@#{name}") || instance_variable_get("@#{name}").nil?
      end

      nil_attributes.each do |attribute|
        default = default_value attribute

        value = case default
                when Time, Numeric, Symbol, true, false, nil then default
                else default.dup
        end

        instance_variable_set "@#{attribute}", value
      end

      @installed_by_version ||= nil

      nil
    end

    def flatten_require_paths
      return unless raw_require_paths.first.is_a?(Array)

      warn "#{name} #{version} includes a gemspec with `require_paths` set to an array of arrays. Newer versions of this gem might've already fixed this"
      raw_require_paths.flatten!
    end

    def raw_require_paths = @require_paths

    def _dump(limit)
      Marshal.dump [
        @rubygems_version,
        @specification_version,
        @name,
        @version,
        date,
        @summary,
        @required_ruby_version,
        @required_rubygems_version,
        @original_platform,
        @dependencies,
        "",
        @email,
        @authors,
        @description,
        @homepage,
        true,
        @new_platform,
        @licenses,
        @metadata,
      ]
    end

    def build_args
      if File.exist? build_info_file
        build_info = File.readlines build_info_file
        build_info = build_info.map(&:strip)
        build_info.delete ""
        build_info
      else
        []
      end
    end

    def conflicts
      conflicts = {}
      runtime_dependencies.each do |dep|
        spec = Gem.loaded_specs[dep.name]
        if spec && !spec.satisfies_requirement?(dep)
          (conflicts[spec] ||= []) << dep
        end
      end
      env_req = Gem.env_requirement(name)
      (conflicts[self] ||= []) << env_req unless env_req.satisfied_by? version
      conflicts
    end

    def conflicts_when_loaded_with?(list_of_specs)
      result = list_of_specs.any? do |spec|
        spec.runtime_dependencies.any? { (it.name == name) && !satisfies_requirement?(it) }
      end
      result
    end

    def has_conflicts?
      return true unless Gem.env_requirement(name).satisfied_by?(version)
      runtime_dependencies.any? do |dep|
        spec = Gem.loaded_specs[dep.name]
        spec && !spec.satisfies_requirement?(dep)
      end
    rescue ArgumentError => e
      raise e, "#{name} #{version}: #{e.message}"
    end

    def raise_if_conflicts
      if has_conflicts?
        raise Gem::ConflictError.new self, conflicts
      end
    end

    def dependent_gems(check_dev = true)
      out = []
      Gem::Specification.each do |spec|
        deps = check_dev ? spec.dependencies : spec.runtime_dependencies
        deps.each do |dep|
          next unless satisfies_requirement?(dep)
          sats = []
          find_all_satisfiers(dep) do |sat|
            sats << sat
          end
          out << [spec, dep, sats]
        end
      end
      out
    end

    def dependent_specs = runtime_dependencies.flat_map(&:to_specs)

    def find_all_satisfiers(dep)
      Gem::Specification.each do |spec|
        yield spec if spec.satisfies_requirement? dep
      end
    end

    private :find_all_satisfiers

    def lib_files
      raise_if_recorded(:files)
      @files.select do |file|
        require_paths.any? do |path|
          file.start_with? path
        end
      end
    end

    def missing_extensions?
      return false if RUBY_ENGINE == "jruby"
      return false if extensions.empty?
      return false if default_gem?
      return false if File.exist? gem_build_complete_path
      true
    end

    def pretty_print(q)
      q.group 2, "Gem::Specification.new do |s|", "end" do
        q.breakable

        attributes = @@attributes - [:name, :version]
        attributes.unshift :installed_by_version
        attributes.unshift :version
        attributes.unshift :name

        attributes.each do |attr_name|
          current_value = send attr_name
          current_value = current_value.sort if [:files, :test_files].include? attr_name
          next unless current_value != default_value(attr_name) ||
                      self.class.required_attribute?(attr_name)

          q.text "s.#{attr_name} = "

          if attr_name == :date
            current_value = current_value.utc

            q.text "Time.utc(#{current_value.year}, #{current_value.month}, #{current_value.day})"
          else
            q.pp current_value
          end

          q.breakable
        end
      end
    end

    def traverse(trail = [], visited = {}, &block)
      trail.push(self)
      begin
        runtime_dependencies.each do |dep|
          dep.matching_specs(true).each do |dep_spec|
            next if visited.key?(dep_spec)
            visited[dep_spec] = true
            trail.push(dep_spec)
            begin
              result = block[self, dep, dep_spec, trail]
            ensure
              trail.pop
            end
            next if result == :next
            spec_name = dep_spec.name
            dep_spec.traverse(trail, visited, &block) unless
              trail.any? { it.name == spec_name }
          end
        end
      ensure
        trail.pop
      end
    end

    def validate(packaging = true, strict = false)
      normalize

      validation_policy = Gem::SpecificationPolicy.new(self)
      validation_policy.packaging = packaging
      validation_policy.validate(strict)
    end

    def validate_for_resolution = Gem::SpecificationPolicy.new(self).validate_for_resolution

    def to_spec
      @to_spec ||= @stub ? self.class.from_record(@record.merge("stub" => false, "activated" => false)) : self
    end

    def raise_if_recorded(reader)
      raise NotImplementedError, "Gem::Specification##{reader} of a spec in rubygems.literals: the list is not written at bundle install" if @record
    end

    private :raise_if_recorded

    def load_record(record)
      RECORD_IVARS.each { instance_variable_set(:"@#{it}", record.fetch(it)) }
      @require_paths = record.fetch("raw_require_paths")
      @version = Gem::Version.new(record.fetch("version"))
      @new_platform = platform_of(record.fetch("platform"))
      @platform = @new_platform.to_s
      @original_platform = record.fetch("original_platform")
      @required_ruby_version = Gem::Requirement.new(*record.fetch("required_ruby_version"))
      @required_rubygems_version = Gem::Requirement.new(*record.fetch("required_rubygems_version"))
      @dependencies = record.fetch("dependencies").map { |name, requirements, type| Gem::Dependency.new(name, *requirements, type.to_sym) }
      @installed_by_version = Gem::Version.new(record.fetch("installed_by_version"))
      self.date = record.fetch("date")
      @activated = record.fetch("activated")
      @stub = record.fetch("stub")
      @record = record
      self
    end

    private :load_record

    def platform_of(string) = string == Gem::Platform::RUBY ? string : Gem::Platform.new(string)

    private :platform_of

    extend Enumerable

    class << self
      def from_record(record) = new.send(:load_record, record)

      def load_records(records)
        @all = records.map { from_record(it) }
        @by_name = @all.group_by(&:name)
      end

      def add_record(record)
        spec = from_record(record)
        @all << spec
        @by_name = @all.group_by(&:name)
        spec
      end

      def all = @all

      alias stubs all
      alias _all all

      def each(&block) = @all.each(&block)

      def all_names = @all.map(&:full_name)

      def dirs = Gem::SpecificationRecord.dirs_from(Gem.path)

      def stubs_for(name) = @by_name[name] || []

      def find_all_by_name(name, *requirements)
        requirement = Gem::Requirement.create(*requirements)
        stubs_for(name).select { requirement.satisfied_by?(it.version) }.map(&:to_spec)
      end

      def find_by_name(name, *requirements)
        dependency = Gem::Dependency.new(name, *(requirements.empty? ? Gem::Requirement.default : requirements))
        matches = find_all_by_name(name, dependency.requirement)
        if matches.empty?
          specs = stubs_for(name)
          raise Gem::MissingSpecError.new(name, dependency.requirement) if specs.empty?
          raise Gem::MissingSpecVersionError.new(name, dependency.requirement, specs)
        end
        matches.find(&:activated?) || matches.reject { it.version.prerelease? }.first || matches.first
      end

      def find_all_by_full_name(full_name) = @all.select { it.full_name == full_name }.map(&:to_spec)

      def find_by_full_name(full_name) = @all.find { it.full_name == full_name }&.to_spec

      def find_by_path(path)
        path = path.dup.freeze
        @all.find { it.contains_requirable_file?(path) }&.to_spec
      end

      def find_inactive_by_path(path) = @all.find { !it.activated? && it.contains_requirable_file?(path) }&.to_spec

      def latest_specs(prerelease = false)
        latest = {}
        @all.reverse_each do |spec|
          next if !prerelease && spec.version.prerelease?
          latest[spec.name] = spec
        end
        latest.values.sort_by(&:name)
      end

      def latest_spec_for(name) = latest_specs(true).find { it.name == name }
    end
  end
end
