require "open3"
require "set"

class PicoRubySource
  CODE = /\.(?:c|h|rb|rake|gembox|gemspec|inc|y)\z|(?:\A|\/)Rakefile\z/
  FUNCTION = /^(?!static)(?:\w[\w \t*]*[ \t*])?(\w*_\w+)[ \t]*\([^;{}()]*(?:\([^()]*\)[^;{}()]*)*\)\s*\{/

  attr_reader :functions

  def self.load(directory, cache)
    return Marshal.load(File.binread(cache)) if File.exist?(cache)

    new(directory).tap { |source| File.binwrite(cache, Marshal.dump(source)) }
  end

  def initialize(directory)
    @lines = Set.new
    @functions = Set.new
    @text = +""
    files(directory).grep(CODE).each { |file| read(File.join(directory, file)) }
  end

  def to_s = "#{@lines.size} lines, #{@functions.size} functions"

  def line?(text) = code?(text) && @lines.include?(squeeze(text))

  def part?(text) = code?(text) && @text.include?(squeeze(text))

  def matched?(pattern)
    regexp = Regexp.new(pattern)
    fixed = pattern.gsub(/\\[A-Za-z]|\[(?:\\.|[^\]])*\]/, " ").scan(/[A-Za-z_]{3,}/)
    fixed.any? && !regexp.match?("") && @text.match?(regexp)
  rescue RegexpError
    false
  end

  private

  def files(directory)
    output, status = Open3.capture2("git", "-C", directory, "ls-files", "--recurse-submodules", "-z")
    status.success? ? output.split("\0") : raise("no checkout of PicoRuby in #{directory}")
  end

  def read(file)
    return unless File.file?(file)

    text = File.binread(file).force_encoding("UTF-8").scrub
    text = text.gsub(%r{/\*.*?\*/}m, " ") if file.match?(/\.(?:c|h|inc|y)\z/)
    @functions.merge(text.scan(FUNCTION).flatten)
    text.each_line do |line|
      line = squeeze(line)
      next if !code?(line) || line.match?(%r{\A(?:#\s|//)})

      @text << line << "\n" if @lines.add?(line)
    end
  end

  def squeeze(text) = text.strip.gsub(/\s+/, " ")

  def code?(text)
    text = text.strip
    text.size >= 12 && text.scan(/[A-Za-z_]\w*/).size >= 2 && text.match?(/[(){}\[\];=<>&|]|\A#\w/)
  end
end
