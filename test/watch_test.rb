require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "../lib/generator/made"

class Place
  PLAIN = { "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1" }.freeze

  GENERATE = <<~'RUBY'
    require_relative "../lib/generator/made"
    *, picoruby, revision, output = ARGV
    told = [*File.read(File.join(Made::ROOT, "fixed", "told")).split, File.read(File.join(picoruby, "maker"))]
    note = ->(word) { File.write(File.join(picoruby, "runs"), "#{word} #{told.first}\n", mode: "a") }
    note.call("begin")
    sleep(told[1].to_f)
    (require "socket") && (TCPSocket.new(ENV["https_proxy"] ? "127.0.0.1" : "192.0.2.1", 80) rescue nil) if told.first.start_with?("asks")
    abort("a part of the work failed") if told.first.start_with?("generate")
    require "fileutils"
    parts = %w[bin engine].map { |name| File.join(output, name) }
    parts.each { |part| FileUtils.mkdir_p(part) }
    ["ruby", told.last].each do |name|
      file = File.join(output, "bin", name)
      File.write(file, "#!#{RbConfig.ruby} --disable-gems\nTOLD = #{told.first.dump}\n#{File.read(File.join(picoruby, "engine.rb"))}")
      File.chmod(0o755, file)
    end
    Made.write(output, revision)
    note.call("end")
  RUBY
  ENGINE = <<~'RUBY'
    require "fileutils"
    require "socket"
    case File.basename($0) == "ruby" ? ARGV[1] || "start" : "new"
    when "start" then puts "#{File.read(File.join(__dir__, "..", "version"))}\nraised\nIO"
    when "test"
      puts "#{Dir.glob("test/**/*_test.rb").sum { |file| File.foreach(file).count }} runs, 0 assertions, #{TOLD.start_with?("failing") ? 1 : 0} failures, 0 errors" unless TOLD.start_with?("testless")
      failed = TOLD.start_with?("test")
      abort if failed
    when "server"
      server = TCPServer.new("127.0.0.1", Integer(ARGV.last))
      while (socket = server.accept)
        nil until socket.gets.strip.empty?
        body = TOLD.start_with?("pageless") ? "" : File.read("app/views/posts/index.html.erb")
        socket.write("HTTP/1.1 200 OK\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        socket.close
      end
    when "generate"
      { "app/views/posts/index.html.erb" => "<h1>here</h1>\n", "test/one_test.rb" => "test \"one\"\n" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, text) unless TOLD.start_with?("fileless") && path.start_with?("test")
      end
    when "db:prepare" then abort if TOLD.start_with?("used")
    when "new"
      FileUtils.mkdir_p("judged")
      File.write("judged/one", "")
      File.write(File.join(File.dirname(File.realpath($0)), "added"), "")
    end
  RUBY
  MAKER = Dir.glob("*/Gemfile", base: File.join(Made::ROOT, "test", "apps")).map { |file| File.dirname(file) }.first
  CHECK = "found = File.read(File.join(__dir__, \"..\", \"..\", \"fixed\", \"told\")).include?(\"named\")\nputs \"check A: \#{found ? \"FAILED\" : \"passed\"}\"\nabort if found\n"

  RULES = <<~'RUBY'
    TOLD = File.read(File.join(__dir__, "..", "..", "fixed", "told"))
    module Case
      def self.say(title, holds) = puts("#{holds ? "ok  " : "FAIL"} #{title}")
    end
    Case.say("a rule that holds", !TOLD.include?("worse"))
    Case.say("a rule that never held", false)
    abort if TOLD.include?("early")
    puts "ended"
  RUBY

  attr_reader :root, :work

  def initialize(work)
    @work = work
    @root = File.join(work, "repository")
    %w[bin fixed lib/generator test/names test/apps test/rules test/stand].each { |name| FileUtils.mkdir_p(File.join(@root, name)) }
    %w[lib/generator/made.rb lib/generator/pin.rb cruby.pin picoruby.pin test/stand.rb test/stand/steps.rb test/watch.rb test/cut.rb test/index.rb].each { |file| FileUtils.cp(File.join(Made::ROOT, file), File.join(@root, file)) if File.file?(File.join(Made::ROOT, file)) }
    put("bin/generate", GENERATE)
    put("test/names/check.rb", CHECK)
    put("test/rules/one.rb", RULES)
    { "apps/run" => 1, "unknown" => 0, "repeat" => 0, "entry" => 0 }.each { |name, code| put("test/#{name}.rb", "puts \"the log of #{name}\", ENV.fetch(\"CRUBY_SOURCE\")\nsystem(\"git\", \"-C\", File.expand_path(\"..\", File.dirname(__FILE__)), \"ls-files\", exception: true)\nexit(#{code})\n") }
    put("fixed/told", "first")
    %w[app made rubygems cruby picoruby].each { |name| FileUtils.mkdir_p(File.join(work, name)) }
    File.write(File.join(work, "made", "one"), "")
    { "one" => "", "app/views/posts/index.html.erb" => "<h1>here</h1>\n", "test/one_test.rb" => "test \"one\"\n" }.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(work, "app", path)))
      File.write(File.join(work, "app", path), text)
    end
    version = File.read(File.join(@root, "cruby.pin")).split.first
    File.write(File.join(work, "picoruby", "maker"), MAKER)
    File.write(File.join(work, "picoruby", "engine.rb"), ENGINE.sub('#{File.read(File.join(__dir__, "..", "version"))}', version))
    git("init", "-q")
    git("add", "-A")
    git("-c", "user.name=a", "-c", "user.email=a@example.invalid", "commit", "-q", "-m", "first")
    inputs({})
  end

  def inputs(more)
    FileUtils.mkdir_p(File.join(@root, ".git", "stand"))
    places = %w[app made rubygems cruby picoruby].to_h { |name| [name, File.join(@work, name)] }
    File.write(File.join(@root, ".git", "stand", "inputs"), JSON.generate({ "ruby" => RbConfig.ruby, "revision" => "0" * 40, "cache" => @work, "outputs" => [] }.merge(places, more)))
  end

  def put(file, text) = File.write(File.join(@root, file), text)

  def git(*arguments) = system(PLAIN, "git", "-C", @root, *arguments, exception: true)

  def shell(line) = system(PLAIN, "sh", "-c", line, chdir: @root, exception: true)

  def hook(told = {}, environment = {})
    _, error, status = Open3.capture3(environment, RbConfig.ruby, File.join(@root, "test", "watch.rb"), stdin_data: JSON.generate({ "hook_event_name" => "PostToolUse" }.merge(told)))
    [status.exitstatus, error]
  end

  def runs = File.file?(file = File.join(@work, "picoruby", "runs")) ? File.readlines(file, chomp: true) : []
