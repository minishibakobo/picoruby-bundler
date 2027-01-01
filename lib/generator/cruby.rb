require "etc"
require "fileutils"
require "open3"
require "shellwords"

class Cruby
  MEANT = /\A-(?:D|I|include\b)/
  INSTRUCTIONS = "insns.def"
  ASK = ["make", "-n", *%w[config.status GNUmakefile Makefile].flat_map { |file| ["-o", file] }].freeze

  attr_reader :root, :build

  def initialize(source, zone, log)
    @given, @root, @build, @log = source, zone.source, zone.cruby, log
    FileUtils.mkdir_p(@build)
  end

  def prepare
    FileUtils.rm_rf(@root)
    FileUtils.cp_r(File.realpath(@given), @root, preserve: true)
    configure = File.join(@root, "configure")
    File.exist?(File.join(@build, "Makefile")) || step(configure, *arguments, "CC=gcc", "RUSTC=no", "CPPFLAGS=-DUSE_MN_THREADS=0", "optflags=-O1", "debugflags=-g0")
    step("make", "-j#{Etc.nprocessors}", archive)
  end

  def flags = @flags ||= ["gcc", "-ffile-prefix-map=#{@root}=.", *lines.values.flat_map { |words| words.each_with_index.filter_map { |word, index| index.positive? && words[index - 1] == "-include" ? File.expand_path(word, @build) : (word.sub(/\A-I(?!\/)(.*)/) { "-I#{File.expand_path($1, @build)}" } if word.match?(MEANT)) } }.uniq]

  def files
    objects = plan.grep(/\bar\b.*#{Regexp.escape(archive)}/).join.split(archive, 2).last.split.grep(/\.o\z/)
    objects.uniq.filter_map { |object| [object, source(lines[object])] if lines[object] }
  end

  def libraries = @libraries ||= [*variable("MAINLIBS").split, "-lc"]

  def machine?(origin) = instructions.include?(File.basename(origin.to_s))

  def replaced?(origin) = origin.to_s.delete_prefix("#{@root}/").match?(%r{\Agc/\w+/})

  def extend(compiler)
    step("make", "-j#{Etc.nprocessors}", "CC=#{compiler}", "exts", "encs")
    place = File.join(@build, ".ext")
    Dir.glob("**/*.so", base: place).sort.to_h { |file| [file.split("/", 2).last, File.join(place, file)] }
  end

  private

  def arguments = Shellwords.split(RbConfig::CONFIG.fetch("configure_args")).reject { |word| word.match?(/\A(?:--with-(?:opt|extra|destdir)|--enable-shared|CC=|(?:opt|debug|cpp)flags=)/) }

  def step(*command)
    done = system(*command, chdir: @build, out: [@log, "a"], err: [:child, :out])
    abort("CRuby does not build at #{command.first(2).join(" ")}, see #{@log}") unless done
  end

  def capture(*command)
    text, error, status = Open3.capture3(*command, chdir: @build)
    abort("#{command.join(" ")} fails\n#{error}") unless status.success?
    text
  end

  def archive = @archive ||= variable("LIBRUBY_A")

  def plan = @plan ||= capture(*ASK, "-B", archive).gsub("\\\n", " ").lines

  def database = @database ||= Open3.capture2(*ASK, "-p", "showflags", chdir: @build, err: File::NULL).first

  def variable(name)
    text = database[/^#{name} :?= *(.*)$/, 1] or abort("the Makefile of CRuby has no #{name}")
    text.gsub(/\$[({](\w+)[)}]/) { variable($1) }
  end

  def instructions = @instructions ||= database.scan(/^(\S+):\s.*\b#{Regexp.escape(INSTRUCTIONS)}(?:\s|$)/).flatten.map { |file| File.basename(file) }

  def lines
    @lines ||= plan.grep(/ -c /).filter_map do |line|
      words = Shellwords.split(line)
      place = words.index("-o") and [words[place + 1], words]
    end.to_h
  end

  def source(words)
    name = words[words.index("-c") + 1]
    [@build, @root].map { |place| File.expand_path(name, place) }.find { |file| File.file?(file) }
  end
end
