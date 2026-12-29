require_relative "check"
ENV["BUNDLE_GEMFILE"] = File.join(__dir__, "bundler_require_fixtures/Gemfile") if RUBY_DESCRIPTION.start_with?("ruby")
require "bundler/setup"
require "rubygems"
require "rbconfig"
require "pp"

fixtures = File.join(__dir__, "bundler_require_fixtures")
bundled = %w[bigdecimal brq-nofile brq-slash brqbroken brqexplicit brqnone brqplain brqraising brqskip bundler date]
plain = Gem.loaded_specs.fetch("brqplain")
plain_dir = File.join(fixtures, "brqplain")

def show(spec, reader)
  value = spec.public_send(reader)
  value = value.to_s if value.is_a?(Gem::Requirement) || value.class.name == "Pathname"
  value = value.map(&:to_s) if reader.end_with?("dependencies")
  puts "#{spec.full_name} #{reader} #{value.inspect}"
end

check("Gem.loaded_specs holds the bundle's gems", bundled) { Gem.loaded_specs.keys.select { |name| bundled.include?(name) }.sort }
check("Gem.loaded_specs does not hold a gem outside the bundle", [false, false]) { [Gem.loaded_specs.key?("multi_json"), Gem.loaded_specs.key?("json")] }
check("Gem.loaded_specs maps each name to its spec", true) { Gem.loaded_specs.all? { |name, spec| spec.name == name } }
check("Gem.loaded_specs[] of a gem outside the bundle", nil) { Gem.loaded_specs["multi_json"] }
puts "Gem.loaded_specs versions #{bundled.map { |name| [name, Gem.loaded_specs.fetch(name).version.to_s] }.inspect}"

{
  "name" => "brqplain",
  "version" => Gem::Version.new("0.0.1"),
  "full_name" => "brqplain-0.0.1",
  "original_name" => "brqplain-0.0.1",
  "spec_name" => "brqplain-0.0.1.gemspec",
  "platform" => "ruby",
  "original_platform" => "ruby",
  "summary" => "Fixture for the Bundler.require test",
  "description" => nil,
  "authors" => ["picoruby-bundler"],
  "author" => "picoruby-bundler",
  "email" => nil,
  "homepage" => nil,
  "licenses" => ["MIT"],
  "license" => "MIT",
  "metadata" => {},
  "executables" => [],
  "executable" => nil,
  "extensions" => [],
  "bindir" => "bin",
  "require_paths" => ["lib"],
  "raw_require_paths" => ["lib"],
  "require_path" => "lib",
  "full_require_paths" => [File.join(plain_dir, "lib")],
  "full_gem_path" => plain_dir,
  "gem_dir" => plain_dir,
  "bin_dir" => File.join(plain_dir, "bin"),
  "loaded_from" => File.join(plain_dir, "brqplain.gemspec"),
  "gems_dir" => File.join(fixtures, "gems"),
  "base_dir" => fixtures,
  "spec_dir" => File.join(fixtures, "specifications"),
  "spec_file" => File.join(fixtures, "specifications", "brqplain-0.0.1.gemspec"),
  "dependencies" => [],
  "runtime_dependencies" => [],
  "development_dependencies" => [],
  "default_gem?" => false,
  "activated?" => true,
  "activated" => true,
  "stubbed?" => false
}.each { |reader, expected| check("Gem::Specification##{reader} of brqplain", expected) { plain.public_send(reader) } }
check("Gem::Specification#extension_dir of brqplain", File.join(plain.extensions_dir, "brqplain-0.0.1")) { plain.extension_dir }
check("Gem::Specification#extensions_dir of brqplain", File.join(fixtures, "extensions")) { File.dirname(File.dirname(plain.extensions_dir)) }
check("Gem::Specification#required_ruby_version of brqplain", [">= 0"]) { plain.required_ruby_version.as_list }
check("Gem::Specification#required_rubygems_version of brqplain", [">= 0"]) { plain.required_rubygems_version.as_list }
check("Gem::Specification#bin_file of brqplain", File.join(plain_dir, "bin", "tool")) { plain.bin_file("tool") }
check("Gem::Specification#satisfies_requirement? of brqplain", [true, false, false]) { [plain.satisfies_requirement?(Gem::Dependency.new("brqplain", ">= 0.0.1")), plain.satisfies_requirement?(Gem::Dependency.new("brqplain", ">= 1")), plain.satisfies_requirement?(Gem::Dependency.new("brqnone", ">= 0"))] }
check("Gem::Specification#sort_obj of brqplain", ["brqplain", Gem::Version.new("0.0.1"), -1]) { plain.sort_obj }
check("Gem::Specification#name_tuple of brqplain", Gem::NameTuple.new("brqplain", Gem::Version.new("0.0.1"), "ruby")) { plain.name_tuple }
check("Gem::Specification#to_s of brqplain", "#<Gem::Specification name=brqplain version=0.0.1>") { plain.to_s }
check("Gem::Specification#to_spec of brqplain", true) { plain.to_spec.equal?(plain) }
check("Gem::Specification#to_spec of an installed gem is the spec lookups return, not activated", [true, false, false]) do
  installed = Gem.loaded_specs.fetch("bigdecimal")
  [installed.to_spec.equal?(Gem::Specification.find_by_name("bigdecimal")), installed.to_spec.activated?, installed.to_spec.to_spec.equal?(installed)]
end
check("Gem::Specification#<=> orders by name", [1, -1, 0]) { [plain <=> Gem.loaded_specs.fetch("brqnone"), plain <=> Gem.loaded_specs.fetch("brqraising"), plain <=> plain] }
check("Gem::Specification#== compares name, version and platform", [true, false]) { [plain == Gem::Specification.find_by_name("brqplain"), plain == Gem.loaded_specs.fetch("brqnone")] }
check("Gem::Specification#hash is the same for equal specs", true) { plain.hash == Gem::Specification.find_by_name("brqplain").hash }

%w[brqplain bigdecimal json net-http bundler].each do |name|
  spec = Gem::Specification.find_by_name(name)
  %w[name version platform original_platform summary description authors email homepage licenses metadata executables extensions bindir require_paths raw_require_paths full_require_paths full_gem_path gem_dir gems_dir base_dir spec_dir spec_file extension_dir extensions_dir loaded_from bin_dir full_name original_name spec_name default_gem? activated? required_ruby_version required_rubygems_version dependencies runtime_dependencies development_dependencies author license executable require_path name_tuple sort_obj to_s stubbed?].each { |reader| show(spec, reader) }