end

TESTS = {}

def try(name, &body) = TESTS[name] = body

def expect(told, value) = value || raise("not so: #{told}")

try("a change made by the shell alone starts a run, and its result comes back with exit 2") do |place|
  place.hook
  place.shell("echo test-shell > fixed/told")
  code, told = place.hook
  expect("exit 2, got #{code}: #{told}", code == 2)
  expect("where it stopped: #{told}", told.include?("stopped: test, exit 1") && told.include?("reached: start"))
  expect("the changed version ran: #{place.runs}", place.runs.last == "end test-shell")
end

try("the language of the caller changes neither what is read nor what runs") do |place|
  place.put("test/names/check.rb", "puts \"check A: \#{Encoding.default_external == Encoding::UTF_8 ? \"passed\" : \"FAILED\"}\"\n")
  code, told = place.hook({ "tool_input" => "\u3042" }, { "LANG" => nil, "LC_ALL" => "C", "LC_CTYPE" => nil })
  expect("the word is read, got #{code}: #{told}", code == 2 && told.include?("reached: used"))
  expect("what runs has one language: #{told}", told.include?("check-A: passed"))
end

try("a run reaches nothing outside, and one that tries to does not pass") do |place|
  _, told = place.hook
  expect("none tried: #{told}", told.match?(/^outside: nothing was asked$/) && told.start_with?("stand: passed"))
  place.put("fixed/told", "asks")
  ENV["https_proxy"] = "http://127.0.0.1:80"
  _, told = place.hook
  ENV.delete("https_proxy")
  expect("one tried: #{told}", told.match?(/^outside: asked 1 times$/) && told.start_with?("stand: FAILED") && told.include?("reached: used"))
