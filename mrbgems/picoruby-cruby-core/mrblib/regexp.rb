class MatchData
  unless method_defined?(:byteoffset)
    def byteoffset(n)
      from = self.begin(n)
      return [nil, nil] if from.nil?
      text = string
      [text[0, from].bytesize, text[0, self.end(n)].bytesize]
    end
  end

  alias_method :__named_captures_engine, :named_captures

  def named_captures(symbolize_names: false)
    captures = __named_captures_engine
    return captures unless symbolize_names
    result = {}
    captures.each { |name, value| result[name.to_sym] = value }
    result
  end

  def bytebegin(n) = byteoffset(n)[0]

  def byteend(n) = byteoffset(n)[1]

  def match(n)
    self.begin(n)
    self[n]
  end

  def match_length(n)
    text = match(n)
    text && text.length
  end

  unless method_defined?(:deconstruct)
    def deconstruct = captures
  end

  unless method_defined?(:deconstruct_keys)
    def deconstruct_keys(keys)
      group_names = names
      if keys.nil?
        result = {}
        group_names.each { result[it.to_sym] = self[it] }
        return result
      end
      raise TypeError, "wrong argument type #{CRubyCoreConvert.type_name(keys)} (expected Array)" unless keys.is_a?(Array)
      return {} if group_names.size < keys.size
      result = {}
      keys.each do |key|
        raise TypeError, "wrong argument type #{CRubyCoreConvert.type_name(key)} (expected Symbol)" unless key.is_a?(Symbol)
        return result unless group_names.include?(key.to_s)
        result[key] = self[key]
      end
      result
    end
  end
end

