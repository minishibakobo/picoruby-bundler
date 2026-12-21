require "rbconfig"

module Gem
  data = nil
  @spec_records = []
  File.open(File.join(PicorubyBundler::DIR, "rubygems.literals")) do |file|
    data = eval(file.gets)
    while (line = file.gets)
      @spec_records << eval(line)
    end
  end
  VERSION = data["VERSION"]
  data["constants"].each { |name, value| const_set(name, value) }
  WIN_PATTERNS = [/bccwin/i, /cygwin/i, /djgpp/i, /mingw/i, /mswin/i, /wince/i].freeze
  LOADED_SPECS_MUTEX = Thread::Mutex.new
  @dir = data["dir"]
  @path = data["path"]
  @default_dir = data["default_dir"]
  @ruby_version_string = data["ruby_version"]
  @loaded_specs = {}
  @platforms = []

  %w[rubygems rubygems/specification rubygems/defaults rubygems/win_platform].each { |feature| $LOADED_FEATURES << File.join(RUBYGEMS_DIR, "#{feature}.rb") }

  def self.dir
    @dir
  end

  def self.path
    @path
  end

  def self.default_dir
    @default_dir
  end

  def self.default_specifications_dir
    @default_specifications_dir ||= File.join(Gem.default_dir, "specifications", "default")
  end

  def self.default_ext_dir_for(base_dir)
    nil
  end

  def self.target_rbconfig
    @target_rbconfig || Gem::TargetRbConfig.for_running_ruby
  end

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

  def self.open_file(path, flags, &block)
    File.open(path, flags, &block)
  end

  def self.source_date_epoch_string
    specified_epoch = ENV["SOURCE_DATE_EPOCH"]
    specified_epoch = nil if !specified_epoch.nil? && specified_epoch.strip.empty?
    epoch = specified_epoch || DEFAULT_SOURCE_DATE_EPOCH.to_s
    epoch.strip
  end

  def self.source_date_epoch
    Time.at(source_date_epoch_string.to_i).utc.freeze
  end

  def self.ruby
    RbConfig.ruby
  end

  def self.win_platform?
    false
  end

  def self.loaded_specs
    @loaded_specs
  end

  def self.try_activate(path)
    spec = Gem::Specification.find_by_path(path)
    return false unless spec
    return true if spec.activated?
    spec.activated = true
    @loaded_specs[spec.name] = spec
    spec.full_require_paths.each { |dir| $LOAD_PATH << dir unless $LOAD_PATH.include?(dir) }
    true
  end

  def self.ruby_version
    @ruby_version ||= Gem::Version.new(@ruby_version_string)
  end

  def self.rubygems_version
    @rubygems_version ||= Gem::Version.new(VERSION)
  end

  def self.location_of_caller(depth = 1)
    caller[depth] =~ /(.*?):(\d+).*?$/i
    [$1, $2.to_i]
  end

  require "rubygems/deprecate"
  require "rubygems/exceptions"
  require "rubygems/target_rbconfig"
  require "rubygems/basic_specification"
  require "rubygems/stub_specification"
  require "rubygems/specification"
  Specification.load_records(@spec_records)
  Specification.each { |spec| @loaded_specs[spec.name] = spec if spec.activated? }

  autoload :BUNDLED_GEMS, "bundled_gems"
  autoload :CIDetector, "rubygems/ci_detector"
  autoload :DependencyList, "rubygems/dependency_list"
  autoload :Installer, "rubygems/installer"
  autoload :Licenses, "rubygems/util/licenses"
  autoload :List, "rubygems/util/list"
  autoload :PathSupport, "rubygems/path_support"
  autoload :RequestSet, "rubygems/request_set"
  autoload :Resolver, "rubygems/resolver"
  autoload :Source, "rubygems/source"
  autoload :SourceList, "rubygems/source_list"
  autoload :SpecificationPolicy, "rubygems/specification_policy"
  autoload :Util, "rubygems/util"
end

module Kernel
  private

  def gem(name, *requirements)
    true
  end
end

require "rubygems/version"
