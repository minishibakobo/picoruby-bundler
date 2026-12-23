module CRubyCoreSyntaxError
  PLAIN = 1

  def self.of(source, path)
    options = [path.bytesize, path, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0].pack("La*lLC7L")
    level, output = PrismNative.parse_errors_format(source, options, PLAIN)
    return if level == -1
    encoding, _, message = output.b.partition("\0")
    message.force_encoding(encoding)
    return ArgumentError.new(message) unless level == 0
    SyntaxError.new(message).tap { |error| error.instance_variable_set(:@path, path) }
  end

  def compile(source, filename: nil, **)
    return true if super
    error = CRubyCoreSyntaxError.of(source, filename.to_s) and raise error
    false
  end
end

Sandbox.prepend(CRubyCoreSyntaxError)
