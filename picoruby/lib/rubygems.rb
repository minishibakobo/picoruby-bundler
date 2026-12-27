require "rbconfig"
require "picoruby_bundler"

module Gem
  def self.read_literals(path)
    File.open(path) do |file|
      data = eval(file.gets)
      @dir = data["dir"]
      @path = data["path"]
      @default_dir = data["default_dir"]
      records = []
      while (line = file.gets)
        records << eval(line)
      end
      [data, records]
    end
  end

  data, records = read_literals(File.join(PicorubyBundler::HOME, "rubygems.literals"))
  VERSION = data["VERSION"]
  data["constants"].each { |name, value| const_set(name, value) }
  WIN_PATTERNS = data["win_patterns"].map { Regexp.new(it, Regexp::IGNORECASE) }.freeze
  LOADED_SPECS_MUTEX = Thread::Mutex.new
  @ruby_version_string = data["ruby_version"]
  @loaded_specs = {}
  @platforms = []

  %w[rubygems rubygems/specification rubygems/defaults rubygems/win_platform].each { $LOADED_FEATURES << File.join(RUBYGEMS_DIR, "#{it}.rb") }

  def self.dir = @dir

  def self.path = @path

  def self.default_dir = @default_dir

  def self.user_home = Dir.home

  def self.cache_home
    @cache_home ||= ENV["XDG_CACHE_HOME"] || File.join(Gem.user_home, ".cache")
  end

  def self.global_gem_cache_path = File.join(cache_home, "gem", "gems")

  def self.use_psych? = false

  def self.default_specifications_dir
    @default_specifications_dir ||= File.join(Gem.default_dir, "specifications", "default")
  end

  def self.default_ext_dir_for(base_dir) = nil

  def self.target_rbconfig = @target_rbconfig || Gem::TargetRbConfig.for_running_ruby

  def self.ruby_api_version
    @ruby_api_version ||= target_rbconfig["ruby_version"].dup
  end

  def self.extension_api_version
    if target_rbconfig["ENABLE_SHARED"] == "no"
      "#{ruby_api_version}-static"
    else
      ruby_api_version
    end
  end

  def self.platforms=(platforms)
    @platforms = platforms
  end

  def self.platforms
    @platforms ||= []
    if @platforms.empty?
      @platforms = [Gem::Platform::RUBY, Gem::Platform.local]
    end
    @platforms
  end

  def self.suffixes
    @suffixes ||= ["",
                   ".rb",
                   *%w[DLEXT DLEXT2].map do |key|
                     val = RbConfig::CONFIG[key]
                     next unless val && !val.empty?
                     ".#{val}"
                   end].compact.uniq
  end

  def self.dynamic_library_suffixes
    @dynamic_library_suffixes ||= suffixes - [".rb"]
  end

  def self.suffix_pattern
    @suffix_pattern ||= "{#{suffixes.join(",")}}"
  end

  def self.suffix_regexp
    @suffix_regexp ||= /#{Regexp.union(suffixes)}\z/
  end

  def self.plugin_suffix_pattern
    @plugin_suffix_pattern ||= "_plugin#{suffix_pattern}"
  end

  def self.plugin_suffix_regexp
    @plugin_suffix_regexp ||= /_plugin#{suffix_regexp}\z/
  end

  def self.env_requirement(gem_name)
    @env_requirements_by_name ||= {}
    @env_requirements_by_name[gem_name] ||= begin
      req = ENV["GEM_REQUIREMENT_#{gem_name.upcase}"] || ">= 0"
      Gem::Requirement.create(req)
    end
  end

  def self.open_file(path, flags, &block) = File.open(path, flags, &block)

  def self.source_date_epoch_string
    specified_epoch = ENV["SOURCE_DATE_EPOCH"]
    specified_epoch = nil if !specified_epoch.nil? && specified_epoch.strip.empty?
    epoch = specified_epoch || DEFAULT_SOURCE_DATE_EPOCH.to_s
    epoch.strip
  end

  def self.source_date_epoch = Time.at(source_date_epoch_string.to_i).utc.freeze

  def self.ruby = RbConfig.ruby

  def self.win_platform? = false

  def self.loaded_specs = @loaded_specs

  def self.load_records(records)
    Specification.load_records(records)
    @loaded_specs.clear
    Specification.each { @loaded_specs[it.name] = it if it.activated? }
  end

  def self.load_literals(path)
    _, records = read_literals(path)
    load_records(records)
  end

  def self.try_activate(path)
    return ask_rubygems("try_activate", path) unless PicorubyBundler.bundle
    spec = Gem::Specification.find_by_path(path)
    return false unless spec
    return true if spec.activated?
    spec.activated = true
    @loaded_specs[spec.name] = spec
    PicorubyBundler.add_load_path(spec.full_require_paths)
    true
  end

  def self.ask_rubygems(method, *args)
    activated = @loaded_specs.values.map { "#{it.name}=#{it.version}" }
    command = [PicorubyBundler::CRUBY, PicorubyBundler::ASK_RUBYGEMS, method, activated.size.to_s, *activated, *args.map(&:to_s)]
    answer, *records = IO.popen(command) { it.read }.lines.map { eval(it) }
    records.each do |record|
      spec = Specification.add_record(record)
      @loaded_specs[spec.name] = spec
      PicorubyBundler.add_load_path(spec.full_require_paths)
    end
    raise Object.const_get(answer["error"][0]), answer["error"][1] if answer["error"]
    answer["value"]
  end
  private_class_method :ask_rubygems

  def self.bin_path(name, exec_name = nil, *requirements)
    raise ArgumentError, "you must supply exec_name" unless exec_name
    executable_path("bin_path", name, exec_name, requirements)
  end

  def self.activate_bin_path(name, exec_name = nil, *requirements)
    raise ArgumentError, "you must supply exec_name" unless exec_name
    executable_path("activate_bin_path", name, exec_name, requirements)
  end

  def self.activate_and_load_bin_path(name, exec_name = nil, *requirements)
    load activate_bin_path(name, exec_name, *requirements)
  end

  def self.executable_path(method, name, exec_name, requirements)
    path = PicorubyBundler.bundle ? bundled_spec_for_exe(name, exec_name).bin_file(exec_name) : ask_rubygems(method, name, exec_name, *requirements)
    exec_name == "bundle" ? PicorubyBundler::BUNDLE_COMMAND : path
  end
  private_class_method :executable_path

  def self.bundler_activation_complete?
    return false if ENV["DEBUG_RESOLVER"] || !Gem::Specification.unresolved_deps.empty?

    Gem.loaded_specs.each_value.all? do |loaded|
      next false unless loaded.runtime_dependencies.empty?
      next false if loaded.ignored?
      next false unless loaded.required_ruby_version.satisfied_by?(Gem.ruby_version)
      next false unless loaded.required_rubygems_version.satisfied_by?(Gem.rubygems_version)
      next false unless Gem::Platform.installable?(loaded)

      installed = Gem::Specification.find_all_by_name(loaded.name, "= #{loaded.version}")
      installed.one? && installed.first.equal?(loaded)
    end
  end

  def self.bundled_spec_for_exe(gem_name, exec_name)
    specs = Specification.to_h { [it.name, it] }
    named = specs[gem_name]
    matching = specs.values.select { it.executables.include?(exec_name) }
    spec = matching.delete(named)
    if spec.nil? && matching.empty?
      message = "can't find executable #{exec_name} for gem #{gem_name}"
      if named.nil?
        message += ". #{gem_name} is not currently included in the bundle, " \
                   "perhaps you meant to add it to your #{File.basename(PicorubyBundler.find_gemfile)}?"
      end
      raise Gem::Exception, message
    end
    unless spec
      spec = matching.shift
      warn "Bundler is using a binstub that was created for a different gem (#{spec.name}).\n" \
           "You should run `bundle binstub #{gem_name}` " \
           "to work around a system/bundle conflict."
    end
    unless matching.empty?
      warn "The `#{exec_name}` executable in the `#{spec.name}` gem is being loaded, but it's also present in other gems (#{matching.map(&:name).join(", ")}).\n" \
           "If you meant to run the executable for another gem, make sure you use a project specific binstub (`bundle binstub <gem_name>`).\n" \
           "If you plan to use multiple conflicting executables, generate binstubs for them and disambiguate their names."
    end
    spec
  end
  private_class_method :bundled_spec_for_exe

  def self.ruby_version
    @ruby_version ||= Gem::Version.new(@ruby_version_string)
  end

  def self.ruby_abi = ruby_version.segments.first(2).join(".")

  def self.rubygems_version
    @rubygems_version ||= Gem::Version.new(VERSION)
  end

  def self.location_of_caller(depth = 1)
    caller(0)[depth] =~ /(.*?):(\d+).*?$/i
    [$1, $2.to_i]
  end

  require "rubygems/util/atomic_file_writer"
  require "rubygems/deprecate"
  require "rubygems/exceptions"
  require "rubygems/target_rbconfig"
  require "rubygems/basic_specification"
  require "rubygems/stub_specification"
  require "rubygems/specification"
  load_records(records)

  autoload :BUNDLED_GEMS, "bundled_gems"
  autoload :CIDetector, "rubygems/ci_detector"
  autoload :ContentAddress, "rubygems/content_address"
  autoload :DependencyList, "rubygems/dependency_list"
  autoload :Installer, "rubygems/installer"
  autoload :Licenses, "rubygems/util/licenses"
  autoload :PathSupport, "rubygems/path_support"
  autoload :RequestSet, "rubygems/request_set"
  autoload :Resolver, "rubygems/resolver"
  autoload :Source, "rubygems/source"
  autoload :SourceList, "rubygems/source_list"
  autoload :SpecificationPolicy, "rubygems/specification_policy"
  autoload :Util, "rubygems/util"
end

FrameNative.core_paths << __FILE__ if defined?(FrameNative.core_paths)

module Kernel
  private

  alias __require_uninstalled_file __require_file

  def __require_file(name)
    Gem.try_activate(name) unless PicorubyBundler.bundle || __require_find(name)
    __require_uninstalled_file(name)
  end

  def gem(name, *requirements) = true
end
