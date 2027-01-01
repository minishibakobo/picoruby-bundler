require "fileutils"
require "open3"
require_relative "../lib/generator/made"
require_relative "stand/steps"

class Stand
  FILE = File.join(__dir__, "stand", "standing").freeze
  NOTED = %w[stand reached stopped base generator cruby picoruby check-A rules].freeze

  ALONE = "STAND_ALONE"

  def self.git(*arguments)
    output, status = Open3.capture2("git", "-C", Made::ROOT, *arguments)
    abort("git #{arguments.join(" ")}: #{status}") unless status.success?
    output.strip
  end

  def self.committed(commit)
    Made.digest(git("ls-tree", "-r", commit, "--", *Made::PARTS).lines(chomp: true).to_h { |line| line.split("\t").then { |told, path| [path, told.split.last] } })
  end

  def self.place(digest) = File.expand_path(File.join(git("rev-parse", "--git-common-dir"), "stand", digest), Made::ROOT)

  def self.alone(wait)
    return yield if ENV[ALONE]

    FileUtils.mkdir_p(place(""))
    File.open(place("lock"), File::RDWR | File::CREAT) do |lock|
      lock.close_on_exec = false
      return false unless lock.flock(wait ? File::LOCK_EX : File::LOCK_EX | File::LOCK_NB)

      ENV[ALONE] = "1"
      yield
    ensure
      ENV.delete(ALONE)
    end
  end

  def self.held(file) = File.file?(file) ? File.readlines(file, chomp: true).to_h { |line| line.split(": ", 2) } : {}

  def self.result(digest) = File.join(place(digest), "result")

  def self.made(app, made, output, commit)
    told = Made.read(output) || { "generator" => committed(commit), "cruby" => git("show", "#{commit}:cruby.pin"), "picoruby" => ENV.fetch("PICORUBY_REVISION") }
    new(app, made, output, nil, told, git("rev-parse", commit))
  end

  def self.make(app, made, *sources)
    abort("give the RubyGem files, the source of CRuby, that of PicoRuby and its revision") unless sources.size == 4
    digest = Made.here
    told = { "generator" => digest, "cruby" => File.read(File.join(Made::ROOT, "cruby.pin")).strip, "picoruby" => sources.last }
    new(app, made, File.join(place(digest), "output"), sources, told, git("rev-parse", "HEAD"))
  end

  def self.staged
    Made.digest(git("ls-files", "-s", "--", *Made::PARTS).lines(chomp: true).to_h { |line| line.split("\t").then { |told, path| [path, told.split[1]] } })
  end

  def self.note(digest)
    told = held(result(digest))
    told = { "stand" => "not run", "generator" => digest } if told.empty?
    NOTED.to_h { |key| [key, told[key].to_s] }
  end

  def self.lines(note) = note.reject { |_, value| value.empty? }.map { |key, value| "#{key}: #{value}" }

  def initialize(app, made, output, sources, told, commit)
    @app, @made, @output, @sources, @told, @commit = app, made, output, sources, told, commit
    @digest = told.fetch("generator")
    @place = Stand.place(@digest)
  end

  def run
    steps = Steps.new(@app, @made, @output, File.join(@place, "logs"), @sources).run
    named = named_nothing
    @ruled = ruled if @sources && steps.size > 1
    standing = Stand.held(FILE)
    reached = steps.take_while(&:passed).size
    passed = reached >= Steps::NAMES.index(standing["reached"]).to_i + (standing.empty? ? 0 : 1)
    result = told(steps, reached, standing, passed, named)
    File.write(Stand.result(@digest), result)
    File.write(FILE, result.lines.grep(/\A(?:reached|stopped|commit|generator|cruby|picoruby): /).join) if passed && (@sources ? named : standing.empty?)
    puts result
    passed
  end

  private

  def named_nothing
    return unless @sources

    system(RbConfig.ruby, File.join(__dir__, "names", "check.rb"), out: File.join(@place, "logs", "names.log"), err: [:child, :out])
  end

  def ruled
    log = File.join(@place, "logs", "rules.log")
    files = Dir.glob(File.join(__dir__, "rules", "*.rb")).sort.select { |file| File.read(file).match?(/^Case\./) }
    ended = files.to_h { |file| [File.basename(file, ".rb"), system({ "JOINED_OUTPUT" => @output }, RbConfig.ruby, file, out: [log, "a"], err: [:child, :out])] }
    lines = File.file?(log) ? File.readlines(log, chomp: true) : []
    failed = lines.grep(/\AFAIL /).map { |line| line.delete_prefix("FAIL ") }
    "#{ended.values.all? ? "passed" : "FAILED"}, #{lines.grep(/\Aok /).size} cases pass, #{failed.size} fail#{": #{failed.join("; ")}" if failed.any?}#{", ended early: #{ended.reject { |_, passed| passed }.keys.join(" ")}" if failed.empty? && !ended.values.all?}, #{log}"
  end

  def told(steps, reached, standing, passed, named)
    lines = ["stand: #{if !passed then "FAILED" elsif reached == Steps::NAMES.size then "passed" else "as far as before, and no end" end}", "reached: #{reached.zero? ? "nothing" : Steps::NAMES[reached - 1]}"]
    lines << (reached == Steps::NAMES.size ? "stopped: no" : "stopped: #{steps.last.name}, exit #{steps.last.exit}#{", #{steps.last.detail}" unless steps.last.detail.empty?}")
    lines << "base: #{standing.empty? ? "none" : "#{standing["reached"]} #{standing["commit"]}"}"
    lines << "commit: #{@commit}#{" and what is not committed" unless Stand.committed(@commit) == @digest}"
    lines << "generator: #{@digest}"
    lines << "output: #{@sources ? "generated here" : "made before"}"
    lines << "cruby: #{@told.fetch("cruby")}" << "picoruby: #{@told.fetch("picoruby")}"
    lines << "check-A: #{named ? "passed" : "FAILED"}, #{File.join(@place, "logs", "names.log")}" if @sources
    lines << "rules: #{@ruled}" if @ruled
    steps.each { |step| lines << "#{step.name}: exit #{step.exit}#{", #{step.detail}" unless step.detail.empty?}, #{step.log}" }
    "#{lines.join("\n")}\n"
  end
end

exit(Stand.alone(true) { ARGV.first == "made" ? Stand.made(*ARGV.drop(1)).run : Stand.make(*ARGV).run }) if $PROGRAM_NAME == __FILE__
