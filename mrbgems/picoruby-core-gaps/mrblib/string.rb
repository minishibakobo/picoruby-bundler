class String
  alias __append_string <<

  def concat(*strings)
    strings = strings.map { it.equal?(self) ? dup : it } if strings.size > 1
    strings.each { __append_string(it) }
    self
  end
end
