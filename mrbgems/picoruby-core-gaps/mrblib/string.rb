class String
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
