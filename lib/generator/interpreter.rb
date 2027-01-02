require "etc"
require_relative "maker"
require_relative "opcodes"
require_relative "syntax"
require_relative "waits"
require "open3"
require "shellwords"
require "timeout"

class Interpreter
  STARTER = <<~'SHELL'
    #!/bin/sh
    own=$(readlink -f "$0")
    root=${own%%/*/*}
    line='
    '
    ENGINE_FIRST=
    for word in $RUBYOPT; do
      case "$word" in
        -r?*) ENGINE_FIRST="$ENGINE_FIRST${word#-r}$line" ;;
        *) set -- "$word" "$@" ;;
      esac
    done
    left=$# leading=1
    while [ "$left" -gt 0 ]; do
      case "$leading:$1" in
        1:-r?*) ENGINE_FIRST="$ENGINE_FIRST${1#-r}$line" ;;
        1:-I?* | 1:-w | 1:-W*) set -- "$@" "$1" ;;
        *) leading=; set -- "$@" "$1" ;;
      esac
      shift
      left=$((left - 1))
    done
    export ENGINE_FIRST
    exec "$root/engine/%<program>s" -r"$root/engine/first.rb" "$@"
  SHELL
  FIRST = <<~'RUBY'
    Task.new(name: "first", priority: 0) do
      given = $LOAD_PATH.dup
      __load_extension(File.join(__dir__, "core.so"), "root_land")
      %<places>p.each { |place| $LOAD_PATH.push(File.expand_path("../#{place}", __dir__)) }
      __load_extension(File.join(__dir__, "core.so"), "root_ready")
      load File.join(__dir__, "values.rb")
      $LOAD_PATH.unshift(*given)
      at_exit do
        (Thread.list - [Thread.current]).each(&:kill).each do |thread|
          thread.join
        rescue Exception
          next
        end
      end
      [*%<features>p, *ENV.delete("ENGINE_FIRST").to_s.split("\n")].each { |feature| require feature }
      __load_extension(File.join(__dir__, "core.so"), "root_opened")
    rescue SystemExit => error
      exit!(error.status)
    rescue Exception => error
      $stderr.write(error.full_message)
      exit!(1)
    end
  RUBY
  MAGIC = "\x7FELF".b
  PATIENCE = 10

  def self.making(tree, recipe)
    File.write("#{recipe}.rake", "load #{File.join(tree, "Rakefile").dump}\nRake.application.top_level_tasks.replace([#{Recipe::PROGRAMS.dump}])\n")
    ["rake", "--jobs", Etc.nprocessors.to_s, "--rakefile", "#{recipe}.rake"]
  end

  def initialize(source, cruby, library, zone)
    @source, @cruby, @library, @output, @work = source, cruby, library, zone.output, zone.work
    @tree = zone.picoruby
    @recipe, @flags = %w[recipe.rb flags].map { |name| File.join(@work, name) }
  end

  def prepare
    FileUtils.cp_r(@source, @tree) unless File.exist?(@tree)
    build([])
  end

  def flags
    @given ||= Shellwords.split(File.read(@flags)).map { |word| word.match?(/\A-I[^\/]/) ? "-I#{File.expand_path(word[2..], @tree)}" : word } + ["-I#{File.join(@tree, "build", "host", "include")}"]
  end

  def maker = @maker ||= Maker.new(@source)

  def scripts = Dir.glob(File.join(@source, "mrbgems", "**", "mrblib", "**", "*.rb")).sort

  def waits(border) = Waits.new(@source, Waits.parted(border)).list

  def frames(border) = Waits.new(@source, Waits.frames(border)).list

  def compilers = Dir.glob(File.join(@source, "mrbgems", "*compiler*", "src", "*.c")).sort.map { |file| File.binread(file) }.uniq

  def opcodes
    @opcodes ||= Opcodes.new(Dir.glob(File.join(@tree, "mrbgems", "*compiler*", "src", "*.c")).sort.select { |file| File.binread(file).match?(/\bcase\s+\w+_NODE\s*:/) }.map { |file| Syntax.file(file, flags) }, Syntax.file(maker.machine.sub(@source, @tree) + "/vm.c", flags))
  end

  def write(names, texts)
    chosen = File.basename(choose(programs(@tree), @work))
    build(names, chosen)
    program = programs(@tree).find { |file| File.basename(file) == chosen }
    place(program)
    begins
    File.write(File.join(@output, "engine", "values.rb"), texts.map { |name, text| own(name, text) }.join + Values.new(program, Values.uses(@source)).text)
  end

  def begins = File.write(File.join(@output, "engine", "first.rb"), format(FIRST, places: Library::PLACES, features: first))

  private

  def own(name, text)
    place = File.join(@output, "engine", "core")
    FileUtils.mkdir_p(place)
    File.write(File.join(place, "#{name}.rb"), text)
    "eval(File.read(File.join(__dir__, \"core\", \"#{name}.rb\")), TOPLEVEL_BINDING, \"<internal:#{name}>\")\n"
  end

  def build(names, program = nil)
    File.write(@recipe, Recipe.new(@tree, @cruby, @library, names, @flags, program).text)
    log = "#{@output}.log"
    environment = { "MRUBY_CONFIG" => @recipe, "CFLAGS" => "-O2 -ffile-prefix-map=#{@tree}=." }
    done = system(environment, *Interpreter.making(@tree, @recipe), chdir: @tree, out: [log, "a"], err: [:child, :out])
    abort("PicoRuby does not build, see #{log}") unless done
  end

  def programs(tree)
    Dir.glob(File.join(tree, "build", "*", "bin", "*")).sort.select { |file| File.binread(file, MAGIC.size) == MAGIC }
  end

  def choose(candidates, work)
    asked = File.join(work, "asked.rb")
    File.write(asked, "puts ARGV.size * 21\n")
    candidates.find { |file| answer(file, asked) == "42\n" } || abort("no program of PicoRuby runs a file")
  end

  def answer(file, asked)
    Open3.popen2(file, asked, "one", "two", err: File::NULL, pgroup: true) do |input, output, thread|
      input.close
      Timeout.timeout(PATIENCE) { output.read }
    rescue Timeout::Error
      Process.kill("KILL", -thread.pid)
    end
  end

  def place(program)
    engine = File.join(@output, "engine")
    FileUtils.mkdir_p([engine, File.join(@output, "bin")])
    FileUtils.cp(program, engine)
    starter = File.join(@output, "bin", "ruby")
    File.write(starter, format(STARTER, program: File.basename(program)))
    FileUtils.chmod(0o755, starter)
  end

  def first
    @library.features(File.join(@cruby, "gem_prelude.rb")).select { |feature| @library.path(feature) }.uniq
  end
end