end

try("nothing changed: nothing runs and nothing is told again") do |place|
  place.hook
  before = place.runs
  code, told = place.hook
  expect("exit 0 and no word, got #{code}: #{told}", code == 0 && told.empty?)
  expect("no run: #{place.runs}", place.runs == before)
end

try("of the changes made during a run, only the newest runs, and never two at once") do |place|
  place.put("fixed/told", "start-one 2")
  first = Thread.new { place.hook }
  sleep(0.05) until place.runs.any?
  place.put("fixed/told", "start-two 0")
  second = place.hook
  place.put("fixed/told", "start-three 0")
  third = place.hook
  expect("those during the run end at once without a word: #{[second, third]}", [second, third].all? { |code, told| code == 0 && told.empty? })
  expect("the first tells its own version", first.value.first == 2)
  expect("the next hook runs the newest", place.hook.first == 2)
  expect("one after another, the one between left out: #{place.runs}", place.runs == ["begin start-one", "end start-one", "begin start-three", "end start-three"])
end

try("a run started by hand keeps the others out as well") do |place|
  place.put("fixed/told", "start 1")
  paths = %w[app made rubygems cruby picoruby].map { |name| File.join(place.work, name) }
  hand = Process.spawn(RbConfig.ruby, File.join(place.root, "test", "stand.rb"), *paths, "0" * 40, out: File::NULL, err: File::NULL)
  sleep(0.05) until place.runs.any?
  code, told = place.hook
  Process.wait(hand)
  expect("the hook waits for it and tells its result: #{code} #{told}", code == 2 && told.include?("reached: used"))
  expect("one run, and none beside it: #{place.runs}", place.runs == ["begin start", "end start"])
end

try("when the hook is killed, what it started still keeps the others out") do |place|
  place.put("fixed/told", "start 1.5")
  killed = Process.spawn(RbConfig.ruby, File.join(place.root, "test", "watch.rb"), in: File::NULL, out: File::NULL, err: File::NULL)
  sleep(0.05) until place.runs.any?
  Process.kill("KILL", killed)
  Process.wait(killed)
  code, = place.hook
  expect("no second run beside the first: #{code} #{place.runs}", code == 2 && place.runs == ["begin start", "end start"])
end

try("check A fails: it runs all the same, and the failure stands in what is told") do |place|
  place.put("fixed/told", "named")
  code, told = place.hook
  expect("it ran: #{place.runs}", place.runs == ["begin named", "end named"])
  expect("told beside how far it goes: #{told}", code == 2 && told.include?("check-A: FAILED") && told.include?("reached: used"))
end

try("what passes is told with exit 2 as well") do |place|
  code, told = place.hook
  expect("#{code}: #{told}", code == 2 && told.include?("stopped: no"))
end

try("it says whether this version goes farther or less far than the one before, and which files differ") do |place|
  place.put("fixed/told", "test")
  place.hook
  place.put("fixed/told", "farther")
  _, farther = place.hook
  place.put("fixed/told", "generate")
  place.put("lib/generator/more.rb", "")
  place.put("test/names/check.rb", "exit(true)\n")
  _, back = place.hook
  expect("farther: #{farther}", farther.include?("than before: FARTHER, start -> used"))
  expect("back: #{back}", back.include?("than before: BACK, used -> nothing"))
  expect("files: #{back}", back.include?("files changed since: fixed/told lib/generator/more.rb test/names/check.rb"))
end

