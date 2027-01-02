require "digest"
require "fileutils"
require "open3"
require "tmpdir"
require_relative "../../lib/generator"

class Joined
  class Told < Cruby
    %i[plan database].each do |name|
      define_method(name) do
        made = File.join(@build, "Makefile")
        file = "#{@build}.#{name}.#{Digest::SHA256.hexdigest([File.read(made), *Dir.glob(File.join(@root, "{*.mk,depend,template/Makefile.in}")).sort.map { |path| File.read(path) }].join)}"
        next File.read(file).then { |text| name == :plan ? text.lines : text } if File.exist?(file)

        super().tap { |told| File.write("#{file}.#{$$}", [*told].join).then { File.rename("#{file}.#{$$}", file) } }
      end
      private name
    end
  end

  attr_reader :output

  def initialize(cruby, picoruby, work, output, place)
    @output, @cruby, @work = place, cruby, work
    FileUtils.mkdir_p(File.join(place, "engine"))
    (Dir.children(output) - %w[engine bin]).each { |name| File.symlink(File.join(output, name), File.join(place, name)) }
    FileUtils.cp_r(File.join(output, "bin"), place)
    (Dir.children(File.join(output, "engine")) - ["core.so"]).each { |name| FileUtils.cp_r(File.join(output, "engine", name), File.join(place, "engine")) }
    join(picoruby, output)
    here = Zone.new(work, place)
    Interpreter.new(picoruby, cruby, Library.new(place, here.published), here).begins
  end

  def extension(name, text)
    made = File.join(@output, "made")
    FileUtils.mkdir_p(made)
    source = File.join(made, "#{name}.c")
    File.write(source, text)
    { "made" => File.join(@work, "compiler"), "tool" => "gcc" }.each do |place, compiler|
      FileUtils.mkdir_p(File.join(@output, place))
      object = File.join(@output, place, "#{name}.o")
      system(compiler, *headers, "-w", "-fPIC", "-c", source, "-o", object, exception: true)
      system("gcc", "-shared", "-o", object.sub(/o\z/, "so"), object, exception: true)
    end
  end

  def headers = [File.join(@cruby, "include"), *Dir.glob(File.join(@work, "cruby", ".ext", "include", "*"))].flat_map { |path| ["-I", path] }

  def steps(more, all: false)
    Dir.mktmpdir do |room|
      zone = Zone.new(@work, @output)
      recipe = File.join(room, "recipe.rb")
      File.write(recipe, Recipe.new(zone.picoruby, zone.source, Library.new(@output, zone.published), [], File.join(room, "flags")).text + more)
      command = all ? ["rake"] : Interpreter.making(zone.picoruby, recipe)
      text, status = Open3.capture2e({ "MRUBY_CONFIG" => recipe }, *command, "--dry-run", chdir: zone.picoruby)
      [text, status.exitstatus]
    end
  end

  def run(program, *names, tool: false, limit: 60, options: [], more: {})
    environment = { "PATH" => "#{tool ? File.dirname(RbConfig.ruby) : "#{@output}/bin"}:/usr/bin:/bin", "LANG" => "C.UTF-8", "HOME" => @output }.merge(more)
    features = names.map { |name| "-r#{File.join(@output, tool ? "tool" : "made", name)}" }
    text, status = Open3.capture2e(environment, "timeout", limit.to_s, "ruby", *options, *features, "-e", program, unsetenv_others: true)
    [text, status.exitstatus || status.termsig]
  end

  private

  def join(picoruby, output)
    zone = Zone.new(@work, output)
    made = Told.new(@cruby, zone, "#{@output}.log")
    FileUtils.mkdir_p(room = File.join(@output, "core"))
    File.symlink(File.join(zone.core, "done"), File.join(room, "done"))
    core = Core.new(made, Interpreter.new(picoruby, @cruby, Library.new(output, zone.published), zone), room)
    core.send(:fixed)
    core.instance_variable_set(:@done, true)
    parts = Dir.glob(File.join(zone.core, "done", "*.o")).map { |file| File.basename(file) }.sort - %w[asked.o world.o agreed.o ends.o]
    system(*core.send(:linking, [*Core::OBJECTS, "world.o", "agreed.o", *parts, "ends.o"], File.join(@output, "engine", "core.so")), exception: true)
  end
end
