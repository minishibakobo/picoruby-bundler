module Encoding
  def self.name_list = @name_list.dup

  def self.find(name)
    key = CRubyCoreConvert.string(name)
    lowered = key.downcase
    return UTF_8 if lowered == "locale"
    return default_external if lowered == "external" || lowered == "filesystem"
    return default_internal if lowered == "internal"
    i = 0
    while i < @list.size
      return @list[i] if @list[i].downcase == lowered
      i += 1
    end
    names = @aliases.keys
    i = 0
    while i < names.size
      return @aliases[names[i]] if names[i].downcase == lowered
      i += 1
    end
    raise ArgumentError, "unknown encoding name - #{key}"
  end

  def self.compatible?(a, b)
    enc_a = a.respond_to?(:encoding) ? a.encoding : a
    enc_b = b.respond_to?(:encoding) ? b.encoding : b
    return enc_a if enc_a == enc_b
    return enc_a if b.is_a?(String) && b.ascii_only? && enc_a.ascii_compatible?
    return enc_b if a.is_a?(String) && a.ascii_only? && enc_b.ascii_compatible?
    nil
  end
end

class Encoding::Name
  include Encoding

  def inspect
    shown = self == Encoding::BINARY ? "BINARY (ASCII-8BIT)" : name
    "#<Encoding:#{shown}#{" (dummy)" if dummy?}>"
  end

  def dummy? = Encoding.instance_variable_get(:@dummies).include?(self)

  def ascii_compatible? = !Encoding.instance_variable_get(:@ascii_incompatibles).include?(self)
end