end

all_names = Gem::Specification.each.map(&:full_name)
puts "Gem::Specification.each #{all_names.inspect}"
check("Gem::Specification.each lists the bundle's gems", bundled) { (Gem::Specification.each.map(&:name) & bundled).sort }
check("Gem::Specification.each lists a default gem outside the bundle", true) { Gem::Specification.each.any? { |spec| spec.name == "json" && spec.default_gem? && !spec.activated? } }
check("Gem::Specification.each without a block", Enumerator) { Gem::Specification.each.class }
check("Gem::Specification.each with a block", Array) { Gem::Specification.each { |spec| spec }.class }
check("Gem::Specification.all is the list each yields", all_names) { Gem::Specification.all.map(&:full_name) }
check("Gem::Specification.stubs is the list each yields", all_names) { Gem::Specification.stubs.map(&:full_name) }
check("Gem::Specification._all is the list each yields", all_names) { Gem::Specification._all.map(&:full_name) }
check("Gem::Specification.all_names", all_names) { Gem::Specification.all_names }
check("Gem::Specification.dirs", Gem.path.flat_map { |path| [File.join(path, "specifications"), File.join(path, "specifications", Gem.ruby_abi)] }) { Gem::Specification.dirs }
check("Gem::Specification.stubs_for a gem in the bundle", ["brqplain-0.0.1"]) { Gem::Specification.stubs_for("brqplain").map(&:full_name) }
check("Gem::Specification.stubs_for a gem outside the bundle", []) { Gem::Specification.stubs_for("multi_json") }
check("Gem::Specification.find_all_by_name a gem in the bundle", ["brqplain-0.0.1"]) { Gem::Specification.find_all_by_name("brqplain").map(&:full_name) }
check("Gem::Specification.find_all_by_name with a requirement it meets", ["brqplain-0.0.1"]) { Gem::Specification.find_all_by_name("brqplain", ">= 0.0.1", "< 1").map(&:full_name) }
check("Gem::Specification.find_all_by_name with a requirement it does not meet", []) { Gem::Specification.find_all_by_name("brqplain", ">= 1") }
check("Gem::Specification.find_all_by_name a gem outside the bundle", []) { Gem::Specification.find_all_by_name("multi_json") }
check("Gem::Specification.find_all_by_name a gem outside the bundle has none", false) { Gem::Specification.find_all_by_name("multi_json").any? }
check("Gem::Specification.find_all_by_name a gem of the bundle returns its loaded spec", true) { Gem::Specification.find_all_by_name("brqplain").first.equal?(plain) }
check("Gem::Specification.find_all_by_name a default gem", true) { Gem::Specification.find_all_by_name("json").map(&:name) == ["json"] }
check("Gem::Specification.find_by_name a gem in the bundle", "brqplain-0.0.1") { Gem::Specification.find_by_name("brqplain").full_name }
check("Gem::Specification.find_by_name with a requirement", "brqplain-0.0.1") { Gem::Specification.find_by_name("brqplain", ">= 0.0.1").full_name }
check("Gem::Specification.find_by_name a default gem", "json") { Gem::Specification.find_by_name("json").name }
missing_tail = "Checked in 'GEM_PATH=#{Gem.path.join(File::PATH_SEPARATOR)}' , execute `gem env` for more information"
check_raises("Gem::Specification.find_by_name a gem outside the bundle", Gem::MissingSpecError, "Could not find 'multi_json' (>= 0) among #{Gem::Specification.stubs.size} total gem(s)\n#{missing_tail}") { Gem::Specification.find_by_name("multi_json") }
check_raises("Gem::Specification.find_by_name a requirement no version meets", Gem::MissingSpecVersionError, "Could not find 'brqplain' (>= 9) - did find: [brqplain-0.0.1]\n#{missing_tail}") { Gem::Specification.find_by_name("brqplain", ">= 9") }
check("Gem::Specification.find_all_by_full_name", [["brqplain-0.0.1"], []]) { [Gem::Specification.find_all_by_full_name("brqplain-0.0.1").map(&:full_name), Gem::Specification.find_all_by_full_name("brqplain-9")] }
check("Gem::Specification.find_by_full_name", ["brqplain-0.0.1", nil]) { [Gem::Specification.find_by_full_name("brqplain-0.0.1").full_name, Gem::Specification.find_by_full_name("brqplain-9")] }
latest = Gem::Specification.latest_specs.map(&:full_name)
puts "Gem::Specification.latest_specs #{latest.inspect}"
check("Gem::Specification.latest_specs has one spec per name", true) { latest.size == Gem::Specification.each.map(&:name).uniq.size }
check("Gem::Specification.latest_specs with prereleases", latest) { Gem::Specification.latest_specs(true).map(&:full_name) }
check("Gem::Specification.latest_spec_for", ["brqplain-0.0.1", nil]) { [Gem::Specification.latest_spec_for("brqplain").full_name, Gem::Specification.latest_spec_for("multi_json")] }

home = File.join(__dir__, "specification_fixtures")
probe_file = File.join(home, "specifications", "probe-1.0.gemspec")
authored_file = File.join(home, "specifications", "authored-1.2.3.gemspec")
authored_dir = File.join(home, "gems", "authored-1.2.3")

build = lambda do
  Gem::Specification.new("authored", "1.2.3") do |s|
    s.summary = "A summary\n  over two lines"
    s.description = "A description"
    s.authors = ["Ann", "Bob"]
    s.email = "ann@example.com"
    s.homepage = "https://example.com/authored"
    s.licenses = ["MIT", "Apache-2.0"]
    s.metadata = { "source_code_uri" => "https://example.com/src" }
    s.files = ["lib/authored.rb", "README.md"]
    s.test_files = ["test/authored_test.rb"]
    s.executables = ["authored"]
    s.extra_rdoc_files = ["README.md"]
    s.rdoc_options = ["--main", "README.md"]
    s.required_ruby_version = ">= 3.0"
    s.required_rubygems_version = ">= 3.2"
    s.add_dependency "runtime_dep", "~> 1.0"
    s.add_development_dependency "dev_dep", ">= 2"
    s.post_install_message = "installed"
    s.requirements = ["libfoo"]
    s.date = "2020-02-03"
    s.rubygems_version = "3.5.0"
    s.bindir = "exe"
    s.loaded_from = authored_file
  end
