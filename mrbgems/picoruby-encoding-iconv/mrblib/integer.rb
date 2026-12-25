class Integer
  alias __chr_of_text chr

  def chr(encoding = (default = true; nil))
    return __chr_of_text if default
    name = CRubyCoreTranscoder.canonical(encoding)
    return __chr_of_text(encoding) unless name && CRubyCoreTranscoder.legacy?(name)
    return [self].pack("U").encode(name) if name.start_with?("UTF-")
    raise RangeError, "#{self} out of char range" if negative? || self > 0xffff
    (self > 0xff ? [self].pack("n") : [self].pack("C")).force_encoding(name)
  end
end
