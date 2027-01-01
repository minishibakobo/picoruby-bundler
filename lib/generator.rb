require "digest"
require "fileutils"
require "json"
require "rbconfig"
require "shellwords"
require "tmpdir"
require_relative "generator/core"
require_relative "generator/cruby"
require_relative "generator/interpreter"
require_relative "generator/library"
require_relative "generator/made"
require_relative "generator/packages"
require_relative "generator/pin"
require_relative "generator/recipe"
require_relative "generator/values"
require_relative "generator/zone"

class Generator
  def initialize(rubygems, cruby, picoruby, revision, output, kept = nil)
    @revision = revision
    @rubygems, @cruby, @picoruby, @output, @kept = [rubygems, cruby, picoruby, output, kept].map { |path| path && File.expand_path(path) }
  end

  def run
    Pin.check(@cruby)
    return Dir.mktmpdir { |work| at_once(Zone.new(ENV["GENERATOR_WORK"] || work, @output)) } unless @kept

    zone = Zone.new(File.join(@kept, "work"), @output)
    zone.enter
    base = File.join(@kept, "base")
    packages = based?(base, zone) || ground(base, zone)
    FileUtils.rm_rf(@output)
    FileUtils.cp_r(File.join(base, "output"), @output, preserve: true)
    packages.write
  end

  private

  def at_once(zone)
    zone.enter
    make(zone, Library.new(@output, zone.published), zone).write
  end

  def based?(base, zone)
    told = File.join(base, "told")
    return unless File.file?(told)

    told = JSON.parse(File.read(told))
    return unless told["key"] == key(base)

    FileUtils.rm_rf(zone.published)
    packages = Packages.new(@rubygems, zone, File.join(base, "work", "compiler")).unpack_all
    packages if Library.new(nil, zone.published).holds?(told["answers"])
  end

  def ground(base, zone)
    FileUtils.rm_rf([base, zone.published])
    made = Zone.new(File.join(base, "work"), File.join(base, "output"))
    library = Library.new(made.output, zone.published)
    packages = make(made, library, zone)
    (Dir.children(made.work) - %w[compiler kept.json]).each { |name| FileUtils.rm_rf(File.join(made.work, name)) }
    File.write(File.join(base, "told"), JSON.generate(key: key(base), answers: library.answers))
    packages
  end

  def key(base) = [Made.here, Pin::REVISION, @revision, Made::ROOT, RbConfig.ruby, base, *[@cruby, @picoruby].map { |place| Made.content(place) }, Made.tools].join(" ")

  def make(zone, library, own)
    FileUtils.mkdir_p(File.join(zone.output, "engine"))
    library.write
    cruby = Cruby.new(@cruby, zone, "#{zone.output}.log")
    interpreter = Interpreter.new(@picoruby, cruby.root, library, zone)
    cruby.prepare
    interpreter.prepare
    core = Core.new(cruby, interpreter, zone.core)
    core.write(File.join(zone.output, "engine", "core.so"))
    compiler = compiler(core, cruby, zone, own)
    library.extend(cruby.extend(compiler))
    packages = Packages.new(@rubygems, own, compiler).unpack_all
    interpreter.write(core.asked, core.texts)
    Made.write(zone.output, @revision)
    packages
  end

  def compiler(core, cruby, zone, own)
    kept, file = %w[kept.json compiler].map { |name| File.join(zone.work, name) }
    File.write(kept, JSON.generate(kept: core.half.kept, noted: core.noted))
    script = File.join(__dir__, "generator", "extension.rb")
    hidden = [cruby.root, zone.output, zone.work, own.work].uniq.map { |place| "-ffile-prefix-map=#{place}=." }.shelljoin
    File.write(file, "#!/bin/sh\nexec #{[RbConfig.ruby, "--disable-gems", script, kept, "gcc"].shelljoin} #{hidden} \"$@\" -g0\n")
    FileUtils.chmod(0o755, file)
    file
  end
end
