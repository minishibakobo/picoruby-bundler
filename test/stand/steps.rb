require "fileutils"
require "net/http"
require "socket"

class Steps
  Step = Data.define(:name, :passed, :exit, :detail, :log)
  NAMES = %w[generate start test server new used].freeze
  LIMITS = { "generate" => 5400, "start" => 600, "test" => 1800, "server" => 600, "new" => 3600, "used" => 1800 }.freeze
  START = "puts RUBY_VERSION\nbegin\n  raise \"raised\"\nrescue => error\n  puts error.message, $stdout.class\nend\n"

  def initialize(app, made, output, place, sources)
    @app, @made, @output, @place = [app, made, output, place].map { |path| File.expand_path(path) }
    @sources = sources
  end

  def run
    FileUtils.rm_rf(@place)
    FileUtils.mkdir_p(File.join(@place, "home"))
    NAMES.each_with_object([]) do |name, done|
      done << send(name)
      return done unless done.last.passed
    end
  ensure
    FileUtils.rm_rf(spare)
  end

  def self.files(app)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: app).select { |path| File.file?(File.join(app, path)) }.sort
  end

  def self.filled(app)
    file = File.join(app, ".dockerignore")
    File.file?(file) ? File.readlines(file, chomp: true).filter_map { |line| line[%r{\A!/(.+/)\.keep\z}, 1] } : []
  end

  private

  def generate
    return Step.new(name: "generate", passed: true, exit: 0, detail: "made before", log: @output) unless @sources

    command = [RbConfig.ruby, File.expand_path("../../bin/generate", __dir__), *@sources, @output]
    FileUtils.rm_rf(@output)
    ended = finish("generate", Process.spawn(*command, in: File::NULL, out: log("generate"), err: [:child, :out], pgroup: true))
    step("generate", ended, ended == 0, ended == 0 ? "" : File.readlines(log("generate"), chomp: true).reject(&:empty?).grep_v(/\A\s+from /).last.to_s)
  end

  def start
    File.write(File.join(@place, "start.rb"), START)
    ended = finish("start", spawn("start", @place, "ruby", "start.rb"))
    wanted = "#{File.read(File.expand_path("../../cruby.pin", __dir__)).split.first}\nraised\nIO\n"
    passed = ended == 0 && File.read(log("start")) == wanted
    other = finish("start", spawn("dropped", @place, "ruby", "-e", "", more: { "ROOT_NOTES" => "1" }))
    dropped = File.readlines(log("dropped"), chomp: true).uniq
    step("start", ended, passed, "#{dropped.size} kinds of errors dropped, in dropped.log#{", which ended with #{other}" unless other == 0}")
  end

  def test
    FileUtils.cp_r(@app, place)
    FileUtils.rm_f(Dir.glob(File.join(place, "{log/*.log,tmp/pids/*}")))
    ended = finish("test", spawn("test", place, "ruby", "bin/rails", "test", "--seed", "1"))
    step("test", ended, ended == 0, File.read(log("test"))[/^\d+ runs,.*/].to_s)
  end

  def server
    code, ended = served("server", place)
    step("server", ended, code == "200" && ended == "SIGTERM", "GET /posts #{code || "has no answer"}")
  end

  def served(name, app, output = @output)
    port = TCPServer.open("127.0.0.1", 0) { |socket| socket.addr[1] }
    pid = spawn(name, app, "ruby", "bin/rails", "server", "-b", "127.0.0.1", "-p", port.to_s, output:)
    limit = now + LIMITS.fetch("server")
    code = nil
    until code || now > limit || (ended = Process.wait2(pid, Process::WNOHANG))
      sleep 0.5
      code = answer(port)
    end
    Process.kill("TERM", pid) unless ended
    [code, ended ? told(ended.last) : finish(name, pid)]
  end

  def new
    work = File.join(@place, "new")
    FileUtils.mkdir_p(work)
    system("cp", "-a", @output, spare, exception: true)
    ended = finish("new", spawn("new", work, "rails", "new", "judged", "--skip-git", output: spare))
    filled = Steps.filled(@made)
    wanted, got = [@made, File.join(work, "judged")].map { |app| Steps.files(app).reject { |path| !path.end_with?("/.keep") && path.start_with?(*filled) } }
    lacks, more = wanted - got, got - wanted
    detail = lacks.empty? && more.empty? ? "the files that CRuby makes" : "#{lacks.size} files of CRuby are not made, #{more.size} are more: #{(lacks + more).first(4).join(" ")}"
    step("new", ended, ended == 0 && lacks.empty? && more.empty?, detail)
  end

  def used
    app = File.join(@place, "new", "judged")
    { "generate" => %w[scaffold Post title body:text], "db:prepare" => [], "test" => %w[--seed 1] }.each do |command, more|
      ended = finish("used", spawn("used", app, "ruby", "bin/rails", command, *more, output: spare))
      return step("used", ended, false, command) unless ended == 0
    end
    runs = File.read(log("used"))[/^\d+ runs,.*/].to_s
    code, ended = served("used", app, spare)
    step("used", ended, code == "200" && ended == "SIGTERM", "#{runs}, GET /posts #{code || "has no answer"}")
  end

  def place = File.join(@place, "app")

  def spare = File.join(@place, "spare")

  def log(name) = File.join(@place, "#{name}.log")

  def step(name, ended, passed, detail = "") = Step.new(name:, passed:, exit: ended, detail:, log: log(name))

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def spawn(name, directory, *command, output: @output, more: {})
    environment = { "PATH" => "#{output}/bin:/usr/bin:/bin", "HOME" => File.join(@place, "home"), "LANG" => "C.UTF-8", **more }
    Process.spawn(environment, *command, unsetenv_others: true, chdir: directory, in: File::NULL, out: [log(name), "a"], err: [:child, :out], pgroup: true)
  end

  def finish(name, pid)
    limit = now + LIMITS.fetch(name)
    until (ended = Process.wait2(pid, Process::WNOHANG))
      next sleep(0.2) if now < limit

      Process.kill("KILL", -pid)
      Process.wait(pid)
      return "no end in #{LIMITS.fetch(name)} seconds"
    end
    told(ended.last)
  end

  def told(status) = status.exitstatus || "SIG#{Signal.signame(status.termsig)}"

  def answer(port)
    Net::HTTP.start("127.0.0.1", port, open_timeout: 5, read_timeout: 60) { |http| http.get("/posts").code }
  rescue SystemCallError, IOError, Timeout::Error
    nil
  end
end
