module CRubyCoreTranscodedIO
  def self.attach(io)
    external = io.instance_variable_get(:@__external)
    return if external.nil? || !CRubyCoreTranscoder.legacy?(external)
    io.extend(self) unless self === io
  end

  def read(*args)
    length, buffer = args
    return super unless length.nil?
    text = __transcoded(super().to_s)
    buffer ? buffer.replace(text) : text
  end

  def getc
    unit = CRubyCoreTranscoder::WIDTHS[@__external] || 1
    bytes = "".b
    while bytes.bytesize < 4
      unit.times { (byte = getbyte) && bytes << byte.chr }
      return nil if bytes.empty?
      text = bytes.dup.force_encoding(@__external)
      return __transcoded(text) if bytes.bytesize % unit != 0 || eof? || text.valid_encoding?
    end
    __transcoded(bytes)
  end

  def readchar = getc || raise(EOFError, "end of file reached")

  def each_char
    return enum_for(:each_char) unless block_given?
    while (character = getc)
      yield character
    end
    self
  end

  def ungetc(character)
    character = character.chr(Encoding::UTF_8) if Integer === character
    character.encode(@__external).bytes.reverse_each { ungetbyte(it) }
    nil
  end

  def __gets_native(separator = "\n")
    return __transcoded(super(separator && separator.encode(@__external).b)) if @__internal.nil? || @__external.ascii_compatible? || @__external.dummy?
    line = "".encode(@__internal)
    while (character = getc)
      line << character
      break if separator && line.end_with?(separator)
    end
    line.empty? ? nil : line
  end

  def write(*objects)
    super(*objects.map { __external_text(it.to_s) })
  end

  def <<(object)
    write(object)
    self
  end

  def print(*objects)
    write(*(objects.empty? ? [$_] : objects))
    nil
  end

  def puts(*objects)
    write(CRubyCoreCoio.lines(objects))
    nil
  end

  private

  def __transcoded(text)
    return text if text.nil?
    text = text.dup.force_encoding(@__external)
    @__internal ? text.encode(@__internal) : text
  end

  def __external_text(text)
    return text.b if text.encoding == @__external
    text.encode(@__external).b
  end
end
