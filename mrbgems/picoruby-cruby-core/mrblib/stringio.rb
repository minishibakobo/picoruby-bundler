class StringIO
  alias __read_unmarked read

  def read(length = nil, outbuf = nil)
    result = outbuf ? __read_unmarked(length, outbuf) : __read_unmarked(length)
    length ? result&.force_encoding(Encoding::BINARY) : result
  end
end
