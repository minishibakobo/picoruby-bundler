require "json"
require "securerandom"
require "tmpdir"
require_relative "../stand"
require_relative "joined"

at_exit { puts "ended" if $!.nil? || $!.is_a?(SystemExit) }

module Case
  def self.joined
    @joined ||= begin
      given = JSON.parse(File.read(Stand.place("inputs")))
      output = ENV["JOINED_OUTPUT"]
      output ||= Dir.glob(Stand.place("*/output")).select { |path| File.exist?(File.join(path, "engine", "made")) }.max_by { |path| File.mtime(path) } or abort("no output is there, generate one")
      room = Dir.mktmpdir("joined")
      at_exit { FileUtils.remove_entry(room) }
      Joined.new(given.fetch("cruby"), given.fetch("picoruby"), ENV.fetch("JOINED_WORK") { given.fetch("work") }, output, File.join(room, "output"))
    end
  end

  def self.try(title) = plain(title) { |name| alone { yield(joined, name) } }

  def self.plain(title)
    @failed = nil
    passed = yield("n#{SecureRandom.hex(6)}")
    puts "#{passed ? "ok  " : "FAIL"} #{title}#{"\n     #{@failed}" unless passed}"
    at_exit { exit(1) } unless passed
  end

  def self.same(title, program, source = nil)
    try(title) do |joined, name|
      program = program.gsub("NAME", name)
      names = source ? [name] : []
      joined.extension(name, source.gsub("NAME", name)) if source
      expect(joined.run(program, *names, tool: true), joined.run(program, *names))
    end
  end

  def self.alone(&) = ENV["JOINED_WORK"] ? yield : Stand.alone(true, &)

  def self.expect(wanted, given)
    return true if wanted == given

    @failed = "#{"#{@failed}\n     " if @failed}wanted #{wanted.inspect}, got #{given.inspect[0, 300]}"
    false
  end
end
