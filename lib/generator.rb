require "fileutils"
require "json"
require "rbconfig"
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
  def initialize(rubygems, cruby, picoruby, revision, output)
    @revision = revision
    @rubygems, @cruby, @picoruby, @output = [rubygems, cruby, picoruby, output].map { |path| File.expand_path(path) }
  end

  def run
    Pin.check(@cruby)
    FileUtils.mkdir_p(File.join(@output, "engine"))
    kept = ENV["GENERATOR_WORK"]
    Dir.mktmpdir do |work|
      zone = Zone.new(kept || work, @output)
      zone.enter
      make(zone)
    end
  end

  private

  def make(zone)
    library = Library.new(@output, zone.published)
    library.write
    cruby = Cruby.new(@cruby, zone, "#{@output}.log")
    interpreter = Interpreter.new(@picoruby, @cruby, library, zone)
    cruby.prepare
    interpreter.prepare
    core = Core.new(cruby, interpreter, zone.core)
    core.write(File.join(@output, "engine", "core.so"), "#{@output}.ledger")
    compiler = compiler(core, cruby, zone)
    library.extend(cruby.extend(compiler))
    Packages.new(@rubygems, zone, compiler).write
    interpreter.write(core.asked, core.texts, core.table)
    Made.write(@output, @revision)
  end

  def compiler(core, cruby, zone)
    kept, file = %w[kept.json compiler].map { |name| File.join(zone.work, name) }
    File.write(kept, JSON.generate(kept: core.half.kept, noted: core.noted, place: zone.core))
    script = File.join(__dir__, "generator", "extension.rb")
    File.write(file, "#!/bin/sh\nexec #{RbConfig.ruby} --disable-gems #{script} #{kept} gcc -ffile-prefix-map=#{cruby.root}=. -ffile-prefix-map=#{@output}=. -ffile-prefix-map=#{zone.work}=. \"$@\" -g0\n")
    FileUtils.chmod(0o755, file)
    file
  end
end