end
authored = build.call
extensions_dir = File.join(home, "extensions", Gem::Platform.local.to_s, Gem.extension_api_version)
extension_dir = File.join(extensions_dir, "authored-1.2.3")

check("Gem::Specification.new without arguments", [nil, nil, "ruby", "bin", ["lib"], [], ">= 0", 4, Gem::VERSION]) do
  s = Gem::Specification.new
  [s.name, s.version, s.platform, s.bindir, s.require_paths, s.authors, s.required_ruby_version.to_s, s.specification_version, s.rubygems_version]
end
check("Gem::Specification.new with a name", ["n", nil]) { s = Gem::Specification.new("n"); [s.name, s.version] }
check("Gem::Specification.new with a name and a version", ["n", Gem::Version.new("2.1")]) { s = Gem::Specification.new("n", "2.1"); [s.name, s.version] }
check("Gem::Specification.new with a block", ["blocked", "2.0", true]) do
  yielded = nil
  s = Gem::Specification.new { |spec| yielded = spec; spec.name = "blocked"; spec.version = "2.0" }
  [s.name, s.version.to_s, yielded.equal?(s)]
end
check("Gem::Specification.new returns the spec, not the block value", Gem::Specification) { Gem::Specification.new { |s| 1 }.class }
check("Gem::Specification.new starts each spec with its own lists", [[], []]) do
  a = Gem::Specification.new
  a.authors << "x"
  a.metadata["k"] = "v"
  b = Gem::Specification.new
  [b.authors, b.metadata.keys]
end
check("Gem::Specification.new is a Gem::BasicSpecification", true) { Gem::Specification.new.is_a?(Gem::BasicSpecification) }
check("Gem::Specification.new responds to validate_for_resolution", true) { Gem::Specification.new.respond_to?(:validate_for_resolution) }
check_raises("Gem::Specification.new with a malformed version", ArgumentError, "Malformed version number string junk") { Gem::Specification.new("n", "junk") }
check("Gem::Specification class variables", [true, true, true]) do
  [Gem::Specification.class_variable_get(:@@default_value).key?(:authors), Gem::Specification.class_variable_get(:@@array_attributes).include?(:files), Gem::Specification.class_variable_get(:@@attributes).include?(:name)]
end

check("Gem::Specification::NONEXISTENT_SPECIFICATION_VERSION", -1) { Gem::Specification::NONEXISTENT_SPECIFICATION_VERSION }
check("Gem::Specification::CURRENT_SPECIFICATION_VERSION", 4) { Gem::Specification::CURRENT_SPECIFICATION_VERSION }
check("Gem::Specification::SPECIFICATION_VERSION_HISTORY", [[-1, 1, 2, 3, 4], true]) { [Gem::Specification::SPECIFICATION_VERSION_HISTORY.keys, Gem::Specification::SPECIFICATION_VERSION_HISTORY.frozen?] }
check("Gem::Specification::MARSHAL_FIELDS", { -1 => 16, 1 => 16, 2 => 16, 3 => 17, 4 => 18 }) { Gem::Specification::MARSHAL_FIELDS }
check("Gem::Specification::TODAY", [true, "00:00:00", true]) do
  today = Gem::Specification::TODAY
  [today.utc?, today.strftime("%H:%M:%S"), (Time.now.utc - today) < 172800]
end
check("Gem::Specification::VALID_NAME_PATTERN", [true, false]) { [Gem::Specification::VALID_NAME_PATTERN.match?("a-b.c_1"), Gem::Specification::VALID_NAME_PATTERN.match?("a b")] }
check("Gem::Specification::INITIALIZE_CODE_FOR_DEFAULTS", [[:authors, :autorequire, :bindir, :cert_chain, :date, :dependencies, :description, :email, :executables, :extensions, :extra_rdoc_files, :files, :homepage, :licenses, :metadata, :name, :platform, :post_install_message, :rdoc_options, :require_paths, :required_ruby_version, :required_rubygems_version, :requirements, :rubygems_version, :signing_key, :specification_version, :summary, :test_files, :version], "[]", "\"bin\"", "nil", "4", "default_value(:required_ruby_version).dup"]) do
  codes = Gem::Specification::INITIALIZE_CODE_FOR_DEFAULTS
  [codes.keys.sort, codes[:authors], codes[:bindir], codes[:name], codes[:specification_version], codes[:required_ruby_version]]
end
check("Gem::Specification::LATEST_RUBY_WITHOUT_PATCH_VERSIONS", Gem::Version.new("2.1")) { Gem::Specification::LATEST_RUBY_WITHOUT_PATCH_VERSIONS }
check("Gem::Specification::REMOVED_METHODS", [:rubyforge_project=, :mark_version]) { Gem::Specification::REMOVED_METHODS }
check("Gem::Specification::NOT_FOUND", [:to_spec, :this]) { Gem::Specification::NOT_FOUND.members }
check("Gem::Specification::DateLike", [false, false]) { [Gem::Specification::DateLike === Object.new ? true : false, Gem::Specification::DateLike === Time.now ? true : false] }
check("Gem::Specification::DateTimeFormat", [true, true, false]) do
  format = Gem::Specification::DateTimeFormat
  [format.match?("2020-02-03"), format.match?("2020-02-03 00:00:00.000000000 Z"), format.match?("junk")]
end

