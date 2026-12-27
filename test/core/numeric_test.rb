require_relative "check"

RATIONALS = ["1/3", " -1_000.5e-1/2x", ".5", "5.", "1/3.5", "1/3e2", "1__0", "+ 1", "1/ 3", "1e", "1/-3", "abc", "", "0.75", "1e2", "-7", "1/3x", "\n2/4 \n", "1e-3"]
COMPLEXES = ["1+2i", "1", "i", "-i", "+2i", "3.5-1/2i", "1e2i", "1@2", "1+i", "2i+1", "1+2", "a", "1+2j", "", "1/2+3/4i", "-1.5-2.5i", " 3+4i ", "1_0i"]

RATIONALS.each do |text|
  observe("String#to_r #{text.inspect}") { text.to_r }
  observe("Kernel#Rational #{text.inspect}") { Rational(text) }
  observe("Kernel#Rational exception: #{text.inspect}") { Rational(text, exception: false) }
end
observe("String#to_r over zero") { "1/0".to_r }
COMPLEXES.each do |text|
  observe("String#to_c #{text.inspect}") { text.to_c }
  observe("Kernel#Complex #{text.inspect}") { Complex(text) }
end
[["1/2", "3"], [1.5, "2"], [nil], [Object.new.class], [1, 2.5], [1.5, 2], [Rational(1, 2), 3], [4, 2], ["1", nil], [1, 0]].each { |args| observe("Kernel#Rational #{args.inspect}") { Rational(*args) } }
[["1", "2"], [1, 2.0], [nil], [:a], [Complex(1, 2)], [Complex(1, 2), 3], [1.5], ["1", nil]].each { |args| observe("Kernel#Complex #{args.inspect}") { Complex(*args) } }

[7, -7, 0, 2.6, -2.6, Rational(7, 3), Rational(-7, 3)].each do |value|
  %i[real imaginary imag real? abs2 arg angle phase rectangular rect polar conj conjugate numerator denominator magnitude rationalize to_int].each do |name|
    observe("Numeric##{name} of #{value.class} #{value}") { value.public_send(name) }
  end
  [2, -2, *(Integer === value ? [] : [0.25, Rational(1, 3)])].each do |other|
    %i[quo div modulo % divmod remainder coerce].each { |name| observe("Numeric##{name} of #{value.class} #{value} and #{other}") { value.public_send(name, other) } }
  end
end
[3.14, 0.1, 0.333, 1e20, 1.0e-5, -0.3].each do |value|
  observe("Float#rationalize #{value}") { [value.rationalize, value.rationalize(Rational(1, 100)), value.rationalize(0.01)] }
  observe("Float#next_float #{value}") { value.next_float }
  observe("Float#prev_float #{value}") { value.prev_float }
end
observe("Float#next_float at the edges") { [0.0.next_float, 0.0.prev_float, Float::MAX.next_float, Float::INFINITY.prev_float, Float::INFINITY.next_float, -Float::INFINITY.next_float] }
observe("Rational#rationalize") { Rational(311, 100).rationalize(Rational(1, 10)) }
observe("Rational#coerce of a String") { Rational(1, 2).coerce("a") }
observe("NilClass#rationalize") { nil.rationalize }

observe("Integer#[]") { [0b1011[0], 0b1011[2], -1[100], 5[-1], 0b110110[1, 3], 0b110110[1..3], 0b110110[1...3], 0b110110[2..]] }
class BitPosition
  def to_int = 2
end
[0, 5, -8, 2**70].each do |number|
  observe("Integer#[] of #{number} with one position") { [0, 1, -1, 69, 1.9, 2**65, nil, "a", BitPosition.new].map { |position| number[position] rescue [$!.class, $!.message] } }
  observe("Integer#[] of #{number} with a position and a length") { [[0, 2], [4, 4], [-1, 2], [1, 0], [1, -1], [0, nil], [0, 1.5], [nil, 1], [BitPosition.new, BitPosition.new]].map { |arguments| number[*arguments] rescue [$!.class, $!.message] } }
  observe("Integer#[] of #{number} with a range") { [0..2, 4...7, 2.., -2.., ..3, ...4, ..-1, 3..1, 3...3, -1..1, nil..nil, 1.5..3].map { |range| number[range] rescue [$!.class, $!.message] } }
