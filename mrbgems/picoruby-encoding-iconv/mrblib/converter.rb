class Encoding::Converter
  attr_reader :source_encoding, :destination_encoding, :last_error, :replacement

  def self.search_convpath(source, destination, **)
    "".encode(destination, source, newline: :lf)
    pairs = [source, destination].map { Encoding.find(it) }
    return [pairs] if pairs.include?(Encoding::UTF_8)
    [[pairs[0], Encoding::UTF_8], [Encoding::UTF_8, pairs[1]]]
  end

  def initialize(source, destination, **options)
    self.class.search_convpath(source, destination)
    @source_encoding = Encoding.find(source)
    @destination_encoding = Encoding.find(destination)
    @options = options
    @replacement = options[:replace] || (@destination_encoding == Encoding::UTF_8 ? "\uFFFD" : "?")
    @kept = "".b
  end

  def replacement=(text)
    @replacement = @options[:replace] = text
  end

  def convert(string)
    bytes = @kept + string.b
    @kept = "".b
    bytes.encode(@destination_encoding, @source_encoding, **@options)
  rescue Encoding::InvalidByteSequenceError => error
    raise @last_error = error unless error.message.start_with?("incomplete")
    size = error.error_bytes.bytesize
    @kept = bytes.byteslice(bytes.bytesize - size, size)
    bytes.byteslice(0, bytes.bytesize - size).encode(@destination_encoding, @source_encoding, **@options)
  rescue Encoding::UndefinedConversionError => error
    raise @last_error = error
  end

  def finish = @kept.encode(@destination_encoding, @source_encoding, **@options)
end