check("Gem::Specification.array_attributes", [:authors, :cert_chain, :dependencies, :executables, :extensions, :extra_rdoc_files, :files, :licenses, :rdoc_options, :require_paths, :requirements, :test_files]) { Gem::Specification.array_attributes }
check("Gem::Specification.array_attributes is a copy", [:authors, true]) { list = Gem::Specification.array_attributes; list.shift; [Gem::Specification.array_attributes.first, list.size == Gem::Specification.array_attributes.size - 1] }
check("Gem::Specification.attribute_names", [:authors, :autorequire, :bindir, :cert_chain, :date, :dependencies, :description, :email, :executables, :extensions, :extra_rdoc_files, :files, :homepage, :licenses, :metadata, :name, :platform, :post_install_message, :rdoc_options, :require_paths, :required_ruby_version, :required_rubygems_version, :requirements, :rubygems_version, :signing_key, :specification_version, :summary, :test_files, :version]) { Gem::Specification.attribute_names }
check("Gem::Specification.non_nil_attributes", [:authors, :bindir, :cert_chain, :dependencies, :executables, :extensions, :extra_rdoc_files, :files, :licenses, :metadata, :platform, :rdoc_options, :require_paths, :required_ruby_version, :required_rubygems_version, :requirements, :rubygems_version, :specification_version, :test_files]) { Gem::Specification.non_nil_attributes }
check("Gem::Specification.required_attributes", [:rubygems_version, :specification_version, :name, :version, :date, :summary, :require_paths]) { Gem::Specification.required_attributes }
check("Gem::Specification.required_attribute?", [true, true, false]) { [Gem::Specification.required_attribute?(:name), Gem::Specification.required_attribute?("summary"), Gem::Specification.required_attribute?(:email)] }
check("Gem::Specification.normalize_yaml_input", ["--- a: b\n", "--- x\n", "--- a: \n", "--- x:\ndate: 2020-02-03 00:00:00.000000000 Z\n"]) do
  [Gem::Specification.normalize_yaml_input("a: b\n"), Gem::Specification.normalize_yaml_input("--- x\n"), Gem::Specification.normalize_yaml_input("a: !!null \n"), Gem::Specification.normalize_yaml_input("x:\ndate: 2020-02-03 00:00:00.000000000Z\n")]
end
check("Gem::Specification.unresolved_deps", [Gem::Dependency, "probe_dep", true]) do
  deps = Gem::Specification.unresolved_deps
  dep = deps["probe_dep"]
  deps.delete("probe_dep")
  [dep.class, dep.name, deps.equal?(Gem::Specification.unresolved_deps)]
end
check("Gem::Specification._latest_specs", [["brqnone-0.0.1", "brqplain-0.0.1"]]) do
  specs = [Gem::Specification.find_by_name("brqplain"), Gem::Specification.find_by_name("brqnone")]
  [Gem::Specification._latest_specs(specs).map(&:full_name)]
end
check("Gem::Specification._resort!", ["brqnone-0.0.1", "brqplain-0.0.1"]) do
  specs = [Gem::Specification.find_by_name("brqplain"), Gem::Specification.find_by_name("brqnone")]
  Gem::Specification._resort!(specs)
  specs.map(&:full_name)
end

loaded = Gem::Specification.load(probe_file)
check("Gem::Specification.load", ["probe-1.0", probe_file, ["specifications", "probe-1.0.gemspec"], ["brqplain (>= 0)"]]) do
  [loaded.full_name, loaded.loaded_from, [loaded.metadata["directory"], loaded.metadata["file"]], loaded.dependencies.map(&:to_s)]
end
check("Gem::Specification.load caches the spec by file", true) { Gem::Specification.load(probe_file).equal?(loaded) }
check("Gem::Specification.load of a missing file", [nil, nil]) { [Gem::Specification.load(File.join(home, "missing.gemspec")), Gem::Specification.load(nil)] }
check("Gem::Specification.load of a file that is not a spec", nil) { Gem::Specification.load(File.join(home, "gems", "probe-1.0", "lib", "probe.rb")) }
check("Gem::Specification.load of a spec in the gem home", ["probe-1.0", home, File.join(home, "gems"), File.join(home, "gems", "probe-1.0")]) { [loaded.full_name, loaded.base_dir, loaded.gems_dir, loaded.gem_dir] }

all_readers = {
  "name" => "authored",
  "version" => Gem::Version.new("1.2.3"),
  "summary" => "A summary over two lines",
  "description" => "A description",
  "authors" => ["Ann", "Bob"],
  "author" => "Ann",
  "email" => "ann@example.com",
  "homepage" => "https://example.com/authored",
  "licenses" => ["MIT", "Apache-2.0"],
  "license" => "MIT",
  "metadata" => { "source_code_uri" => "https://example.com/src" },
  "executables" => ["authored"],
  "executable" => "authored",
  "extensions" => [],
  "bindir" => "exe",
  "require_paths" => ["lib"],
  "raw_require_paths" => ["lib"],
  "require_path" => "lib",
  "platform" => "ruby",
  "original_platform" => "ruby",
  "full_name" => "authored-1.2.3",
  "original_name" => "authored-1.2.3",
  "spec_name" => "authored-1.2.3.gemspec",
  "file_name" => "authored-1.2.3.gem",
  "loaded_from" => authored_file,
  "base_dir" => home,
  "gems_dir" => File.join(home, "gems"),
  "spec_dir" => File.join(home, "specifications"),
  "spec_file" => authored_file,
  "gem_dir" => authored_dir,
  "full_gem_path" => authored_dir,
  "bin_dir" => File.join(authored_dir, "exe"),
  "full_require_paths" => [File.join(authored_dir, "lib")],
  "extensions_dir" => extensions_dir,
  "extension_dir" => extension_dir,
  "gem_build_complete_path" => File.join(extension_dir, "gem.build_complete"),
  "build_info_dir" => File.join(home, "build_info"),
  "build_info_file" => File.join(home, "build_info", "authored-1.2.3.info"),
  "cache_dir" => File.join(home, "cache"),
  "cache_file" => File.join(home, "cache", "authored-1.2.3.gem"),
  "doc_dir" => File.join(home, "doc", "authored-1.2.3"),
  "ri_dir" => File.join(home, "ri", "authored-1.2.3"),
  "content_address" => nil,
  "ruby_abi" => nil,
  "full_name_with_location" => "authored-1.2.3 in #{home}",
  "lib_dirs_glob" => File.join(authored_dir, "lib"),
  "source_paths" => ["lib"],
  "files" => ["README.md", "exe/authored", "lib/authored.rb", "test/authored_test.rb"],
  "test_files" => ["test/authored_test.rb"],
  "test_file" => "test/authored_test.rb",
  "has_unit_tests?" => true,
  "has_test_suite?" => true,
  "lib_files" => ["lib/authored.rb"],
  "extra_rdoc_files" => ["README.md"],
  "rdoc_options" => ["--main", "README.md"],
  "requirements" => ["libfoo"],
  "post_install_message" => "installed",
  "cert_chain" => [],
  "signing_key" => nil,
  "autorequire" => nil,
  "specification_version" => 4,
  "rubygems_version" => "3.5.0",
  "installed_by_version" => Gem::Version.new("0"),
  "activated" => false,
  "activated?" => false,
  "default_gem?" => false,
  "default_gem_priority" => -1,
  "ignored?" => false,
  "missing_extensions?" => false,
  "stubbed?" => false,
  "dependencies" => ["runtime_dep (~> 1.0)", "dev_dep (>= 2, development)"],
  "runtime_dependencies" => ["runtime_dep (~> 1.0)"],
  "development_dependencies" => ["dev_dep (>= 2, development)"],
  "removed_method_calls" => [],
  "sort_obj" => ["authored", Gem::Version.new("1.2.3"), -1],
  "to_s" => "#<Gem::Specification name=authored version=1.2.3>",
  "hash" => ["authored", Gem::Version.new("1.2.3"), "ruby", nil].hash,
  "matches_for_glob_dummy" => nil
}
all_readers.delete("matches_for_glob_dummy")
all_readers.each do |reader, expected|
  check("Gem::Specification##{reader} of an authored spec", expected) do
    value = authored.public_send(reader)
    value = value.map(&:to_s) if reader.end_with?("dependencies")
    value
  end
