require_relative "case"

Case.same("another name that PicoRuby gave to one of its methods still leads to it", <<~RUBY)
  five = ->(x) { x == 5 }
  p five === 5, five === 6
  case 5 when String, -> it { Integer === it && it < 9 } then p :taken end
  p Proc.new { |x| x }.===(7)
RUBY
