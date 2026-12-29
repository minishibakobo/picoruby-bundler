require "bundler"
require "tmpdir"
require_relative "../../lib/bundler/picoruby"
require_relative "../../tools/cache_key"

PICORUBY = Bundler::Picoruby
RULE = "mrbgems/a/mrbgem.rake"
SOURCE = "mrbgems/a/src/a.c"
COMPILER = <<~'SH'
  #!/bin/sh
  case "$1" in
    --version) cat "$0.version" ;;
    -print-file-name=libiconv.so) echo "$0.libiconv" ;;
    -print-file-name=*) echo "${1#*=}" ;;
    *) cat "$0.headers" ;;
  esac
SH
$failed = false

def check(name, expected)
  actual = yield
  $failed ||= actual != expected
  puts "#{actual == expected ? "ok" : "NG"} #{name}#{": expected #{expected.inspect} got #{actual.inspect}" unless actual == expected}"
end

def write(path, text, time = nil)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, text)
  File.utime(time, time, path) if time
end

class Sample
  attr_reader :root, :source, :record, :binary, :compiler

  def initialize(root)
    @root, @source, @compiler = root, File.join(root, "source"), File.join(root, "cc")
    @record, @binary = File.join(source, "build/build_inputs.json"), File.join(source, "build/picoruby")
    write(compiler, COMPILER)
    File.chmod(0o755, compiler)
    { version: "cc 1", libiconv: "library 1", headers: "header 1" }.each { |kind, text| write("#{compiler}.#{kind}", text) }
    { RULE => "rule 1", SOURCE => "source 1", "mrbgems/a/mrblib/a.rb" => "ruby 1" }.each { |path, text| write(file(path), text) }
    write(File.join(source, "vm.c"), "vm 1")
    system("git init -q && git add vm.c && git -c user.name=t -c user.email=t@example.com commit -qm t", chdir: source) or abort("git failed")
    build
  end

  def file(path) = File.join(root, "here", path)

  def inputs(revision = "revision 1")
    ENV["CC"] = compiler
    files = Dir.glob("**/*", base: file("")).sort.select { |path| File.file?(file(path)) }
    Bundler::Picoruby::BuildInputs.of(source, revision, files.to_h { |path| [path, file(path)] })
  ensure
    ENV.delete("CC")
  end

  def build
    write(binary, "binary of #{File.read(file(SOURCE))}")
    inputs.write(record, binary)
  end

  def built?(...) = inputs(...).built?(record, binary)

  def changed_files = inputs.changed_files(record)
end

def sample = Dir.mktmpdir { |root| yield Sample.new(root) }

def rebuilt_after(name)
  sample do |it|
    yield it
    check("#{name} asks for a build", false) { it.built? }
  end
end

sample do |it|
  check("the same inputs ask for no build", true) { it.built? }
  Dir.glob(it.file("**/*")).each { |path| File.utime(Time.now + 60, Time.now + 60, path) }
  check("later file times alone ask for no build", true) { it.built? }
  check("another revision of PicoRuby asks for a build", false) { it.built?("revision 2") }
end

rebuilt_after("a changed source with an old file time") { |it| write(it.file(SOURCE), "source 2", Time.at(0)) }
rebuilt_after("a new file") { |it| write(it.file("mrbgems/a/src/b.c"), "") }
rebuilt_after("a removed file") { |it| File.delete(it.file(SOURCE)) }
rebuilt_after("a changed file in the checkout of PicoRuby") { |it| write(File.join(it.source, "vm.c"), "vm 2") }
rebuilt_after("another version of the compiler") { |it| write("#{it.compiler}.version", "cc 2") }
rebuilt_after("another header of the system") { |it| write("#{it.compiler}.headers", "header 2") }
rebuilt_after("another library of the system") { |it| write("#{it.compiler}.libiconv", "library 2") }
rebuilt_after("a removed binary") { |it| File.delete(it.binary) }
rebuilt_after("a binary that is not the one of the build") { |it| write(it.binary, "another") }
rebuilt_after("a broken record") { |it| write(it.record, "{") }
sample do |it|
  Bundler::Picoruby::BuildInputs::VARIABLES.reject { |name| name == "CC" }.each do |name|
    before = ENV[name]
    ENV[name] = "/nonexistent"
    check("#{name} asks for a build", false) { it.built? }
  ensure
    ENV[name] = before
  end
  check("the variables of before ask for no build", true) { it.built? }
end