end
check("Gem::Specification#date of an authored spec", "2020-02-03") { authored.date.strftime("%Y-%m-%d") }
check("Gem::Specification#required_ruby_version of an authored spec", ">= 3.0") { authored.required_ruby_version.to_s }
check("Gem::Specification#required_rubygems_version of an authored spec", ">= 3.2") { authored.required_rubygems_version.to_s }
check("Gem::Specification#inspect of an authored spec", [true, true]) { [authored.inspect.start_with?("#<Gem::Specification:0x"), authored.inspect.end_with?(" authored-1.2.3>")] }
check("Gem::Specification#name_tuple of an authored spec", Gem::NameTuple.new("authored", Gem::Version.new("1.2.3"), "ruby")) { authored.name_tuple }
check("Gem::Specification#source of an authored spec", Gem::Source::Installed) { authored.source.class }
check("Gem::Specification#this of an authored spec", true) { authored.this.equal?(authored) }
check("Gem::Specification#to_spec of an authored spec", true) { authored.to_spec.equal?(authored) }
check("Gem::Specification#base_dir of a spec without loaded_from", Gem.dir) { Gem::Specification.new("n", "1").base_dir }
check("Gem::Specification#date of a spec without a date", Gem.source_date_epoch.utc.strftime("%Y-%m-%d")) { Gem::Specification.new("n", "1").date.strftime("%Y-%m-%d") }
check("Gem::Specification#date= with a string, a time and anything else", ["2020-02-03", "2021-03-04", Gem::Specification::TODAY.strftime("%Y-%m-%d")]) do
  s = Gem::Specification.new
  s.date = "2020-02-03"
  first = s.date.strftime("%Y-%m-%d")
  s.date = Time.utc(2021, 3, 4, 5, 6, 7)
  second = s.date.strftime("%Y-%m-%d")
  s.date = nil
  [first, second, s.date.strftime("%Y-%m-%d")]
end
check_raises("Gem::Specification#date= with a malformed string", Gem::InvalidSpecificationException, "invalid date format in specification: \"junk\"") { Gem::Specification.new.date = "junk" }
check("Gem::Specification#base_dir_priority", [0, 1]) { [authored.base_dir_priority([home, "x"]), authored.base_dir_priority(["x"])] }
check("Gem::Specification#installable_on_platform?", [true, true, true, false]) do
  linux = build.call
  linux.platform = "x86-linux"
  [authored.installable_on_platform?(Gem::Platform.local), authored.installable_on_platform?("ruby"), linux.installable_on_platform?(Gem::Platform.new("x86-linux")), linux.installable_on_platform?(Gem::Platform.new("arm64-darwin"))]
end
check("Gem::Specification#satisfies_requirement? of an authored spec", [true, false]) { [authored.satisfies_requirement?(Gem::Dependency.new("authored", ">= 1")), authored.satisfies_requirement?(Gem::Dependency.new("authored", ">= 2"))] }
check("Gem::Specification#<=> of authored specs", [0, -1, 1]) do
  [authored <=> build.call, authored <=> Gem::Specification.new("zzz", "1"), authored <=> Gem::Specification.new("aaa", "1")]
end
check("Gem::Specification#== of authored specs", [true, false, false]) { [authored == build.call, authored == Gem::Specification.new("authored", "9"), authored == "authored"] }
check("Gem::Specification#eql? of authored specs", [true, false]) { [authored.eql?(build.call), authored.eql?(Gem::Specification.new("authored", "1.2.3"))] }
check("Gem::Specification#hash of equal authored specs", true) { authored.hash == build.call.hash }

check("Gem::Specification#name=", "renamed") { s = build.call; s.name = "renamed"; s.name }
check("Gem::Specification#version=", [Gem::Version.new("2.0"), nil, Gem::Version.new("3")]) do
  s = build.call
  s.version = "2.0"
  first = s.version
  s.version = nil
  second = s.version
  s.version = Gem::Version.new("3")
  [first, second, s.version]
end
check("Gem::Specification#summary=", ["one two", "a-b", ""]) do
  s = build.call
  s.summary = "  one\n  two  "
  first = s.summary
  s.summary = "a-\n  b"
  second = s.summary
  s.summary = nil
  [first, second, s.summary]
end
check("Gem::Specification#description=", ["", "text"]) { s = build.call; s.description = nil; first = s.description; s.description = :text; [first, s.description] }
check("Gem::Specification#authors=", [["a", "b"], [], ["c"]]) do
  s = build.call
  s.authors = [["a"], "b", 3]
  first = s.authors
  s.authors = nil
  second = s.authors
  s.authors = "c"
  [first, second, s.authors]
