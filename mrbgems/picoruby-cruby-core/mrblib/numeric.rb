module CRubyCoreNumeric
  def self.integer(value, base)
    case value
    when nil then raise TypeError, "can't convert nil into Integer"
    when Float
      raise FloatDomainError, value.to_s unless value.finite?
    when Integer, String then nil
    else
      converted = value.to_int if value.respond_to?(:to_int)
      return converted if Integer === converted
      return integer(value.to_str, base) if value.respond_to?(:to_str)
      raise TypeError, "can't convert #{value.class} into Integer" unless value.respond_to?(:to_i)
      converted = value.to_i
      return converted if Integer === converted
      raise TypeError, "can't convert #{value.class} into Integer (#{value.class}#to_i gives #{converted.class})"
    end
    __parse_integer(value, *base)
  end
end

module Kernel
  alias __parse_integer Integer

  def Integer(value, base = nil, exception: true)
    CRubyCoreNumeric.integer(value, base)
  rescue ArgumentError, TypeError, FloatDomainError
    raise if exception
  end

  module_function :Integer
end

class Integer
  def ord = self
end

class Complex
  I = Complex(0, 1)
end