end
observe("Integer#[] with a wrong number of arguments") { [(5.[]() rescue $!.message), (5[1, 2, 3] rescue $!.message)] }
observe("Integer#pred") { [1.pred, 0.pred] }
observe("Integer#ord") { 65.ord }
observe("Integer#gcdlcm") { 12.gcdlcm(18) }
%i[numerator denominator magnitude rationalize].each { |name| observe("Integer##{name}") { -7.public_send(name) } }
%i[numerator denominator].each { |name| observe("Float##{name}") { [0.75.public_send(name), Float::INFINITY.public_send(name)] } }
observe("Rational#magnitude") { Rational(-1, 2).magnitude }

observe("Integer.try_convert") { [Integer.try_convert(3), Integer.try_convert(3.7), Integer.try_convert("3"), Integer.try_convert(nil)] }
%i[numerator denominator].each { |name| observe("Complex##{name}") { Complex(Rational(1, 2), Rational(2, 3)).public_send(name) } }
observe("Complex#rationalize") { [Complex(3, 0).rationalize, Complex(1.5, 0).rationalize] }
observe("Complex#rationalize of an imaginary number") { Complex(3, 1).rationalize }
observe("Complex#coerce") { [Complex(1, 2).coerce(3), Complex(1, 2).coerce(Complex(3, 4))] }

class NumericTestMeters < Numeric
  attr_reader :value

  def initialize(value)
    @value = value
  end

  def to_f = value.to_f
  def to_i = value.to_i
  def to_r = value.to_r
  def /(other) = NumericTestMeters.new(value / other)
  def *(other) = NumericTestMeters.new(value * other)
  def -(other) = NumericTestMeters.new(value - (NumericTestMeters === other ? other.value : other))
  def <=>(other) = value <=> (NumericTestMeters === other ? other.value : other)
  def floor(*digits) = value.floor(*digits)
  def abs = NumericTestMeters.new(value.abs)
  def coerce(other) = [NumericTestMeters.new(other), self]
  def inspect = "#{value}m"
end
%i[floor ceil round truncate].each { |name| observe("Numeric##{name}") { NumericTestMeters.new(7.4).public_send(name) } }
observe("Numeric of a subclass") do
  meters = NumericTestMeters.new(7.5)
  [meters.real?, meters.div(2), meters.to_int, meters.ceil, meters.round, meters.truncate, meters.numerator, meters.imaginary]
end

class ToI; def to_i = 5; end
class ToInt; def to_int = 6; end
class ToIOfString; def to_i = "x"; end
class ToIntOfNil; def to_int = nil; def to_i = 7; end
class ToStr; def to_str = "12"; end
class ToF; def to_f = 1.5; end
[ToI, ToInt, ToIOfString, ToIntOfNil, ToStr, ToF, Object].each do |type|
  observe("Kernel#Integer of #{type}") { Integer(type.new) }
  observe("Kernel#Integer of #{type} without an exception") { Integer(type.new, exception: false) }
  observe("Kernel#Float of #{type}") { Float(type.new) }
  observe("Kernel#Float of #{type} without an exception") { Float(type.new, exception: false) }
end
[nil, true, [], :a, "", "x", "1_000", "0x1f", " 12 ", "1.25", 1.75, 2**70, 1.0 / 0, 0.0 / 0, 3r, "1__0"].each do |value|
  observe("Kernel#Integer of #{value.inspect}") { Integer(value) }
  observe("Kernel#Float of #{value.inspect}") { Float(value) }
end
observe("Kernel#Integer with a base") { [Integer("ff", 16), Integer("0b11", 2), Integer(ToStr.new, 8)] }
observe("Kernel#Integer with a base out of the digits") { Integer("9", 8) }
observe("Kernel#Integer with a base for a number") { Integer(3, 2) }

check_finish
