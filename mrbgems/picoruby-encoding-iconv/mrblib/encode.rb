module Encoding
  BY_NAME = {}
  NAMES.each { |name, all| all.each { |one| BY_NAME[one.upcase] = name } }
  OWN = ["UTF-8", "ASCII-8BIT", "US-ASCII"].freeze

  def self.list
    NAMES.keys.map { |name| Name.new(name).freeze }
  end

  def self.name_list
    NAMES.values.flatten
  end

  class << self
    alias __find_own find

    def find(name)
      full = BY_NAME[name.to_s.upcase]
      return __find_own(name) if full.nil? || OWN.include?(full)

      Name.new(full).freeze
    end
  end

  def self.__full(name)
    name = name.to_str
    BY_NAME[name.upcase] || name
  end

  def self.__foreign?(name)
    name && !OWN.include?(name)
  end

  def self.__convert(text, to, from, options)
    missing = options[:undef] == :replace || options[:fallback] || options[:xml]
    broken = options[:invalid] == :replace
    unicode = to.start_with?("UTF-")
    mark = options[:replace] || (unicode ? "\u{FFFD}" : "?")
    at = 0
    out = "".b
    text = text.b
    while true
      part, used, left = __iconv(text.byteslice(at, text.bytesize - at), to, from)
      raise ConverterNotFoundError, "code converter not found (#{from} to #{to})" if part.nil?

      out << part
      at += used
      break if left.nil?

      size = from == "UTF-8" ? __size(text, at) : left
      bytes = text.byteslice(at, size)
      if from == "UTF-8" && bytes.dup.force_encoding("UTF-8").valid_encoding?
        char = bytes.force_encoding("UTF-8")
        fallback = options[:fallback]
        given = if options[:xml]
                  "&#x#{char.unpack("U")[0].to_s(16).upcase};"
                elsif fallback
                  fallback.respond_to?(:call) ? fallback.call(char) : fallback[char]
                elsif missing
                  mark
                end
        raise UndefinedConversionError, "U+#{char.unpack("U")[0].to_s(16).upcase.rjust(4, "0")} from UTF-8 to #{to}" if given.nil?
      else
        given = broken ? mark : nil
        raise InvalidByteSequenceError, "#{bytes.inspect} on #{from}" if given.nil?
      end
      out << __iconv(given.b, to, "UTF-8")[0]
      at += size
    end
    out
  end

  def self.__size(text, at)
    first = text.getbyte(at)
    want = first >= 0xf0 ? 4 : first >= 0xe0 ? 3 : first >= 0xc2 ? 2 : 1
    size = 1
    size += 1 while size < want && (byte = text.getbyte(at + size)) && byte & 0xc0 == 0x80
    size
  end
end

class String
  alias __encode_own encode
  alias __encode_own! encode!

  def encode(to = nil, from = nil, **options)
    target = to && Encoding.__full(to)
    source = from && Encoding.__full(from)
    return __encode_plain(to, from, options) unless Encoding.__foreign?(target) || Encoding.__foreign?(source)

    target ||= Encoding.default_internal || source
    source ||= encoding.to_s
    text = self
    if Encoding.__foreign?(source)
      text = Encoding.__convert(text, "UTF-8", source, options).force_encoding("UTF-8")
      return text if target == "UTF-8"
      source = "UTF-8"
    elsif source != "UTF-8"
      text = text.__encode_own("UTF-8", source, **options)
    end
    return text.__encode_own(target, "UTF-8", **options) unless Encoding.__foreign?(target)

    text = text.__encode_own("UTF-8", "UTF-8", xml: options[:xml]) if options[:xml]
    Encoding.__convert(text, target, "UTF-8", options)
  end

  def encode!(to = nil, from = nil, **options)
    return __encode_plain!(to, from, options) unless Encoding.__foreign?(to && Encoding.__full(to)) || Encoding.__foreign?(from && Encoding.__full(from))

    text = encode(to, from, **options)
    replace(text)
    force_encoding(text.encoding)
  end

  def __encode_plain(to, from, options)
    return from ? __encode_own(to, from, **options) : __encode_own(to, **options) if to

    __encode_own(**options)
  end

  def __encode_plain!(to, from, options)
    return from ? __encode_own!(to, from, **options) : __encode_own!(to, **options) if to

    __encode_own!(**options)
  end
end
