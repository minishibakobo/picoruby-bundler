require_relative "case"

Case.same("another name that PicoRuby gave to one of its methods still leads to it", <<~RUBY)
  five = ->(x) { x == 5 }
  p five === 5, five === 6
  case 5 when String, -> it { Integer === it && it < 9 } then p :taken end
  p Proc.new { |x| x }.===(7)
RUBY

Case.same("whether a constant is there is told as true and false", <<~RUBY)
  class Made; Inner = 1; end
  p Object.const_defined?(:Made), Object.const_defined?(:Lost), Made.const_defined?(:Inner), Made.const_defined?(:Made, false), Object.const_defined?("Made::Inner")
RUBY