class Regexp
  FIXEDENCODING = 16 unless const_defined?(:FIXEDENCODING)
  NOENCODING = 32 unless const_defined?(:NOENCODING)

  TIMEOUT_LIMIT = 18446744073.709553

  def self.try_convert(object)
    return object if object.is_a?(Regexp)
    return nil unless object.respond_to?(:to_regexp)
    converted = object.to_regexp
    return converted if converted.nil? || converted.is_a?(Regexp)
    raise TypeError, "can't convert #{object.class} into Regexp (#{object.class}#to_regexp gives #{converted.class})"
  end

  def self.__timeout_value(value)
    return nil if value.nil?
    raise TypeError, "no implicit conversion of #{CRubyCoreConvert.type_name(value)} into Float" if String === value || Symbol === value || true.equal?(value) || false.equal?(value)
    raise TypeError, "can't convert #{value.class} into Float" unless value.is_a?(Numeric)
    seconds = value.to_f
    return nil if seconds.nan?
    raise ArgumentError, "invalid timeout: #{value.inspect}" if seconds <= 0
    seconds > TIMEOUT_LIMIT ? TIMEOUT_LIMIT : seconds
  end

  def self.timeout = @__timeout

  def self.timeout=(value)
    @__timeout = __timeout_value(value)
  end

  def self.linear_time?(pattern, options = nil, timeout: nil)
    if pattern.is_a?(Regexp)
      source = pattern.source
    else
      source = CRubyCoreConvert.string(pattern)
      Regexp.new(source, options)
    end
    !__nonlinear_source?(source)
  end

  def self.__nonlinear_source?(source)
    index = 0
    size = source.size
    class_depth = 0
    while index < size
      char = source[index]
      if char == "\\"
        escaped = source[index + 1]
        following = source[index + 2]
        return true if class_depth == 0 && (escaped =~ /[1-9]/ || ((escaped == "k" || escaped == "g") && (following == "<" || following == "'")))
        index += 2
        next
      end
      if class_depth > 0
        if char == "["
          class_depth += 1
        elsif char == "]"
          class_depth -= 1
        end
      elsif char == "["
        class_depth = 1
      elsif char == "(" && source[index + 1] == "?"
        marker = source[index + 2]
        return true if marker == "~" || marker == "("
      end
      index += 1
    end
    false
  end

  def timeout = @__timeout

  def ~
    line = $_
    line.is_a?(String) ? (self =~ line) : nil
  end

  if private_instance_methods(false).include?(:initialize)
    alias_method :__initialize_engine, :initialize
    private :__initialize_engine

    def initialize(*args, timeout: nil)
      raise FrozenError.new("can't modify frozen Regexp: #{inspect}", receiver: self) if frozen?
      source = args[0]
      option = args[1]
      original = nil
      encoding_probe = nil
      raise ArgumentError, "unknown regexp option: #{option}" if option.is_a?(String) && option.chars.any? { !"imxunes".include?(it) }
      if args.size.between?(1, 2) && !source.is_a?(Regexp)
        source = CRubyCoreConvert.string(source).dup
        source.force_encoding("BINARY") if !source.valid_encoding? && (Integer === option ? option.anybits?(NOENCODING) : String === option && option.include?("n"))
        expanded = Regexp.__expand(source)
        unless expanded == source
          original = source.freeze
          source = expanded
          encoding_probe = Regexp.new(Regexp.__expand(original, "(?:)"), option)
          option = option & ~(FIXEDENCODING | NOENCODING) if option.is_a?(Integer)
          option = option.delete("n") if option.is_a?(String)
        end
        args = args.size == 2 ? [source, option] : [source]
      end
      if source.is_a?(Regexp)
        original = source.__original_source
        encoding_probe = source.__encoding_probe
      end
      __initialize_engine(*args)
      @__source = original
      @__encoding_probe = encoding_probe
      @__timeout = Regexp.__timeout_value(timeout)
      bits = 0
      bits = source.options & (FIXEDENCODING | NOENCODING) if source.is_a?(Regexp)
      if option.is_a?(Integer)
        bits |= option & (FIXEDENCODING | NOENCODING)
      elsif option.is_a?(String)
        bits |= FIXEDENCODING if option.include?("u")
        bits |= NOENCODING if option.include?("n")
      end
      @__encoding_bits = bits
      freeze if instance_of?(Regexp)
      self
    end

    alias_method :__initialize_copy_engine, :initialize_copy
    private :__initialize_copy_engine

    def initialize_copy(original)
      __initialize_copy_engine(original)
      freeze if instance_of?(Regexp)
      self
    end
  end

  DEFAULT_IGNORABLE = '\u{AD}\u{34F}\u{61C}\u{115F}-\u{1160}\u{17B4}-\u{17B5}\u{180B}-\u{180F}\u{200B}-\u{200F}\u{202A}-\u{202E}\u{2060}-\u{206F}\u{3164}\u{FE00}-\u{FE0F}\u{FEFF}\u{FFA0}\u{FFF0}-\u{FFF8}\u{1BCA0}-\u{1BCA3}\u{1D173}-\u{1D17A}\u{E0000}-\u{E0FFF}'
  private_constant :DEFAULT_IGNORABLE

  def self.__expand(source, grapheme_cluster = nil)
    if source.include?("{Default_Ignorable_Code_Point}")
      source = source.gsub("\\p{Default_Ignorable_Code_Point}") { "[#{DEFAULT_IGNORABLE}]" }
      source = source.gsub("\\P{Default_Ignorable_Code_Point}") { "[^#{DEFAULT_IGNORABLE}]" }
    end
    __expand_grapheme_clusters(source, grapheme_cluster)
  end

  def self.__expand_grapheme_clusters(source, replacement = nil)
    return source unless source.include?("\\X")
    expanded = +""
    chars = source.chars
    index = 0
    class_depth = 0
    while index < chars.size
      char = chars[index]
      if char == "\\"
        following = chars[index + 1]
        if following == "X" && class_depth == 0
          unless replacement
            replacement = CRubyCoreGraphemeBreak::SOURCE
          end
          expanded << replacement
        else
          expanded << char << following.to_s
        end
        index += 2
        next
      end
      if class_depth > 0
        class_depth += 1 if char == "["
        class_depth -= 1 if char == "]"
      elsif char == "["
        class_depth = 1
      end
      expanded << char
      index += 1
    end
    expanded
  end

  def __original_source = @__source

  def __encoding_probe = @__encoding_probe

  alias_method :__source_engine, :source
  alias_method :__to_s_engine, :to_s

  def source = @__source || __source_engine

  def to_s
    text = __to_s_engine
    return text unless @__source
    expanded = __source_engine
    text.sub(expanded) { @__source }
  end

  alias_method :__options_engine, :options

  def options
    bits = __options_engine
    bits = (bits & ~(FIXEDENCODING | NOENCODING)) | (@__encoding_probe.options & (FIXEDENCODING | NOENCODING)) if @__encoding_probe
    bits |= @__encoding_bits || 0
    text = source
    bits |= FIXEDENCODING if text.bytesize != text.size || text.include?("\\u")
    bits
  end

  alias_method :__inspect_engine, :inspect

  def inspect
    native = __inspect_engine
    flags = native[(native.rindex("/") + 1)..]
    flags += "n" if options & NOENCODING != 0 && !flags.include?("n")
    escaped = ""
    chars = source.chars
    index = 0
    while index < chars.size
      char = chars[index]
      if char == "\\"
        escaped += char + chars[index + 1].to_s
        index += 2
        next
      end
      escaped += char == "/" ? "\\/" : char
      index += 1
    end
    "/#{escaped}/#{flags}"
  end

  class << self
    alias_method :__escape_engine, :escape

    def escape(string) = __escape_engine(string.is_a?(Symbol) ? string.to_s : string)

    alias_method :quote, :escape
  end

  alias_method :__encoding_engine, :encoding

  def encoding = @__encoding_probe ? @__encoding_probe.encoding : __encoding_engine
end

class String
  alias_method :__split_engine, :split

  def split(*args, &block)
    parts = __split_engine(*args)
    return parts unless block
    parts.each(&block)
    self
  end

  if defined?(Regexp::STEP_LIMIT) && !method_defined?(:grapheme_clusters)
    def grapheme_clusters = scan(/\X/)

    def each_grapheme_cluster
      return to_enum(:each_grapheme_cluster) unless block_given?
      grapheme_clusters.each { yield it }
      self
    end
  end
end
