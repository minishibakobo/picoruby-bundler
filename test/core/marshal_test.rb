require_relative "check"
require "set"
require "stringio"

MarshalPoint = Struct.new(:x, :y)
MarshalKeywords = Struct.new(:k, keyword_init: true)
MarshalPair = Data.define(:a, :b)
class MarshalNode; attr_accessor :a, :b; end
class MarshalText < String; end
class MarshalList < Array; end
class MarshalTable < Hash; end
module MarshalMark; end

class MarshalDumped
  attr_reader :value

  def initialize(value) = @value = value
  def marshal_dump = [@value]
  def marshal_load(data) = @value = data[0]
end

class MarshalPacked
  attr_reader :value

  def initialize(value) = @value = value
  def _dump(_level) = "é#{@value}"
  def self._load(data) = new(data[1..].to_i)
end

NODE = MarshalNode.new.tap { |node| node.a = node; node.b = [1, "s"] }
SHARED_TEXT = "x"
VALUES = {
  "nil true false" => [nil, true, false], "Integer" => [0, 1, -1, 122, 123, -123, -124, 255, 256, -129, 65536, 2**30 - 1, 2**30, -2**30, -2**30 - 1, 2**31, 2**70, -(2**70)],
  "Float" => [1.5, 100.0, 0.1, -0.0, 1e100, 1.25e-7, 123456789.125, Float::INFINITY, -Float::INFINITY], "String" => ["a", "é", "\xff".b, ""], "Symbol" => [:a, :a, :"é", :"é"],
  "Array" => [[], [1, [2, [3]]]], "Hash" => {a: 1, "b" => {c: nil}}, "Hash with a default" => Hash.new(5).merge!(a: 1), "Hash by identity" => {}.compare_by_identity.merge!("a" => 1),
  "Range" => [1..5, "a"..."c", 1..], "Regexp" => [/a.b/im, /é/], "Struct" => [MarshalPoint.new(1, "é"), MarshalKeywords.new(k: 1)], "Data" => MarshalPair.new(a: 1, b: [2]), "Set" => Set[1, 2],
  "Rational and Complex" => [3r, 2i, Rational(1, 3)], "Class and Module" => [String, Kernel, MarshalNode], "subclasses" => [MarshalText.new("x"), MarshalList.new([1]), MarshalTable.new.merge!(a: 1)],
  "Time" => [Time.at(1700000000, 123456).utc, Time.at(0).utc, Time.at(1, 5).localtime("+09:30")], "Exception" => RuntimeError.new("boom"), "marshal_dump" => MarshalDumped.new([3, "é"]), "_dump" => MarshalPacked.new(4),
  "links" => [SHARED_TEXT, SHARED_TEXT, 1.5, 1.5, 2**40, 2**40], "a cycle" => NODE, "extend" => Object.new.extend(MarshalMark)
}

VALUES.each do |name, value|
  observe("Marshal.dump of #{name}") { Marshal.dump(value) }
  next if name == "Exception"
  observe("Marshal.load of #{name}") { Marshal.dump(Marshal.load(Marshal.dump(value))) == Marshal.dump(value) }
end

check("Marshal.load of a cycle", true) { copy = Marshal.load(Marshal.dump(NODE)); copy.a.equal?(copy) }
check("Marshal.load of big integers", [2**70, -(2**70), 2**64 - 1]) { Marshal.load(Marshal.dump([2**70, -(2**70), 2**64 - 1])) }
check("Marshal.load keeps the encoding", %w[UTF-8 ASCII-8BIT]) { Marshal.load(Marshal.dump(["a", "a".b])).map { it.encoding.name } }
check("Marshal.load with a proc", [2, [3, "a"]]) { Marshal.load(Marshal.dump([1, [2, "a"]]), ->(object) { Integer === object ? object + 1 : object }) }
check("Marshal.load with freeze", [true, true]) { list = Marshal.load(Marshal.dump(["a"]), freeze: true); [list.frozen?, list[0].frozen?] }
check("Marshal.dump to an IO", [1, "b", 3]) { io = StringIO.new; Marshal.dump(1, io); Marshal.dump("b", io); [3].each { Marshal.dump(it, io) }; io.rewind; [Marshal.load(io), Marshal.load(io), Marshal.load(io)] }
check_raises("Marshal.load of data that ends early", ArgumentError, "marshal data too short") { Marshal.load("\x04\x08[") }
check_raises("Marshal.load of an unknown class", ArgumentError, "undefined class/module Zzzi") { Marshal.load("\x04\bo:\tZzzi\x00") }
check_raises("Marshal.load of another format", TypeError, "incompatible marshal file format (can't be read)\n\tformat version 4.8 required; 3.0 given") { Marshal.load("\x03\x00") }
check_raises("Marshal.dump of a Proc", TypeError, "no _dump_data is defined for class Proc") { Marshal.dump(proc {}) }
check_raises("Marshal.dump of a Hash with a default proc", TypeError, "can't dump hash with default proc") { Marshal.dump(Hash.new { 1 }) }
check_raises("Marshal.dump of an object with singleton methods", TypeError, "singleton can't be dumped") { Marshal.dump(Object.new.tap { |object| def object.x = 1 }) }
check_raises("Marshal.dump with a limit", ArgumentError, "exceed depth limit") { Marshal.dump([[[]]], 2) }

class MarshalListed < Array
  attr_reader :seen

  def initialize(*)
    super
    @seen = []
  end

  def <<(item)
    @seen << item
    super
  end
end
check("Marshal.load of a subclass of Array that defines <<", [MarshalListed, ["a", "b"], []]) do
  copy = Marshal.load(Marshal.dump(MarshalListed.new.push("a", "b")))
  [copy.class, copy.to_a, copy.seen]
end

check_finish
