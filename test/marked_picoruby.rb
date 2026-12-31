require "fileutils"
require "securerandom"
require_relative "inputs"
require_relative "invented"
require_relative "sandbox"
require_relative "traces"

class MarkedPicoRuby
  BRANCH = /^(?!\s*[\/*#])(\s*(?i:case)\b\s*\(?\s*([A-Za-z]\w*)[^:;{}"'?]*(?::(?!:)|\{))/
  FAMILY = /\A[A-Za-z0-9]+_/
  LEAST = 48
  STEPS = 1_000_000
  TICK = 20_000
  QUIET = 1
  PATIENCE = 60
  BASIS, PRIME, MASK = 0xcbf29ce484222325, 0x100000001b3, 0xffffffffffffffff

  attr_reader :source, :traces, :box, :bin

  def initialize(work)
    @work = work
    @traces = File.join(Dir.tmpdir, SecureRandom.hex(16))
    @running = Traces.new(@traces)
    @mark = Invented.new.word
    @source = Inputs.picoruby_copy(File.join(work, "picoruby"))
    @changed = Dir.glob("**/*.c", base: @source).sort.select { |file| mark(File.join(@source, file)) }
    raise Inputs::Failure, "no place in PicoRuby to mark" if @changed.empty?
  end

  def to_s = "added the C function #{@mark} to #{@changed.size} files of a copy of PicoRuby"

  def on(output, *visible)
    @bin = File.join(output, "bin")
    @programs = File.join(@work, "programs")
    FileUtils.mkdir_p([@traces, @programs])
    Sandbox.open(File.join(@work, "root"), [output, @programs, @traces, *visible]) do |box|
      @box = box
      yield
    end
  ensure
    FileUtils.rm_rf(@traces)
  end

  def environment = @environment ||= { Invented.new.word => @traces, "PATH" => "#{@bin}:#{Inputs.without_ruby(ENV.fetch("PATH"))}" }

  def forget = FileUtils.rm_f(Dir.glob(File.join(@traces, "*")))

  def steps(pid) = @running.steps(pid)

  def start(name, text)
    path = File.join(@programs, "#{name}.rb")
    File.write(path, text)
    forget
    Open3.popen2(environment, *@box.command(name, @programs, File.join(@bin, "ruby"), path), pgroup: true) do |input, output, thread|
      input.close
      yield output, @box.pid(name), thread
    end
  end

  def run(program, turns)
    start("turns-#{SecureRandom.hex(4)}", "#{program}\nturns = 0\nwhile turns < #{turns}\n  turns += 1\nend\nputs turns\n") do |output, pid, thread|
      text = output.read
      raise Inputs::Failure, "the loop did not end\n#{text}" unless text.lines.last == "#{turns}\n" && thread.value.success?

      [text.lines[0...-1].join, steps(pid)]
    end
  end

  def prove(program = "")
    few = SecureRandom.random_number(1000..9999)
    many = few + STEPS + SecureRandom.random_number(1000..9999)
    (first, before), (second, after) = [few, many].map { |turns| run(program, turns) }
    unless after - before >= many - few
      raise Inputs::Failure, "the process that runs the program is not PicoRuby: #{many - few} more turns, #{after - before} more steps of PicoRuby in it"
    end
    raise Inputs::Failure, "two runs of one program differ\n#{first}\n#{second}" unless first == second

    stop(program, first)
    puts "the process that ran the program is PicoRuby: #{many - few} more turns, #{after - before} more steps"
    first
  end

  def stop(program, before)
    start("endless", "$stdout.sync = true\n#{program}\nturns = 0\nwhile true\n  turns += 1\n  puts turns if turns % #{TICK} == 0\nend\n") do |output, pid, thread|
      raise Inputs::Failure, "the endless program does not print its turns" unless spoken(output, "#{before}#{TICK}\n")

      @running.held(pid) do
        sleep(QUIET)
        nil while output.read_nonblock(1 << 20, exception: false).is_a?(String)
        raise Inputs::Failure, "the process that runs the program is not PicoRuby: it goes on while PicoRuby in it is stopped" if output.wait_readable(QUIET)
      end
      raise Inputs::Failure, "the program does not go on when PicoRuby does" unless output.wait_readable(PATIENCE) && !output.eof?
    ensure
      Process.kill("KILL", -thread.pid)
    end
  end

  def spoken(output, expected)
    text = +""
    while text.size < expected.bytesize
      return false unless output.wait_readable(PATIENCE)

      part = output.read_nonblock(expected.bytesize - text.size, exception: false)
      return false if part.nil?

      text << part if part.is_a?(String)
    end
    text.b == expected.b
  end

  def prove_all(processes)
    _, idle = run("", 1)
    counts = processes.map { |name, pid| [name, @kept.fetch(pid.to_s, 0)] }
    lacking = counts.select { |_, count| count < idle + STEPS }
    return puts("#{counts.size} processes are PicoRuby, #{counts.map(&:last).min} steps at least") if lacking.empty? && counts.any?

    raise Inputs::Failure, "not run by PicoRuby, #{idle} steps when idle\n#{lacking.map { |name, count| "#{name}: #{count} steps" }.join("\n")}"
  end

  def keep = @kept = Dir.children(@traces).to_h { |pid| [pid, steps(pid)] }

  private

  def mark(path)
    return false unless File.file?(path) && !File.symlink?(path)

    text = File.binread(path)
    return false unless text.scan(BRANCH).map(&:last).uniq.group_by { |label| label[FAMILY] }.any? { |family, labels| family && labels.size >= LEAST }

    text.gsub!(BRANCH) { "#{$1} #{@mark}();" }
    FileUtils.rm(path)
    File.binwrite(path, "void #{@mark}(void);\n#{text}\n#{definition}")
    true
  end

  def digest(text) = text.each_byte.reduce(BASIS) { |sum, byte| ((sum ^ byte) * PRIME) & MASK }

  def definition
    <<~TEXT
      #ifndef #{@mark}_defined
      #define #{@mark}_defined
      #include <fcntl.h>
      #include <pthread.h>
      #include <stdint.h>
      #include <stdio.h>
      #include <sys/mman.h>
      #include <unistd.h>

      extern char **environ;

      __attribute__((weak)) const char *
      #{@mark}_place(void)
      {
          char **entry;

          for (entry = environ; entry && *entry; entry++) {
              const char *start = *entry, *byte;
              uint64_t sum = #{BASIS}ULL;

              while (*start && *start++ != '=');
              for (byte = start; *byte; byte++) {
                  sum = (sum ^ (unsigned char)*byte) * #{PRIME}ULL;
              }
              if (sum == #{digest(@traces)}ULL) {
                  return start;
              }
          }
          return ".";
      }

      __attribute__((weak)) volatile uint64_t *#{@mark}_steps;

      __attribute__((weak)) void
      #{@mark}_forget(void)
      {
          #{@mark}_steps = 0;
      }

      __attribute__((weak)) void
      #{@mark}(void)
      {
          static uint64_t unseen[2];

          if (!#{@mark}_steps) {
              char path[4096];
              int file;
              void *place = MAP_FAILED;

              snprintf(path, sizeof(path), "%s/%ld", #{@mark}_place(), (long)getpid());
              file = *#{@mark}_place() == '/' ? open(path, O_RDWR | O_CREAT, 0600) : -1;
              if (file >= 0) {
                  if (ftruncate(file, sizeof(unseen)) == 0) {
                      place = mmap(0, sizeof(unseen), PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
                  }
                  close(file);
              }
              #{@mark}_steps = place == MAP_FAILED ? unseen : (volatile uint64_t *)place;
              pthread_atfork(0, 0, #{@mark}_forget);
          }
          ++#{@mark}_steps[0];
          while (#{@mark}_steps[1]) {
              usleep(1000);
          }
      }
      #endif
    TEXT
  end
end
