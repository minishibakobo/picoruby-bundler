module CRubyCoreNumeric
  DIGITS = /\d+(?:_\d+)*/
  UNSIGNED = /(?:#{DIGITS}(?:\.#{DIGITS})?|\.#{DIGITS})(?:[eE][-+]?#{DIGITS})?/
  RATIO = %r{#{UNSIGNED}(?:/#{UNSIGNED})?}
  RATIONAL = /\A\s*([-+]?)(#{UNSIGNED})(?:\/(#{UNSIGNED}))?/
  POLAR = /\A\s*([-+]?#{RATIO})@([-+]?#{RATIO})/
  IMAGINARY = /\A\s*([-+]?(?:#{RATIO})?)[ijIJ]/
  RECTANGULAR = /\A\s*([-+]?#{RATIO})(?:([-+](?:#{RATIO})?)[ijIJ])?/

  def self.exact(text)
    mantissa, exponent = text.delete("_").downcase.split("e")
    whole, fraction = mantissa.split(".")
    scale = exponent.to_i - fraction.to_s.size
    value = "#{whole}#{fraction}".to_i
    scale < 0 ? Rational(value, 10**-scale) : Rational(value * 10**scale, 1)
  end

  def self.rational(text)
    match = RATIONAL.match(text) or return [Rational(0, 1), text]
    value = exact(match[2])
    value = Rational(value, exact(match[3])) if match[3]
    [match[1] == "-" ? -value : value, match.post_match]
  end

  def self.real(text)
    return "#{text}1".to_i if ["", "+", "-"].include?(text)
    return rational(text).first if text.include?("/")
    text.match?(/[.eE]/) ? text.delete("_").sub(/\A([-+]?)\./, "\\10.").to_f : text.to_i
  end

  def self.complex(text)
    if (match = POLAR.match(text))
      [Complex.polar(real(match[1]), real(match[2])), match.post_match]
    elsif (match = IMAGINARY.match(text))
      [Complex(0, real(match[1])), match.post_match]
    elsif (match = RECTANGULAR.match(text))
      [Complex(real(match[1]), match[2] ? real(match[2]) : 0), match.post_match]
    else
      [Complex(0, 0), text]
    end
  end

  def self.strict(text)
    value, rest = yield text
    raise ArgumentError, "invalid value for convert(): #{text.inspect}" if rest.equal?(text) || rest.match?(/\A\.?\s*\z/) == false
    value
  end

  def self.convert(target, value)
    case value
    when String then strict(value) { target == Rational ? rational(it) : complex(it) }
    when Numeric then value
    else raise TypeError, "can't convert #{value.nil? ? "nil" : value.class} into #{target}"
    end
  end

  def self.simplest(low, high)
    floor = low.floor
    return Rational(floor, 1) if floor == low
    return Rational(floor + 1, 1) if floor < high.floor
    floor + 1 / simplest(1 / (high - floor), 1 / (low - floor))
  end

  def self.rationalize(value, epsilon)
    return -rationalize(-value, epsilon) if value < 0
    low = value - epsilon.abs
    high = value + epsilon.abs
    low == high ? value : simplest(low, high)
  end

  def self.adjacent(float, direction)
    return float if float.nan? || float == direction * Float::INFINITY
    return direction * Float::MIN * Float::EPSILON if float == 0
    bits = [float].pack("G").unpack1("Q>") + (float > 0 ? direction : -direction)
    [bits].pack("Q>").unpack1("G")
  end
end

module CRubyCoreNumeric
  def self.parse(type, text)
    yield
  rescue ArgumentError => error
    raise error unless error.message.start_with?("invalid string for ")
    raise ArgumentError, "invalid value for #{type}(): #{text.inspect}"
  end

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
      raise TypeError, "can't convert #{CRubyCoreConvert.type_name(value)} into Integer" unless value.respond_to?(:to_i)
      converted = value.to_i
      return converted if Integer === converted
      raise TypeError, "can't convert #{value.class} into Integer (#{value.class}#to_i gives #{converted.class})"
    end
    parse(Integer, value) { __parse_integer(value, *base) }
  end

  def self.float(value)
    return parse(Float, value) { __parse_float(value) } if String === value || Numeric === value
    raise TypeError, "can't convert #{CRubyCoreConvert.type_name(value)} into Float" if value.nil? || !value.respond_to?(:to_f)
    value.to_f
  end
end

module Kernel
  alias __parse_integer Integer
  alias __parse_float Float
  alias __rational_of_numbers Rational
  alias __complex_of_numbers Complex

  def Integer(value, base = nil, exception: true)
    CRubyCoreNumeric.integer(value, base)
  rescue ArgumentError, TypeError, FloatDomainError
    raise if exception
  end

  def Float(value, exception: true)
    CRubyCoreNumeric.float(value)
  rescue ArgumentError, TypeError
    raise if exception
  end

  def Rational(numerator, denominator = 1, exception: true)
    numerator = CRubyCoreNumeric.convert(Rational, numerator)
    denominator = CRubyCoreNumeric.convert(Rational, denominator)
    return numerator if Rational === numerator && denominator == 1
    raise ZeroDivisionError, "divided by 0" if denominator == 0
    return __rational_of_numbers(numerator, denominator) if Integer === numerator && Integer === denominator
    numerator.to_r / denominator.to_r
  rescue ArgumentError, TypeError, ZeroDivisionError
    raise if exception
  end

  def Complex(real, imaginary = (real_only = true; 0), exception: true)
    real = CRubyCoreNumeric.convert(Complex, real)
    return Complex === real ? real : __complex_of_numbers(real, 0) if real_only
    imaginary = CRubyCoreNumeric.convert(Complex, imaginary)
    return __complex_of_numbers(real, imaginary) unless Complex === real || Complex === imaginary
    real + imaginary * __complex_of_numbers(0, 1)
  rescue ArgumentError, TypeError
    raise if exception
  end

  module_function :Integer, :Float, :Rational, :Complex
end

class Numeric
  def real = self
  def imaginary = 0
  def real? = true
  def abs2 = self * self
  def arg = (respond_to?(:nan?) && nan?) ? self : (negative? ? Math::PI : 0)
  def rectangular = [self, 0]
  def polar = [abs, arg]
  def conj = self
  def numerator = to_r.numerator
  def denominator = to_r.denominator
  def magnitude = abs
  def quo(other) = Float === other ? fdiv(other) : to_r / other
  def to_int = to_i
  def modulo(other) = self - other * div(other)
  def divmod(other) = [div(other), self % other]
  def floor(*digits) = to_f.floor(*digits)
  def ceil(*digits) = to_f.ceil(*digits)
  def round(*digits) = to_f.round(*digits)
  def truncate(*digits) = to_f.truncate(*digits)

  def div(other)
    raise ZeroDivisionError, "divided by 0" if other == 0
    (self / other).floor
  end

  def remainder(other)
    rest = self % other
    rest != 0 && ((self < 0 && other > 0) || (self > 0 && other < 0)) ? rest - other : rest
  end

  def coerce(other) = other.instance_of?(self.class) ? [other, self] : [Float(other), Float(self)]

  alias imag imaginary
  alias angle arg
  alias phase arg
  alias rect rectangular
  alias conjugate conj
  alias % modulo
end

class Integer
  def self.try_convert(value)
    return value if Integer === value
    return nil unless value.respond_to?(:to_int)
    converted = value.to_int
    return converted if converted.nil? || Integer === converted
    raise TypeError, "can't convert #{value.class} into Integer (#{value.class}#to_int gives #{converted.class})"
  end

  def [](position, length = (single = true))
    return (self >> CRubyCoreConvert.integer(position)) & __bit_mask(CRubyCoreConvert.integer(length)) unless single
    return __bits_in(position) if Range === position
    position = CRubyCoreConvert.integer(position)
    position < 0 ? 0 : (self >> position) & 1
  end

  private def __bit_mask(length) = (1 << length) - 1

  private def __bits_in(range)
    first, last = range.begin, range.end
    if first.nil?
      raise ArgumentError, "comparison of NilClass with 0 failed: unable to compare with zero" if last.nil?
      return 0 if last < 0 || self & __bit_mask(range.exclude_end? ? last : last + 1) == 0
      raise ArgumentError, "The beginless range for Integer#[] results in infinity"
    end
    return self >> first if last.nil? || last < first
    return self[first, last - first + (range.exclude_end? ? 0 : 1)] if first < last
    range.exclude_end? ? 0 : self[first]
  end

  def numerator = self
  def denominator = 1
  def magnitude = abs
  def ord = self
  def pred = self - 1
  def gcdlcm(other) = [gcd(other), lcm(other)]
  def rationalize(_epsilon = nil) = Rational(self, 1)
end

class Float
  def next_float = CRubyCoreNumeric.adjacent(self, 1)
  def prev_float = CRubyCoreNumeric.adjacent(self, -1)
  def numerator = finite? ? to_r.numerator : self
  def denominator = finite? ? to_r.denominator : 1
  def rationalize(epsilon = nil)
    return CRubyCoreNumeric.rationalize(to_r, epsilon.to_r) if epsilon
    return Rational(to_i, 1) if self == to_i
    fraction, exponent = Math.frexp(self)
    mantissa = Math.ldexp(fraction, MANT_DIG).to_i
    unit = Rational(2)**(exponent - MANT_DIG - 1)
    CRubyCoreNumeric.rationalize(mantissa * 2 * unit, unit)
  end
end

class Rational
  def modulo(other) = Float === other ? to_f % other : super
  def magnitude = abs
  def rationalize(epsilon = nil) = epsilon ? CRubyCoreNumeric.rationalize(self, epsilon.to_r) : self

  def coerce(other)
    case other
    when Integer then [Rational(other, 1), self]
    when Float then [other, to_f]
    when Rational then [other, self]
    else raise TypeError, "#{other.class} can't be coerced into Rational"
    end
  end

  alias % modulo
end

class Complex
  def numerator = Complex((real * denominator).to_i, (imaginary * denominator).to_i)
  def denominator = real.denominator.lcm(imaginary.denominator)

  def rationalize(epsilon = nil)
    raise RangeError, "can't convert #{self} into Rational" unless Integer === imaginary && imaginary == 0
    real.rationalize(*epsilon)
  end

  def coerce(other)
    return [other, self] if Complex === other
    return [Complex(other, 0), self] if Numeric === other
    raise TypeError, "#{other.class} can't be coerced into Complex"
  end
end

class NilClass
  def rationalize(_epsilon = nil) = Rational(0, 1)
end

class String
  def to_r = CRubyCoreNumeric.rational(self).first
  def to_c = CRubyCoreNumeric.complex(self).first
end

class Complex
  I = Complex(0, 1)

  def dup = self

  def clone(freeze: true)
    raise ArgumentError, "can't unfreeze Complex" if freeze == false
    self
  end
end