try("an output that another way made starts a run on that output") do |place|
  place.hook
  output = File.join(place.work, "elsewhere", "output")
  place.inputs("outputs" => [File.dirname(output)])
  place.put("fixed/told", "test")
  place.shell("ruby bin/generate #{%w[rubygems cruby picoruby].map { |name| File.join(place.work, name) }.join(" ")} #{"0" * 40} #{output}")
  place.put("fixed/told", "first")
  before = place.runs
  code, told = place.hook
  expect("#{code}: #{told}", code == 2 && told.include?("output: made before") && told.include?("stopped: test"))
  expect("it is not made again: #{place.runs}", place.runs == before)
  expect("and told once", place.hook.first == 0)
end

try("when Rails cannot be run at all, that is told and not kept silent") do |place|
  FileUtils.rm(File.join(place.root, ".git", "stand", "inputs"))
  code, told = place.hook
  expect("no inputs: #{code} #{told}", code == 2 && told.include?("inputs"))
  expect("once", place.hook.first == 0)
  place.inputs({})
  place.put("test/stand/steps.rb", "raise \"broken steps\"\n")
  code, told = place.hook
  expect("a broken stand: #{code} #{told}", code == 2 && told.include?("broken steps"))
end

try("a stand that ends without a result is told with its log, and is not tried for ever") do |place|
  place.put("bin/generate", "Process.kill(\"KILL\", Process.ppid)\n")
  code, told = place.hook
  expect("#{code}: #{told}", code == 2 && told.include?("stand: FAILED") && told.include?("SIGKILL") && told.include?("log"))
  expect("once", place.hook.first == 0)
end

try("a hook inside a subagent leaves the run and the result to the main session") do |place|
  code, told = place.hook("agent_id" => "one")
  expect("#{code}: #{told} #{place.runs}", code == 0 && told.empty? && place.runs.empty?)
  expect("the main session gets it", place.hook.first == 2)
end

try("a version that goes as far as the standing one is written down in the repository") do |place|
  place.hook
  expect("the file", File.read(File.join(place.root, "test", "stand", "standing")).include?("reached: used"))
end

try("a rule that the standing version kept and that fails now stops a version, also when Rails goes as far") do |place|
  _, first = place.hook
  standing = File.read(File.join(place.root, "test", "stand", "standing"))
  expect("what never held does not stop it: #{first}", first.include?("stand: passed") && first.include?("rules: FAILED, 1 cases pass, 1 fail: a rule that never held") && standing.include?("kept: a rule that holds\n"))
  place.put("fixed/told", "worse")
  _, told = place.hook
  expect("what held does: #{told}", told.include?("stand: FAILED") && told.include?("reached: used") && told.include?("a rule that holds (LOST)"))
  expect("and the standing version stays", File.read(File.join(place.root, "test", "stand", "standing")) == standing)
end

try("a file of rules that breaks off stops a version, also when a rule before that never held") do |place|
  place.hook
  place.put("fixed/told", "early")
  _, told = place.hook
  expect(told, told.include?("stand: FAILED") && told.include?("one ended early (LOST)"))
end

try("a check that is put right asks the same generator again, and what was told of the other check does not stand for it") do |place|
  rules = File.join(place.root, "test", "rules", "one.rb")
  whole = File.read(rules)
  place.put("test/rules/one.rb", whole.sub("puts \"ended\"", "abort"))
  _, told = place.hook
  expect("the check is broken: #{told}", told.include?("stand: FAILED") && told.include?("one ended early (LOST)"))
  place.put("test/rules/one.rb", whole)
  code, told = place.hook
  expect("the same generator again, got #{code}: #{told}", code == 2 && told.start_with?("stand: passed"))
  expect("twice: #{place.runs}", place.runs.size == 4)
  place.put("test/watch_test.rb", "")
  expect("what a run does not use starts none", place.hook.first == 0)
end

