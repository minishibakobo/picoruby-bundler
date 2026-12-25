class String
  alias __initialize_text initialize

  def initialize(text = (empty = true; ""), encoding: nil, capacity: nil)
    __initialize_text(text)
    encoding ||= Encoding::BINARY if empty
    force_encoding(encoding) if encoding
  end

  def self.try_convert(object)
    return object if String === object
    CRubyCoreConvert.string(object) if object.respond_to?(:to_str)
  end

  alias __append_string <<
  alias __append_bytes append_as_bytes

  def concat(*strings)
    strings = strings.map { it.equal?(self) ? dup : it } if strings.size > 1
    strings.each { __append_string(it) }
    self
  end

  def append_as_bytes(*parts)
    parts.each { __append_bytes(it) }
    self
  end
end
