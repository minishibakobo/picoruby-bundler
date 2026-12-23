module CRubyCoreConvert
  def self.type_name(value) = value.nil? || true.equal?(value) || false.equal?(value) ? value.inspect : value.class

  def self.string(value) = String === value ? value : convert(value, String, :to_str)

  def self.integer(value) = Integer === value ? value : convert(value, Integer, :to_int)

  def self.hash(value) = Hash === value ? value : convert(value, Hash, :to_hash)

  def self.convert(value, type, method)
    raise TypeError, "no implicit conversion of #{type_name(value)} into #{type}" unless value.respond_to?(method)
    converted = value.public_send(method)
    return converted if type === converted
    raise TypeError, "can't convert #{value.class} to #{type} (#{value.class}##{method} gives #{converted.class})"
  end

  def self.long(value)
    raise TypeError, "no implicit conversion from nil to integer" if value.nil?
    if Float === value && !(value.finite? && value > -9223372036854775808.0 && value < 9223372036854775808.0)
      raise RangeError, "float #{format("%-.10g", value)} out of range of integer"
    end
    value = integer(value)
    raise RangeError, "bignum too big to convert into 'long'" unless value.between?(-9223372036854775808, 9223372036854775807)
    value
  end

  def self.int(value)
    value = long(value)
    raise RangeError, "integer #{value} too big to convert to 'int'" if value > 2147483647
    raise RangeError, "integer #{value} too small to convert to 'int'" if value < -2147483648
    value
  end
end
