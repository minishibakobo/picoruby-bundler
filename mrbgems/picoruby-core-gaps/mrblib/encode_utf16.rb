class String
  WIDE_ENCODINGS = {
    "UTF-16LE" => [2, "v*"], "UTF-16BE" => [2, "n*"],
    "UTF-32LE" => [4, "V*"], "UTF-32BE" => [4, "N*"],
    "UTF-16" => [2, "n*"], "UTF-32" => [4, "N*"]
  }.freeze
  BOM_ENCODINGS = %w[UTF-16 UTF-32].freeze
  private_constant :WIDE_ENCODINGS, :BOM_ENCODINGS

  alias __encode_without_wide encode

  def encode(*encodings, **options)
    __encode_without_wide(*encodings, **options)
  rescue Encoding::ConverterNotFoundError
    target = WIDE_ENCODINGS[encodings[0].to_s.upcase]
    source = WIDE_ENCODINGS[encodings[1].to_s.upcase] unless BOM_ENCODINGS.include?(encodings[1].to_s.upcase)
    raise unless target || source
    text = source ? __decode_wide(*source, encodings[1].to_s, options) : __encode_without_wide("UTF-8", *encodings[1..], **options)
    return "\uFEFF#{text}".__encode_wide(*target) if BOM_ENCODINGS.include?(encodings[0].to_s.upcase)
    target ? text.__encode_wide(*target) : text.__encode_without_wide(encodings[0], **options)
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
