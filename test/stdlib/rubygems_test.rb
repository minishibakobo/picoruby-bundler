require_relative "check"
ENV["BUNDLE_GEMFILE"] = File.join(__dir__, "bundler_require_fixtures/Gemfile") if RUBY_DESCRIPTION.start_with?("ruby")
require "bundler/setup"
require "rubygems"
require "rbconfig"

puts "Gem::VERSION #{Gem::VERSION}"
puts "Gem.path #{Gem.path.inspect}"
puts "Gem.default_dir #{Gem.default_dir}"
check("Gem::VERSION shape", true) { Gem::VERSION.match?(/\A\d+\.\d+\.\d+\z/) }
check("Gem.path entries", true) { Gem.path.all? { |d| d.is_a?(String) && d.start_with?("/") } }
check("Gem.default_dir directory", true) { File.directory?(Gem.default_dir) }
check("Gem.ruby is a file", true) { File.file?(Gem.ruby) }
check("Gem.ruby is RbConfig.ruby", RbConfig.ruby) { Gem.ruby }
check("Gem.win_platform?", false) { Gem.win_platform? }
check("Gem.loaded_specs", Hash) { Gem.loaded_specs.class }

check("Kernel#gem returns a boolean", true) { [true, false].include?(gem("json")) }
check("Kernel#gem is private", false) { Object.new.respond_to?(:gem) }

check("Gem::Version#<=>", [-1, 0, 1]) { [Gem::Version.new("1.2") <=> Gem::Version.new("1.10"), Gem::Version.new("2.0") <=> Gem::Version.new("2"), Gem::Version.new("3.1") <=> Gem::Version.new("3.0.9")] }
check("Gem::Version#to_s", "8.2.0.alpha") { Gem::Version.new("8.2.0.alpha").to_s }
check("Gem::Version#prerelease?", [true, false]) { [Gem::Version.new("8.2.0.alpha").prerelease?, Gem::Version.new("8.2.0").prerelease?] }
check("Gem::Version#segments", [5, 1, 0]) { Gem::Version.new("5.1.0").segments }
check("Gem::Version#>=", [true, false]) { [Gem::Version.new("5.1.0") >= Gem::Version.new("5.1"), Gem::Version.new("5.0.9") >= Gem::Version.new("5.1")] }
check("Gem::Version.correct?", [true, false]) { [Gem::Version.correct?("1.2.3"), Gem::Version.correct?("junk")] }
check("Gem::Version#bump", "1.3") { Gem::Version.new("1.2.5").bump.to_s }

puts "Gem.dir #{Gem.dir}"
check("Gem.dir", [true, true]) { [File.directory?(Gem.dir), Gem.path.include?(Gem.dir)] }
check("Gem.platforms", ["ruby", Gem::Platform.local.to_s]) { Gem.platforms.map(&:to_s) }
check("Gem.platforms=", [["ruby"], ["ruby", Gem::Platform.local.to_s]]) do
  original = Gem.platforms
  Gem.platforms = ["ruby"]
  first = Gem.platforms.map(&:to_s)
  Gem.platforms = []
  second = Gem.platforms.map(&:to_s)
  Gem.platforms = original
  [first, second]
