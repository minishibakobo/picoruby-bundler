require_relative "case"

Case.same("a Hash gives its key and its value apart to a lambda of two and to a block of C that says so", <<~'RUBY')
  kept = { a: 1, b: 2 }
  take = ->(key, value) { [key, value] }
  p kept.map(&take), kept.find(&->(key, value) { value == 2 })
  p kept.map { |one| one }, kept.map { |key, value| [value, key] }, kept.map { |*all| all }, kept.map(&:first), kept.find { |key, value| value == 2 }
  held = Struct.new(:inner) { include Enumerable; def each(&) = inner.each(&) }.new(kept)
  p kept.each.map(&take), held.map(&take), held.find(&take)
  p((kept.each(&take) rescue $!.class), (kept.flat_map(&take) rescue $!.class))
RUBY

Case.same("what is no Hash gives what it yields", <<~'RUBY')
  take = ->(key, value) { [key, value] }
  p(([[1, 2]].map(&take) rescue $!.class))
  one = Class.new { include Enumerable; def each = yield([1, 2]) }.new
  two = Class.new { include Enumerable; def each = yield(1, 2) }.new
  p two.map(&take), (one.map(&take) rescue $!.class)
RUBY
