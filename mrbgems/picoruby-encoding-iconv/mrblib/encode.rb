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

  def encode!(*encodings, **options) = replace(encode(*encodings, **options))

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
