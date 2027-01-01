require "fileutils"
require "open3"
require_relative "../lib/generator/made"
require_relative "stand/hand"
require_relative "stand/rules"
require_relative "stand/steps"

class Stand
  FILE = File.join(__dir__, "stand", "standing").freeze
  NOTED = %w[stand reached stopped base generator cruby picoruby check-A ledger rules hand].freeze

  def self.git(*arguments)
    output, status = Open3.capture2("git", "-C", Made::ROOT, *arguments)
    abort("git #{arguments.join(" ")}: #{status}") unless status.success?
    output.strip
  end

  def self.committed(commit)
    Made.digest(git("ls-tree", "-r", commit, "--", *Made::PARTS).lines(chomp: true).to_h { |line| line.split("\t").then { |told, path| [path, told.split.last] } })
  end

  def self.place(digest) = File.expand_path(File.join(git("rev-parse", "--git-common-dir"), "stand", digest), Made::ROOT)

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

  def self.hand(commit)
    Dir.mktmpdir do |work|
      parts, = Open3.capture2("git", "-C", Made::ROOT, "archive", commit, "--", "bin", "fixed", "lib", binmode: true)
      Open3.capture2("tar", "-x", "-C", work, stdin_data: parts, binmode: true)
      Hand.count(work)
    end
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
    standing = Stand.held(FILE)
    reached = steps.take_while(&:passed).size
    counted = @sources ? [ledger, rules, hand(standing)] : []
    passed = reached >= Steps::NAMES.index(standing["reached"]).to_i + (standing.empty? ? 0 : 1) && counted.all?(&:first)
    result = told(steps, reached, standing, passed, named, counted.map(&:last))
    File.write(Stand.result(@digest), result)
    File.write(FILE, result.lines.grep(/\A(?:reached|commit|generator|cruby|picoruby): /).join) if passed && (@sources ? named : standing.empty?)
    puts result
    passed
  end

  private

  def named_nothing
    return unless @sources

    system(RbConfig.ruby, File.join(__dir__, "names", "check.rb"), out: File.join(@place, "logs", "names.log"), err: [:child, :out])
  end

  def book = @book ||= Rules.new("#{@output}.ledger")

  def ledger
    return [false, "ledger: FAILED, not written"] unless book.read?

    [book.faults.empty?, "ledger: #{book.faults.empty? ? "passed" : "FAILED, #{book.faults.size} faults"}, #{@output}.ledger"]
  end

  def rules
    return [false, "rules: FAILED, there is no ledger"] unless book.read?

    File.write(File.join(@place, "logs", "rules.log"), book.single.map { |line| "#{line}\n" }.join)
    [book.single.empty?, "rules: #{book.single.empty? ? "passed" : "FAILED, #{book.single.size} fit one function"}, #{File.join(@place, "logs", "rules.log")}"]
  end

  def hand(standing)
    fixed, strings = Hand.count(Made::ROOT)
    base = standing.empty? ? nil : Stand.hand(standing.fetch("commit")).sum
    good = base.nil? || fixed + strings <= base
    [good, "hand: #{good ? "passed" : "FAILED"}, #{fixed} lines in fixed/ and #{strings} in strings, base #{base || "none"}"]
  end

  def told(steps, reached, standing, passed, named, counted)
    lines = ["stand: #{passed ? "passed" : "FAILED"}", "reached: #{reached.zero? ? "nothing" : Steps::NAMES[reached - 1]}"]
    lines << (reached == Steps::NAMES.size ? "stopped: no" : "stopped: #{steps.last.name}, exit #{steps.last.exit}#{", #{steps.last.detail}" unless steps.last.detail.empty?}")
    lines << "base: #{standing.empty? ? "none" : "#{standing["reached"]} #{standing["commit"]}"}"
    lines << "commit: #{@commit}#{" and what is not committed" unless Stand.committed(@commit) == @digest}"
    lines << "generator: #{@digest}"
    lines << "output: #{@sources ? "generated here" : "made before"}"
    lines << "cruby: #{@told.fetch("cruby")}" << "picoruby: #{@told.fetch("picoruby")}"
    lines << "check-A: #{named ? "passed" : "FAILED"}, #{File.join(@place, "logs", "names.log")}" if @sources
    lines.concat(counted)
    steps.each { |step| lines << "#{step.name}: exit #{step.exit}#{", #{step.detail}" unless step.detail.empty?}, #{step.log}" }
    "#{lines.join("\n")}\n"
  end
end

exit(ARGV.first == "made" ? Stand.made(*ARGV.drop(1)).run : Stand.make(*ARGV).run) if $PROGRAM_NAME == __FILE__