end
check("Gem::Specification#author=", [["z"], "z"]) { s = build.call; s.author = "z"; [s.authors, s.author] }
check("Gem::Specification#email=", "x@example.com") { s = build.call; s.email = "x@example.com"; s.email }
check("Gem::Specification#homepage=", "https://example.org") { s = build.call; s.homepage = "https://example.org"; s.homepage }
check("Gem::Specification#licenses=", [["BSD-2-Clause"], []]) { s = build.call; s.licenses = "BSD-2-Clause"; first = s.licenses; s.licenses = nil; [first, s.licenses] }
check("Gem::Specification#license=", [["GPL-2.0"], "GPL-2.0"]) { s = build.call; s.license = "GPL-2.0"; [s.licenses, s.license] }
check("Gem::Specification#metadata=", { "k" => "v" }) { s = build.call; s.metadata = { "k" => "v" }; s.metadata }
check("Gem::Specification#bindir=", ["bin2", File.join(authored_dir, "bin2")]) { s = build.call; s.bindir = "bin2"; [s.bindir, s.bin_dir] }
check("Gem::Specification#cert_chain=", [["pem"], []]) { s = build.call; s.cert_chain = ["pem"]; first = s.cert_chain; s.cert_chain = []; [first, s.cert_chain] }
check("Gem::Specification#signing_key=", "key.pem") { s = build.call; s.signing_key = "key.pem"; s.signing_key }
check("Gem::Specification#post_install_message=", "hi") { s = build.call; s.post_install_message = "hi"; s.post_install_message }
check("Gem::Specification#autorequire=", "lib2") { s = build.call; s.autorequire = "lib2"; s.autorequire }
check("Gem::Specification#rubygems_version=", "1.0") { s = build.call; s.rubygems_version = "1.0"; s.rubygems_version }
check("Gem::Specification#specification_version=", 3) { s = build.call; s.specification_version = 3; s.specification_version }
check("Gem::Specification#installed_by_version=", [Gem::Version.new("3.4"), Gem::Version.new("3.4")]) { s = build.call; s.installed_by_version = "3.4"; [s.installed_by_version, s.installed_by_version] }
check("Gem::Specification#requirements=", [["a"], ["b"]]) { s = build.call; s.requirements = "a"; first = s.requirements; s.requirements = ["b"]; [first, s.requirements] }
check("Gem::Specification#rdoc_options=", [["--x"], ["--y"]]) { s = build.call; s.rdoc_options = "--x"; first = s.rdoc_options; s.rdoc_options = ["--y"]; [first, s.rdoc_options] }
check("Gem::Specification#extra_rdoc_files=", [["R"], ["S"]]) { s = build.call; s.extra_rdoc_files = "R"; first = s.extra_rdoc_files; s.extra_rdoc_files = ["S"]; [first, s.extra_rdoc_files] }
check("Gem::Specification#executables=", [["x"], ["y"]]) { s = build.call; s.executables = "x"; first = s.executables; s.executables = ["y"]; [first, s.executables] }
check("Gem::Specification#executable=", [["z"], "z"]) { s = build.call; s.executable = "z"; [s.executables, s.executable] }
check("Gem::Specification#extensions=", [["ext/extconf.rb"], [File.join(extension_dir), "lib"], true, true]) do
  s = build.call
  s.extensions = "ext/extconf.rb"
  [s.extensions, s.require_paths, s.missing_extensions?, s.ignored?]
end
check("Gem::Specification#files=", [["a"], ["b"]]) { s = build.call; s.files = "a"; s.instance_variable_set(:@executables, []); s.instance_variable_set(:@extra_rdoc_files, []); s.instance_variable_set(:@test_files, []); first = s.files; s.files = ["b"]; [first, s.files] }
check("Gem::Specification#test_files=", [["t"], ["u"]]) { s = build.call; s.test_files = "t"; first = s.test_files; s.test_files = ["u"]; [first, s.test_files] }
check("Gem::Specification#test_file=", [["t.rb"], "t.rb"]) { s = build.call; s.test_file = "t.rb"; [s.test_files, s.test_file] }
check("Gem::Specification#require_paths=", [["a", "b"], ["c"]]) { s = build.call; s.require_paths = ["a", "b"]; first = s.require_paths; s.require_paths = "c"; [first, s.require_paths] }
check("Gem::Specification#require_path=", [["lib2"], "lib2"]) { s = build.call; s.require_path = "lib2"; [s.require_paths, s.require_path] }
check("Gem::Specification#required_ruby_version=", [">= 3.1", "= 3.2.0", "~> 3.0"]) do
  s = build.call
  s.required_ruby_version = ">= 3.1"
  first = s.required_ruby_version.to_s
  s.required_ruby_version = "= 3.2.0.1"
  second = s.required_ruby_version.to_s
  s.required_ruby_version = Gem::Requirement.new("~> 3.0")
  [first, second, s.required_ruby_version.to_s]
end
check("Gem::Specification#required_rubygems_version=", [">= 1", "< 4"]) { s = build.call; s.required_rubygems_version = ">= 1"; first = s.required_rubygems_version.to_s; s.required_rubygems_version = Gem::Requirement.new("< 4"); [first, s.required_rubygems_version.to_s] }
check("Gem::Specification#loaded_from=", [probe_file, File.join(home, "gems", "probe-1.0")]) { s = Gem::Specification.new("probe", "1.0"); s.loaded_from = probe_file; [s.loaded_from, s.gem_dir] }
check("Gem::Specification#base_dir=", ["/elsewhere", "/elsewhere/gems"]) { s = build.call; s.base_dir = "/elsewhere"; [s.base_dir, s.gems_dir] }
check("Gem::Specification#extension_dir=", "/ext") { s = build.call; s.extension_dir = "/ext"; s.extension_dir }
check("Gem::Specification#full_gem_path=", ["/gem", "/gem"]) { s = build.call; s.full_gem_path = "/gem"; [s.full_gem_path, s.gem_dir.sub(authored_dir, "/gem")] }
check("Gem::Specification#ignored=", [true, false]) { s = build.call; s.ignored = true; first = s.ignored?; s.ignored = false; [first, s.ignored?] }
check("Gem::Specification#activated=", [true, true]) { s = build.call; s.activated = true; [s.activated, s.activated?] }
check("Gem::Specification#platform=", [["ruby", "ruby"], ["x86-mswin32", "x86-mswin32"], ["x86-linux", "x86-linux"], ["arm64-darwin", "arm64-darwin"], [Gem::Platform.local.to_s, Gem::Platform.local.to_s]]) do
  results = ["ruby", "mswin32", "i586-linux", "arm64-darwin", Gem::Platform::CURRENT].map do |value|
    s = build.call
    s.platform = value
    [s.platform.to_s, s.platform.to_s]
  end
  results