end
check("Gem.target_rbconfig", [Gem::TargetRbConfig, nil, RbConfig::CONFIG["arch"], RbConfig::CONFIG["ruby_version"]]) { [Gem.target_rbconfig.class, Gem.target_rbconfig.path, Gem.target_rbconfig["arch"], Gem.target_rbconfig["ruby_version"]] }
check("Gem.default_specifications_dir", File.join(Gem.default_dir, "specifications", "default")) { Gem.default_specifications_dir }
check("Gem.default_ext_dir_for", nil) { Gem.default_ext_dir_for(Gem.dir) }
check("Gem.ruby_api_version", RbConfig::CONFIG["ruby_version"]) { Gem.ruby_api_version }
check("Gem.extension_api_version", RbConfig::CONFIG["ENABLE_SHARED"] == "no" ? "#{RbConfig::CONFIG["ruby_version"]}-static" : RbConfig::CONFIG["ruby_version"]) { Gem.extension_api_version }
check("Gem.open_file", "require_relative \"check\"\n") { Gem.open_file(__FILE__, "r") { |file| file.gets } }
check("Gem.env_requirement", [">= 0", true]) { [Gem.env_requirement("anything").to_s, Gem.env_requirement("anything").equal?(Gem.env_requirement("anything"))] }
check("Gem.source_date_epoch_string", [Gem::DEFAULT_SOURCE_DATE_EPOCH.to_s, "86400", Gem::DEFAULT_SOURCE_DATE_EPOCH.to_s]) do
  saved = ENV["SOURCE_DATE_EPOCH"]
  ENV.delete("SOURCE_DATE_EPOCH")
  first = Gem.source_date_epoch_string
  ENV["SOURCE_DATE_EPOCH"] = " 86400 "
  second = Gem.source_date_epoch_string
  ENV["SOURCE_DATE_EPOCH"] = "  "
  third = Gem.source_date_epoch_string
  saved ? ENV["SOURCE_DATE_EPOCH"] = saved : ENV.delete("SOURCE_DATE_EPOCH")
  [first, second, third]
end
check("Gem.source_date_epoch", [Time, true, 86400]) do
  saved = ENV["SOURCE_DATE_EPOCH"]
  ENV["SOURCE_DATE_EPOCH"] = "86400"
  time = Gem.source_date_epoch
  saved ? ENV["SOURCE_DATE_EPOCH"] = saved : ENV.delete("SOURCE_DATE_EPOCH")
  [time.class, time.utc?, time.to_i]
end
dlext = ".#{RbConfig::CONFIG["DLEXT"]}"
check("Gem.suffixes", ["", ".rb", dlext]) { Gem.suffixes }
check("Gem.dynamic_library_suffixes", ["", dlext]) { Gem.dynamic_library_suffixes }
check("Gem.suffix_pattern", "{,.rb,#{dlext}}") { Gem.suffix_pattern }
check("Gem.suffix_regexp", ["a", "a", "a.c"]) { ["a.rb", "a#{dlext}", "a.c"].map { |name| name.sub(Gem.suffix_regexp, "") } }
check("Gem.plugin_suffix_pattern", "_plugin{,.rb,#{dlext}}") { Gem.plugin_suffix_pattern }
check("Gem.plugin_suffix_regexp", [true, false]) { [Gem.plugin_suffix_regexp.match?("rubygems_plugin.rb"), Gem.plugin_suffix_regexp.match?("rubygems_plugin.c")] }
check("Gem.location_of_caller", [__FILE__, __LINE__]) { Gem.location_of_caller(0) }
check("Gem.rubygems_version", Gem::Version.new(Gem::VERSION)) { Gem.rubygems_version }

check("Gem.try_activate", [true, true, false, false]) { [Gem.try_activate("bigdecimal"), Gem.try_activate("drb/drb"), Gem.try_activate("brqplain"), Gem.try_activate("nonexistent/thing")] }
puts "ok Gem.try_activate of a default gem out of the bundle #{[Gem.loaded_specs.key?("net-http"), Gem.try_activate("net/http"), Gem.loaded_specs.key?("net-http"), Gem::Specification.find_inactive_by_path("net/http").nil?].inspect}"
puts "Gem.ruby_version #{Gem.ruby_version}"
check("Gem.ruby_abi", RbConfig::CONFIG.values_at("MAJOR", "MINOR").join(".")) { Gem.ruby_abi }
check("Gem.cache_home", ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache")) { Gem.cache_home }
check("Gem.global_gem_cache_path", File.join(Gem.cache_home, "gem", "gems")) { Gem.global_gem_cache_path }
check("Gem.use_psych?", false) { Gem.use_psych? }
check("Gem.bundler_activation_complete?", [false, true]) do
  loaded = Gem.loaded_specs.dup
  whole = Gem.bundler_activation_complete?
  Gem.loaded_specs.keep_if { |name, _| name == "brqplain" }
  [whole, Gem.bundler_activation_complete?]
ensure
  Gem.loaded_specs.replace(loaded)
end
check("Gem.ruby_version", [Gem::Version, true]) { [Gem.ruby_version.class, Gem.ruby_version.equal?(Gem.ruby_version)] }

check_finish
