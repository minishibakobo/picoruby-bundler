require_relative "case"

Case.same("a block of C refuses no call for the values that it says to take", <<~RUBY)
  p 2.times.map { 5 }, 2.times.map { |a, b| [a, b] }
  p({ a: 1 }.each.map { |k, v| [k, v] })
  p({ a: 1 }.to_proc.lambda?, { a: 1 }.to_proc.call(:a))
  begin
    2.times.map(&-> { 1 })
  rescue ArgumentError => error
    p error.message
  end
  begin
    { a: 1 }.to_proc.call
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("Hash#map gives a lambda of two values what it gives on CRuby", <<~RUBY)
  begin
    p({ a: 1 }.map(&->(k, v) { [k, v] }))
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("a lambda of two values that a block of C is given to takes what it takes on CRuby", <<~RUBY)
  take = ->(a, b) { [a, b] }
  [-> { [[1, 2]].each(&take) }, -> { [[1, 2]].map(&take) }, -> { { a: 1 }.each(&take) }, -> { { a: 1 }.any?(&take) }, -> { [[1, 2]].each_entry.map(&take) }].each do |call|
    p call.call
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("a block that C made tells how many values it takes", <<~RUBY)
  p({ a: 1 }.to_proc.arity, { a: 1 }.to_proc.parameters.size, :upcase.to_proc.arity, 1.method(:+).to_proc.arity)
RUBY
