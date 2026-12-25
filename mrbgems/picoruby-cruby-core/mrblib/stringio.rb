class StringIO
  alias __read_unmarked read
  alias __set_encoding set_encoding
  alias __initialize_text initialize
  alias __unmarked_line __line
  alias __unmarked_getc getc
  alias __external_encoding external_encoding

  def initialize(*args, mode: nil, **) = __initialize_text(*(args.size == 1 && mode ? [args[0], mode] : args))

  def read(length = nil, outbuf = nil)
    result = outbuf ? __read_unmarked(length, outbuf) : __read_unmarked(length)
    return result&.force_encoding(Encoding::BINARY) if length
    __marked(result)
  end

  def getc = __marked(__unmarked_getc)

  def __line(...) = __marked(__unmarked_line(...))

  private def __marked(text)
    encoding = @__encoding || string&.encoding
    text.nil? || encoding.nil? || encoding == Encoding::UTF_8 ? text : text.force_encoding(encoding)
  end

  def set_encoding(...)
    __set_encoding(...)
    @__encoding = __external_encoding
    string.force_encoding(@__encoding) unless string.nil? || string.frozen?
    self
  end

  def external_encoding = @__encoding || string&.encoding
end