try("a topic branch and a mark to go back to are pushed without a result and say so, and nothing else is") do |place|
  FileUtils.mkdir_p(File.join(place.root, "hooks"))
  FileUtils.cp(File.join(Made::ROOT, "hooks", "pre-push"), File.join(place.root, "hooks"))
  commit = Open3.capture2("git", "-C", place.root, "rev-parse", "HEAD").first.strip
  pushed = ->(ref) { Open3.capture2e(RbConfig.ruby, File.join(place.root, "hooks", "pre-push"), stdin_data: "#{ref} #{commit} #{ref} #{"0" * 40}\n").then { |told, status| [status.success?, told.include?("not run")] } }
  free = %w[refs/heads/claude/one refs/tags/back/one].map(&pushed)
  held = %w[refs/heads/main refs/heads/one refs/tags/v0.2.0 refs/tags/claude/one refs/heads/one/claude/two].map { |ref| pushed.call(ref).first }
  expect("free ones pass and say that nothing ran: #{free}", free == [[true, true]] * 2)
  expect("the others are held: #{held}", held.none?)
end

try("the run sees the files as they were when it began") do |place|
  place.put("fixed/told", "test 1.5")
  first = Thread.new { place.hook }
  sleep(0.05) until place.runs.any?
  place.put("test/names/check.rb", "abort")
  _, told = first.value
  expect(told, told.include?("stopped: test, exit 1") && told.include?("check-A: passed"))
end

try("where no hook fires, a wait ends by itself with the result of the next change") do |place|
  place.hook
  waiting = IO.popen([RbConfig.ruby, File.join(place.root, "test", "watch.rb"), "wait", "20"], err: [:child, :out])
  sleep(0.5)
  expect("nothing changed, so it waits", Process.wait(waiting.pid, Process::WNOHANG).nil?)
  place.shell("echo test-wait > fixed/told")
  told = waiting.read
  waiting.close
  expect("#{$?}: #{told}", $?.exitstatus == 2 && told.include?("stopped: test"))
end

try("an app that rails new makes and that does not run is no end, and the standing version says where it stops") do |place|
  place.put("fixed/told", "used")
  _, told = place.hook
  expect("it stops at the app: #{told}", told.include?("reached: new") && told.include?("stopped: used, exit 1, db:prepare"))
  { "testless" => "stopped: test", "failing" => "stopped: test", "pageless" => "stopped: server", "fileless" => "stopped: used" }.each do |word, where|
    place.put("fixed/told", word)
    _, other = place.hook
    expect("#{word}: #{other}", other.include?(where))
  end
  standing = File.read(File.join(place.root, "test", "stand", "standing"))
  expect("so does the standing version: #{standing}", standing.include?("reached: new") && standing.include?("stopped: used"))
end

try("what rails new installs does not stay in the output") do |place|
  _, told = place.hook
  expect("rails new ran: #{told}", told.include?("reached: used"))
  added = Dir.glob(File.join(place.root, ".git", "stand", "**", "added"))
  expect("the output is as it was made: #{added}", added.empty?)
end

try("a wait in which nothing changes ends, and says so") do |place|
  place.hook
  told = IO.popen([RbConfig.ruby, File.join(place.root, "test", "watch.rb"), "wait", "1"], err: [:child, :out], &:read)
  expect("#{$?}: #{told}", $?.exitstatus == 0 && told.include?("nothing changed"))
end

try("a file of rules says that it ended only when it did, also after a case that fails") do |_|
  file = File.join(Made::ROOT, "test", "rules", "case.rb")
  told = ->(more) { Open3.capture3(RbConfig.ruby, "-r", file, "-e", "Case.plain(\"one\") { false }\n#{more}").then { |text, _, status| [text.include?("\nended\n"), status.exitstatus] } }
  found = ["", "raise \"one\"", "abort(\"one\")", "exit(0)"].map(&told)
  expect("ended only once: #{found}", found == [[true, 1], [false, 1], [false, 1], [false, 1]])
  expect("and without a failure", Open3.capture2(RbConfig.ruby, "-r", file, "-e", "Case.plain(\"one\") { true }").then { |text, status| text.end_with?("ended\n") && status.success? })
end

