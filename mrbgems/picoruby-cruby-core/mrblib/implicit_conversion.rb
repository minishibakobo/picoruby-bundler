module CRubyCoreConvert
  def self.string(value) = String === value ? value : convert(value, String, :to_str)

  def self.hash(value) = Hash === value ? value : convert(value, Hash, :to_hash)

  def self.convert(value, type, method)
    raise TypeError, "no implicit conversion of #{value.class} into #{type}" unless value.respond_to?(method)
    converted = value.public_send(method)
    return converted if type === converted
    raise TypeError, "can't convert #{value.class} into #{type} (#{value.class}##{method} gives #{converted.class})"
  end
end
