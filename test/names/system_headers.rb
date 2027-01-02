require "open3"
require "set"

class SystemHeaders
  def initialize(cruby, places: SystemHeaders.places, library: SystemHeaders.library)
    exported = Open3.capture2("nm", "-D", "--defined-only", library).first.scan(/ [TWi] (\w+)/).flatten.to_set
    @names = places.flat_map { |place| headers(place) }.flat_map { |file| File.binread(file).scan(/\b([A-Za-z_]\w*)\s*\(/).flatten & exported.to_a }.to_set.reject { |name| cruby.function?(name) }.to_set
  end

  attr_reader :names

  def include?(name) = @names.include?(name)

  def self.places
    _, told, = Open3.capture3("gcc", "-xc", "-E", "-v", File::NULL)
    told[/<\.\.\.> search starts here:\n(.*?)^End of/m, 1].lines.map(&:strip).select { |place| File.directory?(place) }.map { |place| File.realpath(place) }.uniq
  end

  def self.library = Open3.capture2("gcc", "-print-file-name=libc.so.6").first.strip

  private

  def headers(place)
    files = Dir.glob(File.join(place, "**", "*.h"))
    others = files.select { |file| File.basename(file) == "ruby.h" }.map { |file| "#{File.dirname(file)}/" }
    files.reject { |file| others.any? { |other| other.chomp("/") == place ? false : file.start_with?(other) } }
  end
end
