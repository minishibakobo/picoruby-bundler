require_relative "check"

class NamedHash < Hash
  def delete(name) = raise("called")
  def [](name) = raise("called")
end

class ShownHash < Hash
  def inspect = "shown #{super}"
end

class ShownArray < Array
  def inspect = "shown #{super}"
end

class Name < String; end

class Triples
  include Enumerable
  def each
    return to_enum(:each) unless block_given?
    yield 1, 2, 3
  end
end

class Listed
  def initialize(*items) = @items = items
  def to_ary = @items
  def ==(other) = @items == other
end

def named = NamedHash.new.merge!(a: 1, b: 2)
def partly(name)
  hash = {a: 1, b: 2, c: 3}
  hash.public_send(name) { |key, _| break if key == :b; name.end_with?("!") && name == :reject! || name == :delete_if }
  hash.keys
end

check("Hash#delete_if with reject!, select! and keep_if of a subclass", [[:b], [:b], [:a], [:a]]) { [named.delete_if { |_, value| value == 1 }, named.tap { it.reject! { |_, value| value == 1 } }, named.tap { it.select! { |_, value| value == 1 } }, named.keep_if { |_, value| value == 1 }].map(&:keys) }
check("Hash#transform_values and transform_keys of a subclass", [{a: 2, b: 3}, {"a" => 1, "b" => 2}]) { [named.transform_values { it + 1 }, named.transform_keys(&:to_s)] }
check("Hash#delete_if and reject! that a block breaks", [[:b, :c], [:b, :c]]) { [partly(:delete_if), partly(:reject!)] }
check("Hash#transform_keys with a Hash", [{c: 1, b: 2}, {c: 1, "b" => 2}, {c: 1, b: 2}]) { [{a: 1, b: 2}.transform_keys({a: :c}), {a: 1, b: 2}.transform_keys({a: :c}, &:to_s), {a: 1, b: 2}.transform_keys!({a: :c})] }
check_raises("Hash#transform_keys with nil", TypeError, "no implicit conversion of nil into Hash") { {a: 1}.transform_keys(nil) }
check("Hash#[]= keeps the class of a key", [Name, String, true]) { [{Name.new("a") => 1}.keys[0].class, {"a" => 1}.keys[0].class, {"a" => 1}.keys[0].frozen?] }
check("Hash#inspect by way of super", ["shown {}", "shown {a: 1}", "shown [1]"]) { [ShownHash.new, ShownHash.new.merge!(a: 1), ShownArray.new([1])].map(&:inspect) }
check("Hash#inspect of a recursive Hash", "{a: {...}}") { hash = {}; hash[:a] = hash; hash.inspect }
check("Range#cover? of a Range", [true, false, false, false, false, true, true, false, false, true, true]) { [(1..10).cover?(1..3), (2..8).cover?(1..3), (1...10).cover?(1..10), (1..10).cover?(..5), (1..10).cover?(3..1), (1..).cover?(3..4), (..10).cover?(1..3), (1.0..2.0).cover?(1.5..3), (1..10).cover?(5..), (1..10).cover?(1...11), (nil..nil).cover?(1..2)] }
check("Range#include? of a String", [false, true, true, false]) { [("a".."z").include?("bb"), ("a".."z").include?("c"), ("aaa".."bbb").include?("aab"), ("aaa".."bbb").include?("aaab")] }
check("Range#include? and === of an Integer", [true, false, true]) { [(1..3).include?(2), (1...3).include?(3), (1..3) === 3] }
check("Enumerator#with_object of several values", [[[1, 2, 3]], [[1, 2, 3]], {3 => 3}]) { [Triples.new.each.with_object([]).each { |item, list| list << item }, Triples.new.each_with_object([]) { |item, list| list << item }, Triples.new.each.with_object({}).each { |(first, second, third), hash| hash[first + second] = third }] }
check("Array#== of an object with to_ary", [true, false]) { [[1, 2] == Listed.new(1, 2), [1] == Listed.new(1, 2)] }
check("Complex#dup", [Complex(1, 2), Complex(1, 2), Complex(0, 1)]) { [Complex(1, 2).dup, Complex(1, 2).clone, Complex::I] }
check("Array#hash of different elements", [true, 26, 26, 1000]) { [[:a].hash == [:a].hash, (:a..:z).map { [it].hash }.uniq.size, (:a..:z).map { { it => 1 }.hash }.uniq.size, (1..1000).map { [it, { name: it.to_s }].hash }.uniq.size] }

check_finish