sample do |it|
  write(it.file(SOURCE), "source 2", Time.at(0))
  check("the objects of the other files stay after a change of one source", [SOURCE]) { it.changed_files }
  Bundler::Picoruby::BuildInputs.forget_binary(it.record)
  write(it.file(SOURCE), "source 1", Time.at(0))
  check("a build that failed is not taken for that of the sources before", false) { it.built? }
  check("a build after a failed one starts from nothing", nil) { it.changed_files }
end

sample do |it|
  write("#{it.compiler}.version", "cc 2")
  check("another compiler starts from nothing", nil) { it.changed_files }
end

sample do |it|
  check("a build without a :spinel group records nothing of one", false) { it.inputs.values.key?("spinel") }
  values = { "names" => ["a"], "gems" => { "a" => "1", "b" => "1" }, "tool" => "t", "compiler" => "c" }
  with = ->(spinel) { Bundler::Picoruby::BuildInputs.of(it.source, "revision 1", {}, spinel).values["spinel"] }
  check("the :spinel group is an input", values) { with.call(values) }
  problem = ->(recorded, now) { Bundler::Picoruby::Spinel.problem(recorded, now) }
  check("the same group is no problem", nil) { problem.call(values, values) }
  check("no group and no build with one are no problem", nil) { problem.call(nil, nil) }
  check("a group that the build lacks", "PicoRuby was built without the gems of the :spinel group (a)") { problem.call(nil, values) }
  check("a group that the Gemfile lacks", "PicoRuby was built with gems of a :spinel group that the Gemfile no longer has (a)") { problem.call(values, nil) }
  check("another version of a dependency", "the :spinel group has changed since PicoRuby was built: b") { problem.call(values, values.merge("gems" => { "a" => "1", "b" => "2" })) }
  check("a spinel that is not there leaves the build usable", nil) { problem.call(values, values.merge("compiler" => nil)) }
end

Dir.mktmpdir do |build|
  record, object = File.join(build, "build_inputs.json"), File.join(build, "a.o")
  file = File.expand_path("../../mrbgems/picoruby-cruby-core/mrblib/range.rb", __dir__)
  path, rule = "mrbgems/picoruby-cruby-core/mrblib/range.rb", "mrbgems/picoruby-cruby-core/mrbgem.rake"
  time = File.stat(file).mtime
  stale = lambda do |changed|
    inputs = Object.new
    inputs.define_singleton_method(:changed_files) { |_| changed }
    write(object, "")
    write(record, "{}")
    PICORUBY.discard_stale_objects(build, record, inputs)
    File.exist?(object)
  end
  check("a changed source keeps the objects and gets a new file time", [true, true]) { [stale.call([path]), File.stat(file).mtime > time] }
  check("a changed mrbgem.rake drops the objects", false) { stale.call([rule]) }
  check("inputs of another kind drop the objects", false) { stale.call(nil) }
ensure
  File.utime(time, time, file)
end

Dir.mktmpdir do |root|
  source, link = File.join(File.realpath(root), "source"), File.join(root, "link")
  FileUtils.mkdir_p(source)
  File.symlink(source, link)
  check("a checkout behind a symbolic link builds in its real directory", File.join(source, "build")) { PICORUBY.build_environment(link, "build")["MRUBY_BUILD_DIR"] }
end

files = PICORUBY::BUILD_FILES.map { |path| path.delete_prefix("#{File.expand_path("../..", __dir__)}/") }
tracked = IO.popen(%w[git ls-files mrbgems examples/build_config], chdir: File.expand_path("../..", __dir__), &:readlines).map(&:chomp).reject { |path| path.end_with?(".md") }
check("every file of the mrbgems and the build configs is an input", [true, []]) { [tracked.size > 100, tracked - files] }

Dir.mktmpdir do |directory|
  write(File.join(directory, "test/core/Gemfile.lock"), "json (3.3.2)")
  check("the lock files are found", ["test/core/Gemfile.lock"]) { CacheKey.bundles(directory).keys }
  before = CacheKey.of("ruby", CacheKey.bundles(directory))
  check("the same lock files have the same key", before) { CacheKey.of("ruby", CacheKey.bundles(directory)) }
  check("another CRuby has another key", false) { before == CacheKey.of("ruby 2", CacheKey.bundles(directory)) }
  write(File.join(directory, "test/core/Gemfile.lock"), "json (3.3.3)")
  check("another lock file has another key", false) { before == CacheKey.of("ruby", CacheKey.bundles(directory)) }
end

puts $failed ? "FAIL build_inputs" : "PASS build_inputs"
exit !$failed