end
check("Gem::Specification#platform= with a platform keeps the original platform", ["arm64-darwin", "authored-1.2.3-arm64-darwin", "authored-1.2.3-arm64-darwin"]) do
  s = build.call
  s.platform = "arm64-darwin"
  [s.original_platform, s.full_name, s.original_name]
end
check("Gem::Specification#original_platform=", "x86-linux") { s = build.call; s.original_platform = "x86-linux"; s.original_platform }
check("Gem::Specification#add_dependency", [["runtime_dep (~> 1.0)", "dev_dep (>= 2, development)", "plain (>= 0)", "two (>= 1, < 3)"], [:runtime, :runtime]]) do
  s = build.call
  s.add_dependency "plain"
  s.add_dependency "two", ">= 1", "< 3"
  [s.dependencies.map(&:to_s), s.dependencies.last(2).map(&:type)]
end
check("Gem::Specification#add_dependency with a dependency object", ["obj (~> 4)"]) do
  s = Gem::Specification.new("n", "1")
  s.add_dependency Gem::Dependency.new("obj", "~> 4")
  s.dependencies.map(&:to_s)
end
check("Gem::Specification#add_runtime_dependency", [["rt (~> 2)"], [:runtime]]) { s = Gem::Specification.new("n", "1"); s.add_runtime_dependency "rt", "~> 2"; [s.dependencies.map(&:to_s), s.dependencies.map(&:type)] }
check("Gem::Specification#add_development_dependency", [["dd (>= 0, development)"], [:development]]) { s = Gem::Specification.new("n", "1"); s.add_development_dependency "dd"; [s.dependencies.map(&:to_s), s.dependencies.map(&:type)] }
check("Gem::Specification#add_bindir", [["exe/a", "exe/b"], nil, "plain"]) do
  s = build.call
  s.bindir = "exe"
  first = s.add_bindir(["a", "b"])
  s.bindir = nil
  [first, s.add_bindir(nil), s.add_bindir("plain")]
end
check("Gem::Specification#sanitize_string", [nil, "text", "42"]) { [authored.sanitize_string(nil), authored.sanitize_string("text"), authored.sanitize_string(42)] }
check("Gem::Specification#sanitize", ["s", "d", "m", ["1", "2"]]) do
  s = build.call
  s.summary = :s
  s.description = :d
  s.post_install_message = :m
  s.authors = ["1", "2"]
  s.sanitize
  [s.summary, s.description, s.post_install_message, s.authors]
end
check("Gem::Specification#abbreviate", [[], [], [], [], []]) do
  s = build.call
  s.abbreviate
  [s.files, s.test_files, s.rdoc_options, s.extra_rdoc_files, s.cert_chain].map { |list| list - ["exe/authored"] }
end
check("Gem::Specification#default_value", [[], "bin", nil, 4]) { [authored.default_value(:authors), authored.default_value(:bindir), authored.default_value(:name), authored.default_value(:specification_version)] }
check("Gem::Specification#normalize", [["a", "b"], ["x"], ["t"]]) do
  s = Gem::Specification.new("n", "1")
  s.files = ["b", "a", "a"]
  s.extensions = ["x", "x"]
  s.test_files = ["t", "t"]
  s.normalize
  [s.instance_variable_get(:@files), s.extensions, s.test_files]
end
check("Gem::Specification#for_cache", [[], ["exe/authored", "README.md"].sort, "authored"]) do
  cached = authored.for_cache
  [cached.test_files, cached.files, cached.name]
end
check("Gem::Specification#reset_nil_attributes_to_default", [nil, [], "bin", ">= 0"]) do
  s = Gem::Specification.new("n", "1")
  s.instance_variable_set(:@authors, nil)
  s.instance_variable_set(:@bindir, nil)
  s.instance_variable_set(:@required_ruby_version, nil)
  result = s.reset_nil_attributes_to_default
  [result, s.authors, s.bindir, s.required_ruby_version.to_s]
end
check("Gem::Specification#flatten_require_paths", [["lib", "ext"]]) { s = Gem::Specification.new("n", "1"); s.require_paths = [["lib", "ext"]]; s.flatten_require_paths; [s.raw_require_paths] }
check("Gem::Specification#keep_only_files_and_directories", [[probe_file], [], []]) do
  s = Gem::Specification.new("n", "1")
  s.files = [home, probe_file]
  s.extensions = [home]
  s.test_files = [home]
  s.extra_rdoc_files = []
  s.executables = []
  s.keep_only_files_and_directories
  [s.instance_variable_get(:@files), s.extensions, s.instance_variable_get(:@test_files)]
end
check("Gem::Specification#internal_init", [nil, authored_dir + "/exe"]) { s = build.call; [s.internal_init, s.bin_dir] }
check("Gem::Specification#method_missing of a removed method", [nil, [:rubyforge_project=, :mark_version]]) do
  s = build.call
  s.rubyforge_project = "x"
  [s.mark_version, s.removed_method_calls]
end
check_raises("Gem::Specification#method_missing of an unknown method", NoMethodError, "undefined method 'unknown_attribute' for an instance of Gem::Specification") { authored.unknown_attribute }
check("Gem::Specification#respond_to? of a removed method", false) { authored.respond_to?(:mark_version) }
check("Gem::Specification#conflicts", {}) { authored.conflicts }
check("Gem::Specification#has_conflicts?", false) { authored.has_conflicts? }
check("Gem::Specification#raise_if_conflicts", nil) { authored.raise_if_conflicts }
check("Gem::Specification#_dump", ["x", "1", Time.utc(2026, 1, 2), ["MIT"], 19]) do
  spec = Gem::Specification.new("x", "1") { |s| s.date = "2026-01-02"; s.license = "MIT" }
  dumped = Marshal.load(spec._dump(-1))
  [dumped[2], dumped[3].to_s, dumped[4], dumped[17], dumped.size]
