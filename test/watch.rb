require "digest"
require "fileutils"
require "json"
require "open3"

class Watch
  TELL = 2
  PAUSE = 2
  ROOT = File.expand_path("..", __dir__)
  PROGRAM = File.expand_path(__FILE__)
  LACKS = "Rails was not run: "
  CHECKS = %w[apps/run unknown repeat entry].freeze
  NEXT = "refs/stand/next"

  def self.wait(seconds)
    ends = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    until (code = new({}, ends).run) == TELL
      return puts("nothing changed in #{seconds} seconds, start the wait again") || 0 if Process.clock_gettime(Process::CLOCK_MONOTONIC) > ends

      sleep(PAUSE)
    end
    code
  end

  def self.keep
    first = new({})
    began = first.state
    FileUtils.mkdir_p(first.held)
    File.open(File.join(first.held, "keeper"), File::RDWR | File::CREAT) do |lock|
      return 0 unless 3.times.any? { |time| lock.flock(File::LOCK_EX | File::LOCK_NB) || (sleep(0.2 * time) && false) }

      while File.directory?(ROOT)
        new({}).work { |state| exec(RbConfig.ruby, PROGRAM, "keep") if state != began && readable? }
        sleep(PAUSE)
      end
    end
    0
  end

  def self.readable? = system(RbConfig.ruby, "-r", PROGRAM, "-r", File.join(ROOT, "test", "stand.rb"), "-e", "exit(Watch.respond_to?(:keep) && Stand.respond_to?(:alone))", out: File::NULL, err: File::NULL)

  def initialize(asked, ends = nil)
    @asked, @ends = asked, ends
  end

  def run
    return 0 if @asked["agent_id"]

    require_relative "stand"
    alone = nil
    until (told = news)
      return 0 unless (alone ||= waiter) && pending? && !(@ends && Process.clock_gettime(Process::CLOCK_MONOTONIC) > @ends)

      Stand.alone(false) { go(*due.first) if due.first } || sleep(PAUSE)
      @state = @inputs = nil
    end
    told
  rescue StandardError, ScriptError => error
    tell("#{LACKS}#{error.full_message(highlight: false)}\n", state)
  end

  def news
    File.open(File.join(held, "telling"), File::RDWR | File::CREAT) do |lock|
      lock.flock(File::LOCK_EX)
      ready = Dir.glob(File.join(held, "*", "result")).sort_by { |file| File.mtime(file) }.find { |file| !told?(File.read(file)) }
      next tell(File.read(ready)) { compared(File.basename(File.dirname(ready))) } if ready

      checked = Dir.glob(File.join(held, "*", "checks", "*", "*")).grep_v(/\.log(?:\.new)?\z/).sort.find { |file| !told?(File.read(file)) }
      tell(File.read(checked)) if checked
    end
  end

  def waiter
    file = File.open(File.join(held, "waiter"), File::RDWR | File::CREAT)
    file if file.flock(File::LOCK_EX | File::LOCK_NB)
  end

  def pending? = due.any? || (kept? && unchecked)

  def kept? = File.open(File.join(held, "keeper"), File::RDWR | File::CREAT) { |file| !file.flock(File::LOCK_EX | File::LOCK_NB) }

  def unchecked = coming.zero? && text(Stand.result(digest = Made.here)).start_with?("stand: passed\n") && CHECKS.find { |one| !File.file?(ended_at(digest, one)) }

  def coming = Open3.capture3("git", "-C", ROOT, "cherry", "HEAD", NEXT).first.lines.grep(/\A\+/).size

  def work
    yield state
    require_relative "stand"
    Stand.alone(false) { due.first ? go(*due.first) : check }
  rescue StandardError, ScriptError, SystemExit => error
    File.write(File.join(held, "keeper.log"), "#{Time.now}\n#{error.full_message(highlight: false)}\n")
  end

  def held = @held ||= File.expand_path(File.join(Open3.capture2("git", "-C", ROOT, "rev-parse", "--git-common-dir").first.strip, "stand"), ROOT)

  private def inputs = @inputs ||= JSON.parse(File.read(File.join(held, "inputs")))

  def state = @state ||= Digest::SHA256.hexdigest(Dir.glob("{test/**/*.rb,lib/generator/{made,pin}.rb}", base: ROOT).sort.map { |file| File.binread(File.join(ROOT, file)) }.join)

  private

  def mark(text, more = "") = File.join(held, "told", Digest::SHA256.hexdigest("#{text}#{more}"))

  def told?(text) = File.exist?(mark(text))

  def tell(text, more = "")
    added = block_given? ? yield : []
    FileUtils.mkdir_p(File.join(held, "told"))
    File.open(mark(text, more), File::WRONLY | File::CREAT | File::EXCL).close
    warn text, *added
    TELL
  rescue Errno::EEXIST
    0
  end

  def due
    made = inputs.fetch("outputs").flat_map { |place| Dir.glob(File.join(place, "{,*/}engine", "made")) }.sort.map { |file| File.dirname(file, 2) }
    others = made.to_h { |output| [Made.read(output).fetch("generator"), output] }.except(Made.here)
    { Made.here => nil, **others }.reject { |digest, output| output ? File.file?(Stand.result(digest)) : Stand.current(digest).any? }.to_a
  end

  def go(digest, output)
    clear(digest)
    tree = File.join(held, "tree")
    copied, tests = copy(tree), Stand.tests
    digest = copied unless output
    place = Stand.place(digest)
    FileUtils.mkdir_p(place)
    FileUtils.rm_f(Stand.result(digest))
    File.write(files(digest), JSON.generate(blobs(tree))) unless output
    standing = File.join("test", "stand", "standing")
    before = text(File.join(tree, standing))
    log = File.join(place, "log")
    system(environment, inputs.fetch("ruby"), File.join(tree, "test", "stand.rb"), *words(output), in: File::NULL, out: log, err: [:child, :out])
    ended(digest, tests, $?, log) unless File.file?(Stand.result(digest))
    after = text(File.join(tree, standing))
    File.write(File.join(ROOT, standing), after) if after != before && text(File.join(ROOT, standing)) == before
    digest
  end

  def ended_at(digest, name) = File.join(Stand.place(digest), "checks", asking, name.tr("/", "-"))

  def asking
    files = Dir.glob("test/**/*", base: ROOT).sort.grep_v(%r{\Atest/(?:rules|stand|watch)}).select { |file| File.file?(File.join(ROOT, file)) }
    Digest::SHA256.hexdigest([JSON.generate(inputs), *files.map { |file| File.binread(File.join(ROOT, file)) }].join)[0, 16]
  end

  def check
    digest = Made.here
    name = unchecked or return
    tree, ended = File.join(held, "tree"), ended_at(digest, name)
    return unless copy(tree) == digest && ended == ended_at(digest, name)

    FileUtils.mkdir_p(File.dirname(ended))
    began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    system(environment.merge("CRUBY_SOURCE" => inputs.fetch("cruby"), "GENERATOR_WORK" => nil), inputs.fetch("ruby"), File.join(tree, "test", "cut.rb"), File.join(tree, "test", "#{name}.rb"), in: File::NULL, out: "#{ended}.log", err: [:child, :out])
    seconds = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - began).round
    put(ended, "#{name}: #{$?.success? ? "passed" : "FAILED"}, #{$?.exitstatus ? "exit #{$?.exitstatus}" : "signal #{$?.termsig}"}, #{seconds}s, #{ended}.log\ngenerator: #{digest}\n")
  end

  def clear(digest)
    kept = [digest, last["generator"], Stand.held(Stand::FILE)["generator"]]
    Dir.glob(File.join(held, "*", "output")).each { |output| FileUtils.rm_rf(output) unless kept.include?(File.basename(File.dirname(output))) }
    FileUtils.rm_rf(inputs["work"]) if inputs["work"]
  end

  def copy(tree)
    begin
      digest = Made.here
      FileUtils.rm_rf(tree)
      FileUtils.mkdir_p(tree)
      (Dir.children(ROOT) - [".git"]).sort.each { |name| FileUtils.cp_r(File.join(ROOT, name), tree) }
    end until Made.here == digest
    File.write(File.join(tree, ".git"), "gitdir: #{Stand.git("rev-parse", "--absolute-git-dir")}\n")
    digest
  end

  def words(output)
    given = ->(*names) { names.map { |name| inputs.fetch(name) } }
    output ? ["made", *given["app", "made"], output, Stand.git("rev-parse", "HEAD")] : given["app", "made", "rubygems", "cruby", "picoruby", "revision"]
  end

  def environment
    ENV.keys.grep(/\A(?:BUNDLE|BUNDLER|GEM|RUBY)/).to_h { |name| [name, nil] }.merge(
      "PATH" => [File.dirname(inputs.fetch("ruby")), *inputs["lean"], "/usr/bin", "/bin", "/usr/sbin", "/sbin"].join(":"), "CHECK_CACHE" => inputs.fetch("cache"), "PICORUBY_REVISION" => inputs.fetch("revision"), "GENERATOR_WORK" => inputs["work"],
      "LANG" => "C.UTF-8", "LC_ALL" => nil, "LC_CTYPE" => nil
    )
  end

  def ended(digest, tests, status, log)
    put(Stand.result(digest), "stand: FAILED\nreached: nothing\nstopped: test/stand.rb itself, #{status}, log #{log}\ngenerator: #{digest}\ntests: #{tests}\n#{File.readlines(log).last(10).join}")
  end

  def put(file, text)
    File.write("#{file}.log.new", text)
    File.rename("#{file}.log.new", file)
  end

  def text(file) = File.file?(file) ? File.read(file) : ""

  def files(digest) = File.join(Stand.place(digest), "files")

  def blobs(root)
    names = Open3.capture2("git", "-C", root, "ls-files", "-z", "--cached", "--others", "--exclude-standard").first.split("\0") - [Stand::FILE.delete_prefix("#{ROOT}/")]
    names.uniq.sort.select { |name| File.file?(File.join(root, name)) }.to_h { |name| [name, Made.blob(File.binread(File.join(root, name)))] }
  end

  def last = File.file?(file = File.join(held, "last")) ? JSON.parse(File.read(file)) : {}

  def compared(digest)
    before = last
    reached = Stand.held(Stand.result(digest))["reached"]
    now = File.file?(files(digest)) ? JSON.parse(File.read(files(digest))) : (Made.here == digest ? blobs(ROOT) : nil)
    put(File.join(held, "last"), JSON.generate("generator" => digest, "reached" => reached, "files" => now))
    lines = ["than before: #{farther(before["reached"], reached)}"]
    lines << "before: #{before["generator"]}" if before["generator"]
    lines << "files changed since: #{(before["files"].to_a - now.to_a | now.to_a - before["files"].to_a).map(&:first).uniq.sort.join(" ")}" if before["files"] && now
    lines << "not run: #{CHECKS.join(" ")}, #{coming} commits of #{NEXT} come first" if coming.positive?
    lines + named(digest)
  end

  def farther(before, now)
    return "nothing was told before" unless before

    order = [now, before].map { |name| Steps::NAMES.index(name) || -1 }.then { |left, right| left <=> right }
    order.zero? ? "the same, #{now}" : "#{order.positive? ? "FARTHER" : "BACK"}, #{before} -> #{now}"
  end

  def named(digest)
    log = File.join(Stand.place(digest), "logs", "names.log")
    Stand.held(Stand.result(digest))["check-A"].to_s.start_with?("FAILED") ? ["check A says:", *File.readlines(log, chomp: true).last(12)] : []
  end
end

if $PROGRAM_NAME == __FILE__
  ENV.delete_if { |name, _| name.start_with?("GIT_") }
  Encoding.default_external = Encoding::UTF_8
  exit(Watch.wait(Integer(ARGV.fetch(1)))) if ARGV.first == "wait"
  exit(Watch.keep) if ARGV.first == "keep"
  words = $stdin.tty? ? "" : $stdin.read
  exit(Watch.new(words.strip.empty? ? {} : JSON.parse(words)).run)
end
