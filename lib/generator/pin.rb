require "open3"
require_relative "tree"

class Pin
  TOLD = "long major = RUBY_API_VERSION_MAJOR;\nlong minor = RUBY_API_VERSION_MINOR;\nlong teeny = RUBY_VERSION_TEENY;\nconst char revision[] = RUBY_FULL_REVISION;\n"
  VERSION, REVISION = File.read(File.expand_path("../../cruby.pin", __dir__)).split.freeze
  Mismatch = Class.new(StandardError)

  def self.check(source)
    running = [RUBY_VERSION, RUBY_REVISION]
    raise Mismatch, "cruby.pin has #{VERSION} #{REVISION}, the CRuby that runs this is #{running.join(" ")}" unless running == [VERSION, REVISION]

    told = new(source).told
    raise Mismatch, "cruby.pin has #{VERSION} #{REVISION}, the source of CRuby in #{source} is #{told.join(" ")}" unless told == [VERSION, REVISION]
  end

  def initialize(source)
    @source = source
  end

  def told
    headers = %w[include/ruby/version.h version.h revision.h].map { |name| File.join(@source, name) }.select { |file| File.file?(file) }
    text, = Open3.capture2("gcc", "-E", "-I#{File.join(@source, "include")}", "-I#{@source}", "-x", "c", "-", stdin_data: "#{headers.map { |file| "#include \"#{file}\"\n" }.join}#{TOLD}", err: File::NULL)
    held = Tree.read(text, "the version of #{@source}") { true }.tops.to_h { |top| [top.name, top.init] }
    numbers = %w[major minor teeny].map { |name| held[name]&.value || "?" }
    revision = held["revision"]
    [numbers.join("."), revision&.kind == :StringLiteral ? revision.value[1..-2] : "without a revision"]
  end
end
