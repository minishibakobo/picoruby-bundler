class MatchData
  def byteoffset(n)
    from = self.begin(n)
    return [nil, nil] if from.nil?
    text = string
    [text[0, from].bytesize, text[0, self.end(n)].bytesize]
  end
end

class Regexp
  FIXEDENCODING = 16 unless const_defined?(:FIXEDENCODING)
  NOENCODING = 32 unless const_defined?(:NOENCODING)

  def self.__expand(source)
    return source unless source.include?("{Default_Ignorable_Code_Point}")
    source.gsub("\\p{Default_Ignorable_Code_Point}") { "[#{DEFAULT_IGNORABLE}]" }.gsub("\\P{Default_Ignorable_Code_Point}") { "[^#{DEFAULT_IGNORABLE}]" }
  end

  alias_method :__initialize_engine, :initialize
  private :__initialize_engine
  def initialize(*args, timeout: nil)
    raise NotImplementedError, "PicoRuby stops no match by a timeout" if timeout
    raise FrozenError.new("can't modify frozen Regexp: #{inspect}", receiver: self) if frozen?
    source = args[0]
    option = args[1]
    raise ArgumentError, "unknown regexp option: #{option}" if option.is_a?(String) && option.chars.any? { !"imxunes".include?(it) }
    if args.size.between?(1, 2) && !source.is_a?(Regexp)
      source = CRubyCoreConvert.string(source).dup
      source.force_encoding("BINARY") if !source.valid_encoding? && (Integer === option ? option.anybits?(NOENCODING) : String === option && option.include?("n"))
      source = Regexp.__expand(source)
      args = args.size == 2 ? [source, option] : [source]
    end
    __initialize_engine(*args)
    freeze if instance_of?(Regexp)
  end
end
