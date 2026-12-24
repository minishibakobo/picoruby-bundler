class StringScanner
  ANCHORED = {}
  ANCHORED_FIXED = {}
  private_constant :ANCHORED, :ANCHORED_FIXED

  class Match
    def initialize(match, base)
      @match = match
      @base = base
    end

    def byteoffset(index) = @match.byteoffset(index).map { it && it + @base }

    def [](index) = @match[Integer === index && index < 0 && index >= -size ? index + size : index]

    def size = @match.size

    def captures = @match.captures

    def named_captures = @match.named_captures
  end

  def self.must_C_version = self

  def self.anchored(regexp, fixed)
    table = fixed ? ANCHORED_FIXED : ANCHORED
    table.clear if table.size > 512
    tail = (regexp.options & Regexp::EXTENDED) == 0 ? "" : "\n"
    table[regexp] ||= Regexp.new("#{fixed ? '\\G' : '\\A'}(?:#{regexp.source}#{tail})", regexp.options)
  end
end

ScanError = StringScanner::Error

class Regexp
  def __smatch(string, position, anchored, fixed)
    regexp = anchored ? StringScanner.anchored(self, fixed) : self
    match = fixed ? regexp.match(string, string.byteslice(0, position).size) : regexp.match(string.byteslice(position, string.bytesize - position))
    match && StringScanner::Match.new(match, fixed ? 0 : position)
  end
end

class String
  def __binary? = encoding == Encoding::BINARY
end

CRubyFeatures.register("strscan", "strscan.so") {}