end
check("Gem::Specification#conflicts_when_loaded_with?", [false, true]) do
  other = Gem::Specification.new("other", "1")
  other.add_dependency "authored", "< 1"
  [authored.conflicts_when_loaded_with?([Gem::Specification.new("x", "1")]), authored.conflicts_when_loaded_with?([other])]
end
check("Gem::Specification#dependent_gems", [[], *[[["net-http-0.11.1", "uri (>= 0.11.1)", ["uri-1.1.4"]], ["open-uri-0.5.0", "uri (>= 0)", ["uri-1.1.4"]]]] * 2]) do
  uri = Gem::Specification.find_by_name("uri")
  shape = lambda { |list| list.map { |spec, dep, sats| [spec.full_name, dep.to_s, sats.map(&:full_name)] } }
  [Gem::Specification.new("none", "1").dependent_gems, shape.call(uri.dependent_gems), shape.call(uri.dependent_gems(false))]
end
check_raises("Gem::Specification#dependent_specs", Gem::MissingSpecError) { authored.dependent_specs }
check("Gem::Specification#dependent_specs of a spec whose dependencies are in the bundle", ["brqplain-0.0.1"]) { loaded.dependent_specs.map(&:full_name) }
check("Gem::Specification#traverse", [["probe-1.0", "brqplain", "brqplain-0.0.1", ["probe-1.0", "brqplain-0.0.1"]]]) do
  seen = []
  loaded.traverse { |from, dep, to, trail| seen << [from.full_name, dep.name, to.full_name, trail.map(&:full_name)] }
  seen
end
check("Gem::Specification#contains_requirable_file?", [true, true, false]) { [loaded.contains_requirable_file?("probe"), loaded.contains_requirable_file?("probe_extra.rb"), loaded.contains_requirable_file?("missing")] }
check("Gem::Specification#matches_for_glob", [[File.join(home, "gems", "probe-1.0", "lib", "probe.rb"), File.join(home, "gems", "probe-1.0", "lib", "probe_extra.rb")]]) { [loaded.matches_for_glob("probe*").sort] }
check("Gem::Specification#plugins", []) { loaded.plugins }
check("Gem::Specification#to_fullpath", [nil, File.join(home, "gems", "probe-1.0", "lib", "probe.rb"), nil]) do
  inactive = Gem::Specification.load(probe_file).dup
  first = inactive.to_fullpath("probe")
  inactive.activated = true
  [first, inactive.to_fullpath("probe"), inactive.to_fullpath("missing")]
end
check("Gem::Specification#build_args", [[], ["--with-x=1", "--flag"]]) do
  s = Gem::Specification.new("buildinfo", "1.0")
  s.loaded_from = File.join(home, "specifications", "buildinfo-1.0.gemspec")
  [authored.build_args, s.build_args]
end
addressed = lambda do |address = "78be552b"|
  Gem::Specification.new("addressed", "1.0") do |s|
    s.platform = "x86_64-linux"
    s.required_ruby_version = "~> 4.1.0"
    s.content_address = address
  end
end
check("Gem::Specification#content_address= names the gem by its contents", ["78be552b", "4.1", "addressed-1.0-78be552b", "addressed-1.0-x86_64-linux"]) { [addressed.call.content_address, addressed.call.ruby_abi, addressed.call.full_name, addressed.call(nil).full_name] }
check("Gem::Specification#== compares the content address", [true, false, false]) { [addressed.call == addressed.call, addressed.call == addressed.call(nil), addressed.call.eql?(addressed.call(nil))] }
check("Gem::Specification#spec_dir of a content addressed spec", [File.join(Gem.dir, "specifications", "4.1"), ["/gems", "/gems/specifications/4.1"]]) do
  s = addressed.call
  s.loaded_from = "/gems/specifications/4.1/addressed-1.0-78be552b.gemspec"
  [addressed.call.spec_dir, [s.base_dir, s.spec_dir]]
end
check("Gem::Specification#to_ruby of a content addressed spec", ["# stub: addressed 1.0 78be552b lib", "# stub-target: platform=x86_64-linux", "  s.content_address = \"78be552b\".freeze if s.respond_to? :content_address="]) { addressed.call.to_ruby.lines(chomp: true).grep(/stub|content_address/) }
check("Gem::Specification#rdoc_options= takes a Hash apart", [["--title", "x", "--main"]]) { [Gem::Specification.new { |s| s.rdoc_options = [{ "--title" => "x" }, "--main"] }.rdoc_options] }
check("Gem::Specification#to_ruby", File.read(File.join(home, "authored_to_ruby.txt"))) { build.call.to_ruby }
check("Gem::Specification#to_ruby_for_cache", File.read(File.join(home, "authored_to_ruby_for_cache.txt"))) { build.call.to_ruby_for_cache }
check("Gem::Specification#pretty_print", File.read(File.join(home, "authored_pretty_print.txt"))) { PP.pp(build.call, +"") }
check("Gem::Specification#validate_for_resolution", [nil, "missing value for attribute summary"]) do
  good = Gem::Specification.new("validgem", "1.0") { |s| s.summary = "Valid"; s.authors = ["Ann"] }
  message = begin
    Gem::Specification.new("badgem", "1.0").validate_for_resolution
    nil
  rescue Gem::InvalidSpecificationException => e
    e.message
  end
  [good.validate_for_resolution, message]
end

FIND_PATHS = ["bigdecimal", "bigdecimal/util", "drb/drb", "date", "brqplain", "nonexistent/thing"]
check("Gem::Specification.find_by_path", ["bigdecimal-4.1.3", "bigdecimal-4.1.3", "drb-2.3.0", "date-3.6.0", nil, nil]) { FIND_PATHS.map { |path| Gem::Specification.find_by_path(path)&.full_name } }
["bigdecimal", "json", "net/http", "nonexistent/thing"].each { |path| puts "Gem::Specification.find_inactive_by_path #{path} #{Gem::Specification.find_inactive_by_path(path)&.full_name.inspect}" }
check("Gem::Specification.find_inactive_by_path", [nil, nil]) { [Gem::Specification.find_inactive_by_path("bigdecimal"), Gem::Specification.find_inactive_by_path("nonexistent/thing")] }

check_finish
