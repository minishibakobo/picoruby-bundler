module Encoding

  def self.list = @list.dup

  def self.aliases = @aliases.dup

  def self.name_list = @name_list.dup

  def self.default_external = @default_external || UTF_8

  def self.default_internal = @default_internal

  def self.default_external=(encoding)
    raise ArgumentError, "default external can not be nil" if encoding.nil?
    found = __encoding_from(encoding)
    raise ArgumentError, "default external can not be nil" if found.nil?
    @default_external = found
  end

  def self.default_internal=(encoding)
    @default_internal = encoding.nil? ? nil : __encoding_from(encoding)
  end

  def self.__encoding_from(value) = find(CRubyCoreConvert.string(value))

  private_class_method :__encoding_from

  def self.locale_charmap = UTF_8.name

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

  def names
    aliases = Encoding.aliases
    names = [name]
    keys = aliases.keys
    i = 0
    while i < keys.size
      names << keys[i] if aliases[keys[i]] == self
      i += 1
    end
    names
  end

  def dummy? = Encoding.instance_variable_get(:@dummies).include?(self)

  def ascii_compatible? = !Encoding.instance_variable_get(:@ascii_incompatibles).include?(self)
end
