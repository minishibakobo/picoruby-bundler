require_relative "case"

Case.same("a number that C keeps as an object lives as long as the Array that it came from", <<~'RUBY')
  list = [-1e100, -1.0, -0.0, 0.0, 1e100, 1.0 / 0.0, 0.0 / 0.0]
  turned = ->(one) { one == 0 ? (1 / one < 0 ? -one : one) : (one.to_r if one.finite?) }
  60.times do
    list.each do |one|
      sprintf("%.20g", one)
      turned.(one)
      60.times { sprintf("%.300f", 0.1) * 4 }
    end
  end
  p list, list.map { |one| sprintf("%g", one) }
RUBY
