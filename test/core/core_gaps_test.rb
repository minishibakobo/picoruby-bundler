require_relative "check"

Convertible = Struct.new(:array) do
  def to_ary = array
end

Options = Struct.new(:hash_value) do
  def to_hash = hash_value
end

def keywords(**options) = options

def scan_names(names) = names.grep(/(\w+)=(\w+)/) { [$1, $~[2], $'] }

check("Hash double splat of nil", [{}, {a: 1}, {b: 2}]) { none = nil; [keywords(**none), {a: 1, **none}, keywords(b: 2, **none)] }
check("Hash double splat of to_hash", {a: 1, b: 2}) { keywords(a: 1, **Options.new({b: 2})) }
check_raises("Hash double splat of an Integer", TypeError) { one = 1; keywords(**one) }
check_raises("Hash#merge of nil", TypeError) { {}.merge(nil) }
check("Array#+ with to_ary", [1, 2]) { [1] + Convertible.new([2]) }
check_raises("Array#+ of nil", TypeError) { [1] + nil }
check("Array#- with to_ary", [1]) { [1, 2] - Convertible.new([2]) }
check("Array#grep sets the match of its block", [["k", "v", ";"]]) { scan_names(["k=v;", "z"]) }
check("Array#grep without a block", [["ab"], [1, 2]]) { [%w[ab cd].grep(/a/), [1, "a", 2].grep(Integer)] }
check("Array#grep with a block and a class", [2, 3]) { [1, "a", 2].grep(Integer) { it + 1 } }
check("Array#grep of arrays", [[[1, 2]], [3]]) { [[[1, 2]].grep(Array), [[1, 2]].grep(Array) { |a, b| a + b }] }

WIDE_TEXT = "aé😀"
WIDE_BYTES = {
  "UTF-16LE" => [97, 0, 233, 0, 61, 216, 0, 222],
  "UTF-16BE" => [0, 97, 0, 233, 216, 61, 222, 0],
  "UTF-32LE" => [97, 0, 0, 0, 233, 0, 0, 0, 0, 246, 1, 0],
  "UTF-32BE" => [0, 0, 0, 97, 0, 0, 0, 233, 0, 1, 246, 0]
}
WIDE_BYTES.each do |name, bytes|
  check("String#encode to #{name}", bytes) { WIDE_TEXT.encode(name).bytes }
  check("String#encode from #{name}", [WIDE_TEXT, Encoding::UTF_8]) { bytes.pack("C*").encode("UTF-8", name).then { [it, it.encoding] } }
end
check("String#encode to UTF-16 and UTF-32 with a byte order mark", [[254, 255, 0, 97], [0, 0, 254, 255, 0, 0, 0, 97]]) { ["a".encode("UTF-16").bytes, "a".encode("UTF-32").bytes] }
check_raises("String#encode from UTF-16LE with a lone surrogate", Encoding::InvalidByteSequenceError) { "\x00\xD8".b.encode("UTF-8", "UTF-16LE") }
check("String#encode from UTF-16LE with invalid: :replace", "\uFFFD") { "\x00\xD8".b.encode("UTF-8", "UTF-16LE", invalid: :replace) }
check_raises("String#encode of invalid bytes to UTF-16LE", Encoding::InvalidByteSequenceError) { "\xFF".encode("UTF-16LE") }

class Listed
  def initialize(*items) = @items = items

  def to_ary = @items
end

class Absent
  def nil? = true
end

def absent_in_if(object)
  if object.nil?
    :absent
  else
    :present
  end
end

listed = Listed.new(1, 2)
check("Array#| with to_ary", [0, 1, 2]) { [0] | listed }
check("Array#& with to_ary", [1]) { [1, 5] & listed }
check("Array#union with to_ary", [0, 1, 2]) { [0].union(listed) }
check("Array#difference with to_ary", [3]) { [1, 3].difference(listed) }
check("Array#intersection with to_ary", [1]) { [1, 3].intersection(listed) }
check("Array#concat with to_ary", [0, 1, 2, 3]) { [0].concat(listed, [3]) }
check_raises("Array#concat of an Integer", TypeError) { [0].concat(1) }
check("Array#replace with to_ary", [1, 2]) { [0].replace(listed) }
check("Array#flatten with to_ary", [[0, 1, 2], [0, 1, 2], [[0], 5]]) { [[[0], listed].flatten, [[[0]], [listed]].flatten(2), [[0], 5].flatten(0)] }
check("Array#flatten! with to_ary", [[0, 1, 2], nil]) { [[[0], listed].flatten!, [1].flatten!] }
check_raises("Array#flatten of a recursive Array", ArgumentError) { [1].tap { it << it }.flatten }
check("Enumerable#flat_map with to_ary", [1, 2, 1, 2]) { [[1].flat_map { listed }, (1..1).flat_map { listed }].flatten(1) }
check("Enumerable#flat_map without a block", [[5, 0]]) { [[5]].flat_map.with_index { |item, i| [item + [i]] } }
check("Object#nil? defined by a class, in if", [:absent, :present, :absent, 2, 1]) { [absent_in_if(Absent.new), absent_in_if(1), absent_in_if(nil), (Absent.new.nil? ? 2 : 3), (1 unless 5.nil?)] }

check("Array literal that ends with a hash without braces", [[:a, { b: [] }], [{ c: 1 }], [1, 2, { d: 3 }], [1, { "e" => [2, { f: 4 }] }]]) { [[:a, b: []], [c: 1], [*[1, 2], d: 3], [1, "e" => [2, f: 4]]] }
def return_with_hash = (return 1, a: 2)
check("return of values that end with a hash without braces", [1, { a: 2 }]) { return_with_hash }

first, second = Listed.new(1, 2)
head, *middle, tail = Listed.new(1, 2, 3, 4)
check("multiple assignment of an object with to_ary", [1, 2, 1, [2, 3], 4]) { [first, second, head, middle, tail] }
check("block parameters and an object with to_ary", [[1, 2], [0, 1, 2]]) { [[Listed.new(1, 2)].map { |a, b| [a, b] }[0], [[0, Listed.new(1, 2)]].map { |a, (b, c)| [a, b, c] }[0]] }

module AllButExit
  def self.===(error) = !error.is_a?(SystemExit)
end
check("rescue with a module that defines ===", "plain") { begin; raise "plain"; rescue AllButExit => e; e.message; end }

class Tags
  def method_missing(name, *args, **options) = [name, args, options]

  def respond_to_missing?(*) = true

  private def hidden = 1

  protected def guarded = 2

  def own = hidden
end
check("a private or protected method called from outside goes to method_missing", [[:hidden, [], {}], [:guarded, [1], {}], [:p, ["a"], { b: 1 }], [:hidden, [], {}], 1]) do
  tags = Tags.new
  [tags.hidden, tags.guarded(1), tags.p("a", b: 1), tags.public_send(:hidden), tags.own]
end
check("Symbol#to_proc of a private method", [[:p, [], {}]]) { [Tags.new].map(&:p) }

def at_top = :top
check("a method defined at the top level is private", [true, :top, [:at_top, [], {}]]) { [Object.private_method_defined?(:at_top), at_top, Tags.new.at_top] }
check_raises("a method defined at the top level called with a receiver", NoMethodError) { 1.at_top }
[1].each { def in_block = :block }
def define_inner
  def inner = :inner
end
define_inner
check("def in a block and in a method at the top level", [true, false]) { %i[in_block inner].map { Object.private_method_defined?(it) } }

class Forwarder
  def initialize(*arguments, **options)
    arguments << Hash.ruby2_keywords_hash(options) unless options.empty?
    @arguments = arguments
  end

  def run = perform(*@arguments)

  def perform(id, force: false) = [id, force]

  ruby2_keywords def pass(*arguments) = public_send(:perform, *arguments)
end
check("Hash.ruby2_keywords_hash passes keywords", [[1, true], [1, false]]) { [Forwarder.new(1, force: true).run, Forwarder.new(1).run] }
check("Hash.ruby2_keywords_hash?", [true, false]) { [Hash.ruby2_keywords_hash?(Hash.ruby2_keywords_hash({ a: 1 })), Hash.ruby2_keywords_hash?({ a: 1 })] }
check("Module#ruby2_keywords", [2, 3]) { Forwarder.new.pass(2, force: 3) }

class Length
  include Comparable

  attr_reader :value

  def initialize(value) = @value = value

  def coerce(other) = [Length.new(other), self]

  def <=>(other) = value <=> (Length === other ? other.value : other)
end
check("Array#max, min and sort of numbers and an object with coerce", [2, 1, [1, 2, 3]]) do
  length = Length.new(2)
  [[0, length].max.value, [3, length, 1].min, [3, length, 1].sort.map { Length === it ? it.value : it }]
end

class Text
  def initialize(text) = @text = text

  def to_str = @text

  def ==(other) = @text == other
end
check("String#== of an object with to_str", [true, false, true, true]) { ["a" == Text.new("a"), "b" == Text.new("a"), "a" === Text.new("a"), ["a"].include?(Text.new("a"))] }
check("String#downcase and upcase with :ascii", ["Àb", "ÀB", "àb"]) { ["ÀB".downcase(:ascii), "Àb".upcase(:ascii), "ÀB".downcase] }

module Loud
  def name = super.upcase
end
class Named
  prepend Loud

  def name = "named"

  def gone = 1
end
check("Class#dup of a class with a prepended module", ["NAMED", 1, false]) do
  copy = Named.dup
  copy.class_eval { undef_method :gone }
  [copy.new.name, Named.new.gone, copy.method_defined?(:gone)]
end

check("String#<< and concat with to_str", ["ab", "abc"]) { ["a" + "", "a" + ""].then { |s, t| [s << Text.new("b"), t.concat(Text.new("b"), "c")] } }
check_raises("String#<< of nil", TypeError, "no implicit conversion of nil into String") { "a" + "" << nil }
check("a Regexp with more than 32 groups", [51, ["a50"], 41, 201]) do
  fifty = Regexp.new((1..50).map { "(a#{it}\\b)" }.join("|"))
  [fifty.match("xa50").size, fifty.match("xa50").captures.compact, Regexp.new("(.)" * 40 + "\\40").match("x" * 41).size, Regexp.new("(.)" * 200).match("y" * 200).size]
end
check("Regexp with XID_Start and XID_Continue", [["é日_a1", "x"], ["-"]]) { ["é日_a1 9x".scan(/[\p{XID_Start}_]\p{XID_Continue}*/), "a-b".scan(/\P{XID_Continue}/)] }

class Buffer < String
  def concat(text) = super("<#{text}>")
  alias << concat
end
check("String#concat of a subclass whose << is its concat", ["a<b>", "a<b>"]) { [Buffer.new("a").concat("b"), Buffer.new("a") << "b"] }

eval("def core_gaps_many_keywords(#{(1..40).map { |n| "k#{n}: #{n}" }.join(", ")}, last:, **rest) = [k1, k32, k40, last, rest]")
check("a method with more than 31 keywords", [1, 0, 40, 7, {other: 1}]) { core_gaps_many_keywords(last: 7, k32: 0, other: 1) }
check("BEGIN at the start of a program", [:begin, 3]) { catch(:done) { eval("BEGIN { throw :done, [:begin, 3] }\n1") } }
check("String#append_as_bytes with several arguments", ["a\xC3\xA9b".b, "UTF-8"]) { text = "a".dup.append_as_bytes("é", 98); [text.b, text.encoding.name] }

def without_keywords = :none
def with_one(value) = value
OPTIONS = {}
class KeywordStruct < Struct.new(:app)
  def initialize(app, **options)
    super(app)
    @options = options
  end
  attr_reader :options
end
class Forwarder
  def use(type, *args) = @maker = proc { |app| type.new(app, *args) }
  ruby2_keywords :use
  def make = @maker.call(1)
end
module SprintfAlias
  alias_method :formatted, :sprintf
  module_function :formatted
end
class TextLike
  def initialize(text) = @text = text
  def to_str = @text
  def <=>(other) = @text <=> other
end

check("an empty ** passes nothing", [:none, :none, 1, 1, :none, :none]) { [without_keywords(**OPTIONS), without_keywords(**{}), with_one(1, **OPTIONS), ->(value) { value }.call(1, **OPTIONS), method(:without_keywords).call(**OPTIONS), method(:without_keywords).unbind.bind_call(self, **OPTIONS)] }
check("Module#ruby2_keywords to the initialize of a Struct", [1, {a: 2}]) { maker = Forwarder.new; maker.use(KeywordStruct, a: 2); made = maker.make; [made.app, made.options] }
check("Proc#ruby2_keywords", {a: 1}) { block = proc { |*args| KeywordStruct.new(1, *args).options }; block.ruby2_keywords; block.call(a: 1) }
check("Module#alias_method of a method of Kernel in a module", "07") { SprintfAlias.formatted("%02d", 7) }
check("String#<=> of an object with to_str", [-1, 1, nil]) { ["a" <=> TextLike.new("b"), "b" <=> TextLike.new("a"), "a" <=> 1] }
check("the line of a call in a chain", 3) do
  first = __LINE__
  line = [1]
    .map { it }
    .then { caller_locations(1, 1).first.lineno }
  line - first
end
check("the line of a SyntaxError in eval", "file.rb:4") { begin; eval("1\nfoo(", binding, "file.rb", 3); rescue SyntaxError => error; error.message[/\A[^:]+:\d+/]; end }

def forwarded(*values, **options) = [*values, **options]
check("an array literal that ends with an empty **", [[1], [1, {a: 2}], [], [1], [1, {b: 1}]]) { [forwarded(1), forwarded(1, a: 2), [**OPTIONS], [1, **nil], [1, **OPTIONS, b: 1]] }
check("the dup of a module with a prepended module, included", ["copy", false, false]) do
  original = Module.new { prepend Module.new; def told = "original" }
  copy = original.dup
  copy.module_eval { def told = "copy" }
  [Class.new { include copy }.new.told, copy.ancestors.include?(original), copy.instance_method(:told).owner == original]
end

def passed(count, receiver, method) = eval("receiver.#{method}(#{(1..count).map { ":a#{it}" }.join(", ")}, keyword_init: true)")
[13, 14, 15].each do |count|
  check("Struct.new with #{count} members and keyword_init", [count, true]) { made = passed(count, Struct, "new"); [made.members.size, made.keyword_init?] }
  %w[push unshift].each { |name| check("Array##{name} of #{count} objects and keywords", [count + 1, {keyword_init: true}]) { made = passed(count, [], name); [made.size, made.last] } }
end
check("Struct.new with 14 members, keyword_init and a block", :told) { eval("Struct.new(#{(1..14).map { ":a#{it}" }.join(", ")}, keyword_init: true) { def told() = :told }").new(a1: 1).told }
check("Array#push of keywords", [[1, {a: 2}], [{a: 2}], [1], [1, {a: 2}]]) { [[1].push(a: 2), [].append(**{a: 2}), [1].push(**OPTIONS), [].send(:push, 1, a: 2)] }
check("Array#unshift of keywords", [[{a: 2}, 1], [{a: 2}, 1]]) { [[1].unshift(a: 2), [1].prepend(a: 2)] }
check("Hash#store of keywords", {a: {b: 1}}) { made = {}; made.store(:a, b: 1); made }

check_finish
