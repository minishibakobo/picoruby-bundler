class Pin
  VERSION, REVISION = File.read(File.expand_path("../../cruby.pin", __dir__)).split.freeze
  PICORUBY, PICORUBY_REVISION = File.read(File.expand_path("../../picoruby.pin", __dir__)).split.freeze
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
    major, minor = %w[MAJOR MINOR].map { |part| number("include/ruby/version.h", "RUBY_API_VERSION_#{part}") }
    [[major, minor, number("version.h", "RUBY_VERSION_TEENY")].map { |part| part || "?" }.join("."), read("revision.h")[/^#\s*define\s+RUBY_FULL_REVISION\s+"(\h+)"/, 1] || "without a revision"]
  end

  private

  def number(file, name) = read(file)[/^#\s*define\s+#{name}\s+(\d+)/, 1]

  def read(file) = File.file?(path = File.join(@source, file)) ? File.read(path) : ""
end
