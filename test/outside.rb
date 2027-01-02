require "digest"
require "open3"
require "securerandom"
require "timeout"
require_relative "inputs"
require_relative "sandbox"

class Outside
  TURNS = 10_000
  QUIET = 1
  PATIENCE = 60
  SAMPLES = 3
  LOOKS = 5
  NOISE = 0.1
  PLAIN = ["set pagination off", "set confirm off", "handle all nostop noprint pass"].freeze
  LOOP = "turns = 0\nwhile %s\n  turns += 1\nend\n"

  attr_reader :box, :bin, :engine

  def self.untouched(directory)
    before = digest(directory)
    yield.tap { raise Inputs::Failure, "the source of PicoRuby is another one than before" unless digest(directory) == before }
  end

  def self.digest(directory)
    files = Dir.glob("**/*", File::FNM_DOTMATCH, base: directory).sort.reject { |file| file.split("/").first == ".git" }
    Digest::SHA256.hexdigest(files.map { |file| File.join(directory, file) }.map { |path| [path, File.lstat(path).mode, *(File.symlink?(path) ? File.readlink(path) : (Digest::SHA256.file(path) if File.file?(path)))].join(" ") }.join("\n"))
  end

  def self.asked(pid, *commands)
    text, = Open3.capture2e("timeout", "-k", "5", PATIENCE.to_s, "gdb", "-nx", "-batch", "-p", pid.to_s, *[*PLAIN, *commands].flat_map { |one| ["-ex", one] })
    text
  end

  def self.stack(pid) = asked(pid, "bt 400").scan(/^#\d+ +(0x\h+) in (\w+) \(\)$/)

  def self.inner(pid)
    stacks = Array.new(LOOKS) { sleep(0.05) && stack(pid) }
    names = stacks.map { |list| list.map(&:last) }.reduce(:&)
    name = names.first or return
    base = asked(pid, "printf \"BASE %#lx\\n\", (long)&#{name}")[/^BASE (0x\h+)/, 1] or return
    [name, stacks.last.find { |_, one| one == name }.first.hex - base.hex]
  end


  def self.running?(pid, inside) = stack(pid).any? { |_, name| name == inside }

  def self.same?(pid, engine) = File.identical?("/proc/#{pid}/exe", engine)

  def self.watch(name, pid, engine, inside, file)
    Thread.new do
      seen = looks = 0
      while seen < SAMPLES && File.exist?("/proc/#{pid}/exe")
        sleep(QUIET / 4.0)
        next unless same?(pid, engine)

        looks += 1
        seen += 1 if running?(pid, inside)
      end
      File.write(file, "#{name}\t#{seen}\t#{looks}\n", mode: "a")
    end
  end

  def self.held(pid, inside)
    IO.popen(["gdb", "-nx", "-q"], "r+", err: [:child, :out]) do |gdb|
      say = lambda do |*lines, told|
        gdb.puts(*lines, "echo #{told}\\n")
        heard = +""
        heard << gdb.gets.to_s until heard.include?("#{told}\n") || gdb.eof?
        heard
      end
      say.(*PLAIN, "set non-stop on", "attach #{pid}", "break #{inside}", "continue -a &", "SET")
      yield
    ensure
      say.("delete", "continue -a &", "detach", "FREE")
      gdb.puts("quit")
    end
  end

  def initialize(work, source) = (@work, @source = work, source)

  def to_s = "PicoRuby as it is, looked at from outside with gdb"

  def on(output, *visible)
    @engine = File.join(output, "engine", "picoruby")
    @bin = File.join(output, "bin")
    @programs = File.join(@work, "programs")
    FileUtils.mkdir_p(@programs)
    Sandbox.open(File.join(@work, "root"), [output, @programs, *visible]) do |box|
      @box = box
      yield
    end
  end

  def inside = @inside ||= found

  def prove(program = "")
    place = inside.last
    few = SecureRandom.random_number(1000..9999)
    many = few + TURNS + SecureRandom.random_number(1000..9999)
    (first, before), (second, after) = [few, many].map { |turns| run(program, turns, place) }
    share = (after - before).fdiv(many - few)
    unless share > 1 - NOISE && (share - share.round).abs < NOISE
      raise Inputs::Failure, "the process that runs the program is not PicoRuby: #{many - few} more turns, its VM passes one place #{after - before} times more"
    end
    raise Inputs::Failure, "two runs of one program differ\n#{first}\n#{second}" unless first == second

    puts "the process that ran the program is PicoRuby: #{many - few} more turns, its VM passes one place #{after - before} times more"
    first
  end

  def prove_all(file)
    told = File.readlines(file, chomp: true).map { |line| line.split("\t") }
    lacking = told.select { |_, seen, _| seen.to_i.zero? }
    return puts("#{told.size} processes are PicoRuby, its VM is running in each of them") if lacking.empty? && told.any?

    raise Inputs::Failure, "not run by PicoRuby, of #{told.size} processes\n#{lacking.map { |name, _, looks| "#{name}: looked at #{looks} times" }.join("\n")}"
  end

  private

  def written?(name) = Dir.glob(File.join(@source, "**", "*.c")).any? { |file| File.binread(file).match?(/^(?:[\w* \t]+[ *])?#{name}\s*\([^;{}]*\)\s*\{/) }

  def start(text)
    gate = SecureRandom.hex(16)
    name = "program-#{SecureRandom.hex(4)}"
    File.write(path = File.join(@programs, "#{name}.rb"), text.sub("GATE", "puts #{gate.dump}\n$stdout.flush\n$stdin.gets"))
    environment = { "PATH" => "#{@bin}:#{Inputs.without_ruby(ENV.fetch("PATH"))}" }
    Open3.popen2(environment, *@box.command(name, @programs, File.join(@bin, "ruby"), path), pgroup: true) do |input, output, thread|
      pid = @box.outer(@box.pid(name))
      before = +""
      before << output.gets.to_s until before.end_with?("#{gate}\n") || output.eof?
      raise Inputs::Failure, "the program does not come to its line\n#{before}" unless before.end_with?("#{gate}\n")
      raise Inputs::Failure, "the process that runs the program is not PicoRuby, it is another file than that of the output" unless Outside.same?(pid, @engine)

      Timeout.timeout(PATIENCE * 2, Inputs::Failure, "the program does not end") { yield input, output, pid, thread, before.delete_suffix("#{gate}\n") }
    ensure
      Process.kill("KILL", -thread.pid) rescue Errno::ESRCH
    end
  end

  def found
    start("GATE\n#{format(LOOP, "true")}") do |input, _, pid|
      input.puts
      found = Outside.inner(pid)
      raise Inputs::Failure, "the process that runs the program is not PicoRuby: #{found&.first || "nothing"} is where the program is" unless found && written?(found.first)

      found
    end
  end

  def run(program, turns, place)
    start("#{program}\nGATE\n#{format(LOOP, "turns < #{turns}")}puts turns\n") do |input, output, pid, thread, before|
      commands = [*PLAIN, "break *((char *)&#{inside.first} + #{place})", "ignore 1 1000000000", "echo READY\\n", "continue", "info breakpoints"]
      IO.popen(["gdb", "-nx", "-batch", "-p", pid.to_s, *commands.flat_map { |one| ["-ex", one] }], err: [:child, :out]) do |gdb|
        heard = +""
        heard << gdb.gets.to_s until heard.end_with?("READY\n") || gdb.eof?
        input.puts
        text = output.read
        heard << gdb.read
        raise Inputs::Failure, "the loop did not end\n#{text}\n#{heard}" unless text == "#{turns}\n" && thread.value.success?

        [before, heard[/already hit (\d+) times?/, 1].to_i]
      end
    end
  end
end
