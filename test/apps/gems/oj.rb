require "oj"
value = { "a" => [1, 2.5, nil, true, "é\n"], "b" => { "c" => 2**70 } }
puts Oj.dump(value, mode: :compat), Oj.dump({ sym: :val, 1 => 2 }, mode: :compat), Oj.dump(value, mode: :strict, indent: 2)
p Oj.load("{\"x\":[1,2.5,\"\\u00e9\",null,{\"y\":false}],\"big\":123456789012345678901234567890}"), Oj.load("{\"a\":1}", symbol_keys: true)
class Thing
  def initialize = @size = 3
  def to_hash = { size: @size }
end
puts Oj.dump(Thing.new, mode: :object), Oj.dump(Thing.new, mode: :custom, use_to_hash: true)
p Oj.load(Oj.dump(Thing.new, mode: :object), mode: :object).to_hash
class Handler < Oj::ScHandler
  def hash_start = {}
  def hash_set(hash, key, item) = hash[key] = item
  def array_start = []
  def array_append(array, item) = array << item
  def add_value(item) = p(item)
end
Oj.sc_parse(Handler.new, "{\"a\":[1,{\"b\":2}]}")
p Oj::Doc.open("{\"a\":[1,2]}") { |document| document.fetch("/a/2") }
puts Oj::StringWriter.new(indent: 0).tap { |writer| writer.push_object; writer.push_value(1, "k"); writer.pop }.to_s
begin
  Oj.load("{\"a\":")
rescue Oj::ParseError => error
  p error.class
end
