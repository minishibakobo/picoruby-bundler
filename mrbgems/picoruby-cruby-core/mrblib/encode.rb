module CRubyCoreTranscoder
  UNICODE = {"UTF-16LE" => "v*", "UTF-16BE" => "n*", "UTF-32LE" => "V*", "UTF-32BE" => "N*"}
  DECORATIONS = %i[newline universal_newline crlf_newline cr_newline lf_newline xml]

  def self.legacy?(name) = !["UTF-8", "ASCII-8BIT", "US-ASCII"].include?(name)

  def self.canonical(name)
    Encoding.find(name)
  rescue ArgumentError
    nil
  end

  def self.convert(string, from, to, options)
    source, target = canonical(from), canonical(to)
    unless source && target && !UNICODE.key?(source) && [source, target].all? { !legacy?(it) || UNICODE.key?(it) || it.ascii_compatible? && string.b.ascii_only? }
      raise Encoding::ConverterNotFoundError, "code converter not found (#{from} to #{to})"
    end
    return string.dup.force_encoding(target) if string.b.ascii_only? && target.ascii_compatible? && (options.keys & DECORATIONS).empty?
    text = string.__encode_text("UTF-8", source, **options)
    return text.__encode_text(target, "UTF-8", **options.except(*DECORATIONS)).force_encoding(target) unless UNICODE.key?(target)
    raise Encoding::InvalidByteSequenceError, "invalid byte sequence in UTF-8" unless text.__valid_text?
    encode(text, target)
  end

  def self.encode(text, name)
    units = text.unpack("U*")
    units = units.flat_map { it > 0xffff ? [0xd7c0 + (it >> 10), 0xdc00 + (it & 0x3ff)] : it } if name.start_with?("UTF-16")
    units.pack(UNICODE[name]).force_encoding(name)
  end
end

class String
  alias __encode_text encode
  alias __valid_text? valid_encoding?

  def encode(*encodings, **options)
    source = encodings[1] || __encoding_name
    if source.nil?
      begin
        result = __encode_text(*encodings, **options)
        return encodings[0] == "US-ASCII" ? result.force_encoding(encodings[0]) : result
      rescue Encoding::ConverterNotFoundError
        source = encoding
      end
    end
    target = encodings[0] || Encoding.default_internal || source
    source = CRubyCoreConvert.string(source)
    target = CRubyCoreConvert.string(target)
    return dup if source.casecmp?(target) && options.empty? && CRubyCoreTranscoder.canonical(source)
    CRubyCoreTranscoder.convert(self, source, target, options)
  end

  def valid_encoding?
    name = __encoding_name
    return __valid_text? if name.nil?
    return ascii_only? if name == "US-ASCII"
    CRubyCoreTranscoder.convert(self, name, "UTF-8", {undef: :replace})
    true
  rescue Encoding::InvalidByteSequenceError
    false
  rescue Encoding::ConverterNotFoundError
    true
  end
end