try("three results that no session has heard come one by one, the oldest first") do |place|
  place.hook
  %w[1 2 3].each do |name|
    FileUtils.mkdir_p(File.join(place.root, ".git", "stand", name * 64))
    File.write(file = File.join(place.root, ".git", "stand", name * 64, "result"), "stand: FAILED\nreached: start\ngenerator: #{name * 64}\n")
    File.utime(Time.at(name.to_i), Time.at(name.to_i), file)
  end
  told = Array.new(4) { place.hook }
  expect("each once: #{told}", told.map(&:first) == [2, 2, 2, 0] && told.first(3).each_with_index.all? { |(_, text), index| text.include?("generator: #{(index + 1).to_s * 64}") })
end

try("a result that could not be told is told later") do |place|
  place.hook
  place.put("fixed/told", "test-lost")
  File.write(last = File.join(place.root, ".git", "stand", "last"), "{")
  first = place.hook.last
  File.delete(last)
  expect("it comes: #{first}", !first.include?("reached:") && place.hook.last.include?("stopped: test"))
end

try("a wait ends at its time, also while nothing comes") do |place|
  place.hook
  kept(place) do
    place.put("fixed/told", "start-long 6")
    soon { place.runs.last == "begin start-long" }
    began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    system(RbConfig.ruby, File.join(place.root, "test", "watch.rb"), "wait", "1", out: File::NULL, err: File::NULL)
    took = Process.clock_gettime(Process::CLOCK_MONOTONIC) - began
    expect("it took #{took}", took < 4.5)
  end
end

def kept(place, program = File.join(place.root, "test", "watch.rb"))
  keeper = Process.spawn({ "GIT_INDEX_FILE" => ".git/index", "GIT_DIR" => ".git", "GIT_PREFIX" => "" }, RbConfig.ruby, program, "keep", chdir: place.root, in: File::NULL, out: File::NULL, err: File::NULL)
  yield keeper
ensure
  Process.kill("KILL", keeper) && Process.wait(keeper) rescue nil
end

try("a session at rest gets what the keeper runs, and a keeper that cannot be read does not end") do |place|
  place.hook
  kept(place) do |keeper|
    place.put("fixed/told", "start-rest 2")
    sleep(3)
    code, told = place.hook
    expect("the hook stays until the run ends: #{code} #{told}", code == 2 && told.include?("reached: used") && place.runs.last == "end start-rest")
    good = File.read(File.join(place.root, "test", "watch.rb"))
    ["class Watch\n", "", "raise\n"].each do |bad|
      place.put("test/watch.rb", bad)
      sleep(3)
    end
    place.put("test/watch.rb", "#{good}\n")
    place.put("fixed/told", "test-after")
    expect("it goes on: #{place.runs}", soon { place.runs.include?("end test-after") })
    expect("it is the same process", Process.wait(keeper, Process::WNOHANG).nil?)
  end
end

def soon(seconds = 30)
  ends = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
  sleep(0.1) until (told = yield) || Process.clock_gettime(Process::CLOCK_MONOTONIC) > ends
  told
end

try("the keeper runs Rails and then the other checks by itself, and the exit status decides") do |place|
  kept(place) do
    checks = soon { Dir.glob(File.join(place.root, ".git", "stand", "*", "checks", "*", "{apps-run,unknown,repeat,entry}")).then { |list| list if list.size == 4 } }
    expect("the checks ended: #{place.runs}", checks)
    told = checks.to_h { |file| [File.basename(file), File.read(file)] }
    expect(told, told["apps-run"].start_with?("apps/run: FAILED, exit 1,") && told["unknown"].start_with?("unknown: passed, exit 0,"))
    expect("the log", File.read("#{checks.first}.log").include?(File.join(place.work, "cruby")))
    first, second = place.hook, place.hook
    others = Array.new(3) { place.hook }
    expect("each result comes to a session: #{first} #{second} #{others}", first.last.include?("stand: passed") && [second, *others].all? { |code, _| code == 2 } && %w[apps/run:\ FAILED unknown:\ passed repeat:\ passed entry:\ passed].all? { |word| [second, *others].one? { |_, text| text.include?(word) } })
    expect("and no more", place.hook == [0, ""])
  end
end

