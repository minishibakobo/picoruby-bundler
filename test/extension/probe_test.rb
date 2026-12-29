require "probe"

def try(name)
  puts "#{name}: #{yield.inspect}"
rescue Exception => error
  puts "#{name}: raised #{error.class}: #{error.message}"
end

class Money
  def initialize(number) = @number = number
  def coerce(other) = [other, @number]
end

try("sets") { Probe.sets }
try("coerce") { Probe.coerce(1, Money.new(2)) }
try("coerce nil") { Probe.coerce(1, nil) }
try("coerce string") { Probe.coerce(1, "a") }
try("relop") { Probe.relop(1, Money.new(2)) }
try("relop string") { Probe.relop(1, "a") }
try("frozen") { Probe.frozen("a") }
try("frozen2") { Probe.frozen2 }
try("update") { Probe.update(+"abcd") }
try("splat") { Probe.splat([1, 2]) { |a, b| [b, a] } }
try("names") { Probe.names }
try("provide") { Probe.provide }
try("quit") { Probe.quit }
try("version") { Probe.version }
reader, writer = IO.pipe
try("maybe") { Probe.maybe(writer) }
try("descriptors") { Probe.descriptors(reader) }
writer.write("a")
try("descriptors ready") { Probe.descriptors(reader) }
try("locks") { Probe.locks }
try("garbage") { Probe.garbage(100_000) }
try("plus") { Probe.plus(["日本", "語"]).then { |texts, *rest| [texts.map { |text| [text.encoding, text.bytes] }, *rest] } }
BIG, LITTLE, COMPLEMENT, NEGATIVE = 0x11, 0x22, 0x80, 0x200
numbers = [0, 1, -1, 255, 256, -256, 2**63, -(2**63), 2**64, -(2**64), 2**70 + 5, -(2**70) - 5]
[[1, 8, 0], [2, 4, 0], [9, 1, 0], [3, 4, 3]].each do |count, size, nails|
  [BIG, LITTLE, BIG | COMPLEMENT, LITTLE | COMPLEMENT].each do |flags|
    try("pack #{[count, size, nails, flags]}") { numbers.map { Probe.pack(it, count, size, nails, flags).then { |sign, words| [sign, words.unpack1("H*")] } } }
    try("unpack #{[count, size, nails, flags]}") { ["\x00", "\x80", "\xff", "\x12\x34\x56\x78"].flat_map { |part| words = (part.b * 36)[0, count * size]; [0, NEGATIVE].map { Probe.unpack(words, size, nails, flags | it) } } }
  end
end
try("unpack nothing") { [BIG, BIG | COMPLEMENT, BIG | COMPLEMENT | NEGATIVE].map { Probe.unpack("", 1, 0, it) } }
try("pack without an order") { Probe.pack(1, 2, 2, 0, 0) }
loop_list = [[]]
loop_list[0] << loop_list
try("nest") { Probe.nest(loop_list, 0) }
try("nest raises") { Probe.nest([[]], 0) }
try("nest again") { Probe.nest(loop_list, 0) }
other_list = [[]]
other_list[0] << other_list
try("pair") { Probe.pair(loop_list, other_list) }
try("pointers") { Probe.pointers }
try("survivors") { Probe.survivors(20_000) }
class Probe::Sink
  attr_reader :written
  def initialize = @written = []
  def write(*texts) = @written.concat(texts.map(&:to_s)).size
end
round = [1, [2, "three\n"]]
round << round
try("sink") { Probe::Sink.new.tap { |sink| (sink << "a" << 1).print("b", :c); sink.puts; sink.puts("d", "e\n", nil, [], round, 4.5); sink.printf("%03d|%s", 7, "f") }.written }
def litter = 5_000.times { "garbage #{it} " * 3 }
try("holder") { holders = Array.new(20) { Probe::Holder.new("text #{it}") }; litter; GC.start; litter; holders.map(&:text).uniq.size }
try("holder fill") { Array.new(20) { Probe::Holder.new("a").fill(3_000) }.uniq }
class Probe::Keyed
  attr_reader :given
  def initialize(*values, **options) = @given = [values, options]
end
try("new with keywords") { [Probe::Keyed.new(1, a: 2).given, Probe::Keyed.new(a: 2).given, Probe::Keyed.new(1).given, Probe::Keyed.new({ a: 2 }).given] }
autoload :ProbeLater, "./later"
try("defined while an autoload waits") { Probe.define_later.name }
try("ends") { Probe.ends }
$stdout.flush
