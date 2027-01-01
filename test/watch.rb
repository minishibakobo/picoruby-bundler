require "digest"
require "fileutils"
require "json"
require "open3"

class Watch
  TELL = 2
  PAUSE = 2
  ROOT = File.expand_path("..", __dir__)
  LACKS = "Rails was not run: "

  def self.wait(seconds)
    ends = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    until (code = new({}).run) == TELL
      return puts("nothing changed in #{seconds} seconds, start the wait again") || 0 if Process.clock_gettime(Process::CLOCK_MONOTONIC) > ends

      sleep(PAUSE)
    end
    code
  end

  def initialize(asked)
    @asked = asked
  end

  def run
    return 0 if @asked["agent_id"]

    require_relative "stand"
    waiting = due.map(&:first)
    ran = waiting.any? && Stand.alone(false) { due.first&.then { |digest, output| go(digest, output) } }
    ready = [ran || nil, *waiting, Made.here].compact.uniq.find { |digest| File.file?(Stand.result(digest)) && !told?(File.read(Stand.result(digest))) }
    ready ? tell(File.read(Stand.result(ready))) { compared(ready) } : 0
  rescue StandardError, ScriptError => error
    tell("#{LACKS}#{error.full_message(highlight: false)}\n", state)
  end

  private

  def held = @held ||= File.expand_path(File.join(Open3.capture2("git", "-C", ROOT, "rev-parse", "--git-common-dir").first.strip, "stand"), ROOT)

  def inputs = @inputs ||= JSON.parse(File.read(File.join(held, "inputs")))

  def state = Digest::SHA256.hexdigest(Dir.glob("{test/**/*.rb,lib/generator/{made,pin}.rb}", base: ROOT).sort.map { |file| File.binread(File.join(ROOT, file)) }.join)

  def mark(text, more = "") = File.join(held, "told", Digest::SHA256.hexdigest("#{text}#{more}"))

  def told?(text) = File.exist?(mark(text))

  def tell(text, more = "")
    FileUtils.mkdir_p(File.join(held, "told"))
    File.open(mark(text, more), File::WRONLY | File::CREAT | File::EXCL).close
    warn text, *(yield if block_given?)
    TELL
  rescue Errno::EEXIST
    0
  end

  def due
    made = inputs.fetch("outputs").flat_map { |place| Dir.glob(File.join(place, "{,*/}engine", "made")) }.sort.map { |file| File.dirname(file, 2) }
    others = made.to_h { |output| [Made.read(output).fetch("generator"), output] }.except(Made.here)
    { Made.here => nil, **others }.reject { |digest, _| File.file?(Stand.result(digest)) }.to_a
  end

  def go(digest, output)
    clear(digest)
    tree = File.join(held, "tree")
    copied = copy(tree)
    digest = copied unless output
    place = Stand.place(digest)
    FileUtils.mkdir_p(place)
    File.write(files(digest), JSON.generate(blobs(tree))) unless output
    standing = File.join("test", "stand", "standing")
    before = text(File.join(tree, standing))
    log = File.join(place, "log")
    system(environment, inputs.fetch("ruby"), File.join(tree, "test", "stand.rb"), *words(output), in: File::NULL, out: log, err: [:child, :out])
    ended(digest, $?, log) unless File.file?(Stand.result(digest))
    after = text(File.join(tree, standing))
    File.write(File.join(ROOT, standing), after) if after != before && text(File.join(ROOT, standing)) == before
    digest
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
      "PATH" => [File.dirname(inputs.fetch("ruby")), *inputs["lean"], "/usr/bin", "/bin"].join(":"), "CHECK_CACHE" => inputs.fetch("cache"), "PICORUBY_REVISION" => inputs.fetch("revision"), "GENERATOR_WORK" => inputs["work"]
    )
  end

  def ended(digest, status, log)
    File.write(Stand.result(digest), "stand: FAILED\nreached: nothing\nstopped: test/stand.rb itself, #{status}, log #{log}\ngenerator: #{digest}\n#{File.readlines(log).last(10).join}")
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
    File.write(File.join(held, "last"), JSON.generate("generator" => digest, "reached" => reached, "files" => now))
    lines = ["than before: #{farther(before["reached"], reached)}"]
    lines << "before: #{before["generator"]}" if before["generator"]
    lines << "files changed since: #{(before["files"].to_a - now.to_a | now.to_a - before["files"].to_a).map(&:first).uniq.sort.join(" ")}" if before["files"] && now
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
  exit(Watch.wait(Integer(ARGV.fetch(1)))) if ARGV.first == "wait"
  words = $stdin.tty? ? "" : $stdin.read
  exit(Watch.new(words.strip.empty? ? {} : JSON.parse(words)).run)
end
