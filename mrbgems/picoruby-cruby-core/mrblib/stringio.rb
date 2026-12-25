class StringIO
  alias __read_unmarked read
  alias __set_encoding set_encoding
  alias __external_encoding external_encoding

  def read(length = nil, outbuf = nil)
    result = outbuf ? __read_unmarked(length, outbuf) : __read_unmarked(length)
    return result&.force_encoding(Encoding::BINARY) if length
    @__encoding ? result.force_encoding(@__encoding) : result
  end

  def set_encoding(...)
    __set_encoding(...)
    @__encoding = __external_encoding
    string.force_encoding(@__encoding) unless string.nil? || string.frozen?
    self
  end

  def external_encoding = @__encoding || string&.encoding
end
