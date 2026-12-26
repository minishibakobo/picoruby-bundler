module CRubyCoreTranscoder
  module_function

  def plain(name) = Encoding::Name === name ? name.name : name

  def legacy?(name) = !["UTF-8", "ASCII-8BIT", "US-ASCII"].include?(name)

  def canonical(name)
    Encoding.find(name)
  rescue ArgumentError
    nil
  end

  def iconv_name(name) = ICONV_NAMES[name] || (name == "Windows-31J" ? "CP932" : name.sub(/\A(IBM|Windows-)(?=\d)/, "CP").upcase)

  def missing(from, to) = raise(Encoding::ConverterNotFoundError, "code converter not found (#{from} to #{to})")

  def convert(string, from, to, options)
    source = canonical(from)
    target = canonical(to)
    missing(from, to) if source.nil? || target.nil?
    if string.b.ascii_only? && source.ascii_compatible? && target.ascii_compatible? && (options.keys & [*NEWLINES, :xml]).empty?
      return string.dup.force_encoding(target)
    end
    text = legacy?(source) ? decode(string.b, source, target, options) : string.__encode_text("UTF-8", source, **options.slice(:invalid, :undef, :replace))
    decorations = options.slice(*NEWLINES, :xml)
    text = text.__encode_text("UTF-8", "UTF-8", **decorations) unless decorations.empty?
    return encode(text, source, target, options) if legacy?(target)
    target == "UTF-8" ? text : text.__encode_text(target, "UTF-8", **options.except(*decorations.keys)).force_encoding(target)
  end

  def decode(bytes, name, target, options)
    case name
    when "UTF-16", "UTF-32"
      mark = {"UTF-16" => %w[UTF-16BE UTF-16LE], "UTF-32" => %w[UTF-32BE UTF-32LE]}[name].find { bytes.start_with?("\uFEFF".encode(it).b) }
      return decode(bytes.byteslice(name == "UTF-16" ? 2 : 4, bytes.bytesize), mark, target, options) if mark
      return "" if bytes.empty?
      raise error(Encoding::InvalidByteSequenceError, "#{bytes.byteslice(0, 2).inspect} on #{name}", name, "UTF-8", :@error_bytes, bytes.byteslice(0, 2)) unless options[:invalid] == :replace
      return decode(bytes, "#{name}BE", target, options)
    when "ISO-2022-JP"
      return decode(Japanese.from_iso2022(bytes), "Shift_JIS", target, options)
    when "CP50220", "CP50221"
      return decode(Japanese.from_iso2022(bytes), "Windows-31J", target, options)
    when "CP51932"
      return decode(Japanese.from_euc(bytes), "Windows-31J", target, options)
    end
    replacement = options[:replace]&.encode("UTF-8") || "\uFFFD"
    result = Encoding.__iconv(bytes, "UTF-8", iconv_name(name)) do |offset, incomplete|
      character = name == "GB18030" && gb18030_character(bytes.byteslice(offset, 4))
      next [character, 4, true] if character
      size = character_size(bytes, offset, name)
      if size.nil? || incomplete
        size = incomplete ? bytes.bytesize - offset : [WIDTHS[name] || 1, bytes.bytesize - offset].min
        invalid(bytes, offset, size, incomplete, name, options)
        [replacement, size, true]
      else
        [undefined(bytes.byteslice(offset, size), name, target, options) || replacement, size, true]
      end
    end
    missing(name, "UTF-8") if result.nil?
    result.force_encoding("UTF-8")
    CHARACTERS.key?(name) ? result.tr(*CHARACTERS[name].reverse) : result
  end

  def encode(text, source, name, options)
    text = text.__encode_text("UTF-8", "UTF-8", invalid: :replace, replace: options[:replace] || "?") if options[:invalid] == :replace
    text.__encode_text("US-ASCII", "UTF-8", undef: :replace) unless text.__valid_text?
    case name
    when "UTF-16", "UTF-32"
      return encode("\uFEFF#{text}", source, "#{name}BE", options).force_encoding(name)
    when "CP50220"
      text = Japanese.widened(text)
      return Japanese.to_iso2022(encode(text, source, "Windows-31J", options)).force_encoding(name)
    when "CP50221"
      return Japanese.to_iso2022(encode(text, source, "Windows-31J", options)).force_encoding(name)
    when "CP51932"
      return Japanese.to_euc(encode(text, source, "Windows-31J", options)).force_encoding(name)
    end
    replaced = CHARACTERS.key?(name) ? text.tr(*CHARACTERS[name]) : text
    result = Encoding.__iconv(replaced, iconv_name(name), "UTF-8") do |offset, _|
      character = replaced.byteslice(offset, 4)[0]
      next [gb18030_bytes(character.ord), character.bytesize, true] if name == "GB18030" && character.ord > 0xffff
      [unencodable(character, source, name, options), character.bytesize, false]
    end
    missing("UTF-8", name) if result.nil?
    result.force_encoding(name)
  end

  def gb18030_bytes(code)
    code, fourth = (code - 0x10000).divmod(10)
    code, third = code.divmod(126)
    first, second = code.divmod(10)
    [0x90 + first, 0x30 + second, 0x81 + third, 0x30 + fourth].pack("C*")
  end

  def gb18030_character(bytes)
    first, second, third, fourth = bytes.unpack("C*")
    return unless fourth && first.between?(0x90, 0xe3) && second.between?(0x30, 0x39) && third.between?(0x81, 0xfe) && fourth.between?(0x30, 0x39)
    code = 0x10000 + (((first - 0x90) * 10 + second - 0x30) * 126 + third - 0x81) * 10 + fourth - 0x30
    [code].pack("U") if code <= 0x10ffff
  end

  def character_size(bytes, offset, name)
    return nil if WIDTHS.key?(name) || name.start_with?("ISO-2022")
    return 1 unless LEADS.key?(name)
    lead, trail, third = bytes.byteslice(offset, 3).unpack("C*")
    return nil unless LEADS[name].any? { it.include?(lead) }
    return nil unless trail && trail >= (EUC.include?(name) ? 0xa1 : 0x40) && trail != 0x7f && trail <= (name.match?(/JIS|31J/) ? 0xfc : 0xfe)
    return 2 unless lead == 0x8f && EUC.include?(name)
    third.to_i >= 0xa1 ? 3 : nil
  end

  def invalid(bytes, offset, size, incomplete, name, options)
    return if options[:invalid] == :replace
    wrong = bytes.byteslice(offset, size)
    following = bytes.byteslice(offset + size, WIDTHS[name] || 1).to_s
    message = if incomplete then "incomplete #{wrong.inspect} on #{name}"
    elsif (LEADS.key?(name) && LEADS[name].any? { it.include?(wrong.getbyte(0)) } || name.start_with?("UTF-16")) && !following.empty? then "#{wrong.inspect} followed by #{following.inspect} on #{name}"
    else "#{wrong.inspect} on #{name}"
    end
    raise error(Encoding::InvalidByteSequenceError, message, name, "UTF-8", :@error_bytes, wrong)
  end

  def undefined(bytes, name, target, options)
    return if options[:undef] == :replace
    way = target == "UTF-8" ? "from #{name} to UTF-8" : "to UTF-8 in conversion from #{name} to UTF-8 to #{target}"
    way = "to UTF-8 in conversion from #{name} to UTF-8" if target == "UTF-8" && !LEADS.key?(name)
    raise error(Encoding::UndefinedConversionError, "#{bytes.inspect} #{way}", name, "UTF-8", :@error_char, bytes)
  end

  def unencodable(character, source, name, options)
    code = character.ord.to_s(16).upcase
    return "&#x#{code};" if options[:xml]
    return options[:replace] || "?" if options[:undef] == :replace
    if (fallback = options[:fallback])
      found = fallback.respond_to?(:call) ? fallback.call(character) : fallback[character]
      return found.encode("UTF-8") if found
    end
    way = legacy?(source) ? "to #{name} in conversion from #{source} to UTF-8 to #{name}" : "from UTF-8 to #{name}"
    raise error(Encoding::UndefinedConversionError, "U+#{code.rjust(4, "0")} #{way}", "UTF-8", name, :@error_char, character)
  end

  def error(type, message, source, target, variable, value)
    type.new(message).tap do |error|
      error.instance_variable_set(variable, value)
      error.instance_variable_set(:@source_encoding_name, CRubyCoreTranscoder.plain(source))
      error.instance_variable_set(:@destination_encoding_name, CRubyCoreTranscoder.plain(target))
    end
  end
end
