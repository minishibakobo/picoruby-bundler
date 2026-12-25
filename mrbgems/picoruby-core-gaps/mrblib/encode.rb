class String
  WIDE_ENCODINGS = {
    "UTF-16LE" => [2, "v*"], "UTF-16BE" => [2, "n*"],
    "UTF-32LE" => [4, "V*"], "UTF-32BE" => [4, "N*"],
    "UTF-16" => [2, "n*"], "UTF-32" => [4, "N*"]
  }.freeze
  BOM_ENCODINGS = %w[UTF-16 UTF-32].freeze
  WINDOWS_1252 = [0x20ac, nil, 0x201a, 0x192, 0x201e, 0x2026, 0x2020, 0x2021, 0x2c6, 0x2030, 0x160, 0x2039, 0x152, nil, 0x17d, nil, nil, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014, 0x2dc, 0x2122, 0x161, 0x203a, 0x153, nil, 0x17e, 0x178].freeze
  LATIN_ENCODINGS = {"ISO-8859-1" => (0x80..0x9f).to_a.freeze, "WINDOWS-1252" => WINDOWS_1252, "CP1252" => WINDOWS_1252}.freeze
  private_constant :WIDE_ENCODINGS, :BOM_ENCODINGS, :WINDOWS_1252, :LATIN_ENCODINGS

  alias __encode_without_wide encode

  def encode(*encodings, **options)
    __encode_without_wide(*encodings, **options)
  rescue Encoding::ConverterNotFoundError
    if (table = LATIN_ENCODINGS[encodings[1].to_s.upcase])
      text = __decode_latin(table, encodings[1].to_s, options)
      return encodings[0].to_s.upcase == "UTF-8" ? text : text.encode(encodings[0], **options)
    end
    if (table = LATIN_ENCODINGS[encodings[0].to_s.upcase])
      text = encodings[1] ? encode("UTF-8", *encodings[1..], **options) : self
      return text.__encode_latin(table, encodings[0].to_s, options)
    end
    target = WIDE_ENCODINGS[encodings[0].to_s.upcase]
    source = WIDE_ENCODINGS[encodings[1].to_s.upcase] unless BOM_ENCODINGS.include?(encodings[1].to_s.upcase)
    raise unless target || source
    text = source ? __decode_wide(*source, encodings[1].to_s, options) : __encode_without_wide("UTF-8", *encodings[1..], **options)
    return "\uFEFF#{text}".__encode_wide(*target) if BOM_ENCODINGS.include?(encodings[0].to_s.upcase)
    target ? text.__encode_wide(*target) : text.__encode_without_wide(encodings[0], **options)
  end

  def __encode_latin(table, name, options)
    raise Encoding::InvalidByteSequenceError, "invalid byte sequence in UTF-8" unless valid_encoding?
    result = "".b
    each_char do |character|
      code = character.ord
      byte = code < 0x80 || (0xa0..0xff).include?(code) ? code : table.index(code)&.+(0x80)
      if byte
        result << byte.chr
      elsif (fallback = options[:fallback])
        result << (fallback.respond_to?(:call) ? fallback.call(character) : fallback[character]).b
      elsif options[:undef] == :replace
        result << (options[:replace] || "?").b
      elsif options[:xml]
        result << "&#x#{code.to_s(16).upcase};"
      else
        raise Encoding::UndefinedConversionError, "U+#{code.to_s(16).upcase.rjust(4, "0")} from UTF-8 to #{name}"
      end
    end
    result
  end

  def __decode_latin(table, name, options)
    codes = b.unpack("C*").map do |byte|
      next byte unless (0x80..0x9f).include?(byte)
      table[byte - 0x80] or options[:undef] == :replace ? 0xfffd : raise(Encoding::UndefinedConversionError, "\"\\x#{byte.to_s(16).upcase}\" to UTF-8 in conversion from #{name} to UTF-8")
    end
    codes.pack("U*").force_encoding("UTF-8")
  end

  def __encode_wide(width, format)
    raise Encoding::InvalidByteSequenceError, "invalid byte sequence in UTF-8" unless valid_encoding?
    units = unpack("U*")
    if width == 2
      units = units.flat_map { |code| code < 0x10000 ? [code] : [0xd7c0 + (code >> 10), 0xdc00 + (code & 0x3ff)] }
    end
    units.pack(format).force_encoding("BINARY")
  end

  def __decode_wide(width, format, name, options)
    units = b.unpack(format)
    valid = bytesize % width == 0
    codes = []
    until units.empty?
      code = units.shift
      if width == 2 && (0xd800..0xdbff).include?(code) && (0xdc00..0xdfff).include?(units[0])
        code = ((code - 0xd7c0) << 10) + (units.shift - 0xdc00)
      elsif (0xd800..0xdfff).include?(code) || code > 0x10ffff
        valid = false
        code = 0xfffd
      end
      codes << code
    end
    codes << 0xfffd if bytesize % width != 0
    raise Encoding::InvalidByteSequenceError, "invalid byte sequence in #{name}" unless valid || options[:invalid] == :replace
    codes.pack("U*").force_encoding("UTF-8")
  end
end