try("a check that tries to reach something outside fails, whatever it says itself") do |place|
  place.put("test/unknown.rb", "require \"socket\"\nTCPSocket.new(\"192.0.2.1\", 80) rescue nil\nputs \"fine\"\n")
  kept(place) do
    file = soon { Dir.glob(File.join(place.root, ".git", "stand", "*", "checks", "*", "unknown")).first }
    expect("it is told: #{file && File.read(file)}", file && File.read(file).start_with?("unknown: FAILED") && File.read("#{file}.log").include?("outside: asked 1 times"))
  end
end

try("a change comes before the checks, one keeper is enough, and a version that fails is not checked") do |place|
  kept(place) do
    expect("the first ran", soon { place.runs.include?("end first") })
    place.put("fixed/told", "test-kept")
    expect("the change ran: #{place.runs}", soon { place.runs.include?("end test-kept") })
    other = Process.spawn(RbConfig.ruby, File.join(place.root, "test", "watch.rb"), "keep")
    expect("the second one ends", soon(5) { Process.wait2(other, Process::WNOHANG) }&.last&.success?)
    digest = soon { Dir.glob(File.join(place.root, ".git", "stand", "*", "result")).find { |file| File.read(file).include?("stopped: test") } }
    sleep(3)
    expect("no check of it", Dir.glob(File.join(File.dirname(digest), "checks", "**", "*")).empty?)
  end
end

try("a keeper that was started by a relative path takes the new scripts as well") do |place|
  place.hook
  kept(place, File.join("test", "watch.rb")) do
    expect("it began", soon { place.hook.first == 2 })
    place.shell("sed -i 's/repeat\\]\\.freeze/repeat later].freeze/; s/repeat entry\\]\\.freeze/repeat entry later].freeze/' test/watch.rb")
    place.put("test/later.rb", "exit(0)\n")
    expect("the check that came later ran", soon { Dir.glob(File.join(place.root, ".git", "stand", "*", "checks", "*", "later")).any? })
  end
end

try("the checks wait for the commits that are still to come, and this is told") do |place|
  commit = ->(text) { place.put("fixed/told", text) && place.git("-c", "user.name=a", "-c", "user.email=a@example.invalid", "commit", "-q", "-a", "-m", text) }
  place.shell("git checkout -q -b later")
  %w[second third].each(&commit)
  place.shell("git update-ref refs/stand/next later && git checkout -q -")
  ended = -> { Dir.glob(File.join(place.root, ".git", "stand", "*", "checks", "*", "{apps-run,unknown,repeat,entry}")).map { |file| File.read(file)[/^generator: (.*)/, 1] } }
  kept(place) do
    _, told = place.hook
    expect("what was not run is told: #{told}", told.match?(/^not run: apps\/run unknown repeat entry, 2 commits/))
    sleep(3)
    expect("none began: #{ended.call}", ended.call.empty?)
    place.shell("git -c user.name=a -c user.email=a@example.invalid cherry-pick later~1 later >/dev/null 2>&1")
    expect("all ran on the last version: #{ended.call}", soon { ended.call.size == 4 } && ended.call.uniq.size == 1 && place.runs.last == "end third")
  end
end

try("of two hooks at once one tells a result, and with the comparison that holds") do |place|
  place.hook
  place.put("fixed/told", "test")
  place.hook
  wrong = Array.new(8) do |round|
    FileUtils.rm_rf(File.join(place.root, ".git", "stand", "told"))
    told = Array.new(3) { Thread.new { place.hook } }.map(&:value).map(&:last).reject(&:empty?)
    told if told.size != 2 || !told.all? { |text| text.include?("fixed/told") }
  end.compact
  expect(wrong, wrong.empty?)
end

chosen = TESTS.select { |name, _| ARGV.empty? || name.include?(ARGV.first) }
failed = chosen.reject do |name, body|
  Dir.mktmpdir { |work| body.call(Place.new(File.realpath(work))) }
  puts "passed: #{name}"
  true
rescue StandardError => error
  puts "FAILED: #{name}", "  #{error.message.lines.first(12).join("  ")}"
end
puts "#{chosen.size} tests, #{failed.size} failed"
exit(failed.empty?)
