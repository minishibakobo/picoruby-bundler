def t(name) = (r = yield; puts "#{name}: #{r.class} #{r.inspect}") rescue puts("#{name}: raised #{$!.class} #{$!.message}")
vals = [[1, 2], [], [[1], [2, [3]]], {}, { "a" => 1, :b => [nil, true, false] }, nil, 0, -1, 127, 128, 255, 256, -33, 65_536, 2**31, 2**63, 2**64 - 1, -2**63, 1.5, -0.0, "", "abc", "\u3042", "\xff\x00".b, "x" * 300, (1..40).to_a, (1..70_000).to_a.last(3), { 1 => { 2 => { 3 => 4 } } }, :sym]
vals.each { |v| t("pack #{v.inspect[0, 40]}") { MessagePack.pack(v).unpack1("H*")[0, 80] }; t("trip #{v.inspect[0, 40]}") { MessagePack.unpack(MessagePack.pack(v)).then { |x| [x.class, x == v || x.inspect[0, 60]] } } }
t("to_msgpack") { [1, "a", nil].to_msgpack.bytes }
t("big") { MessagePack.pack(2**70) }
t("short") { MessagePack.unpack("\x92\x01".b) }
t("extra") { MessagePack.unpack("\x01\x02".b) }
t("bad") { MessagePack.unpack("\xc1".b) }
t("object") { MessagePack.pack(Object.new).size }
t("symbolize") { MessagePack.unpack(MessagePack.pack({ "a" => 1 }), symbolize_keys: true) }
t("packer") { pk = MessagePack::Packer.new; pk.write_array_header(2).write(1).write("z"); pk.to_s.bytes }
t("unpacker") { u = MessagePack::Unpacker.new; u.feed("\x01\x02\x93\x01\x02".b); got = []; u.each { |x| got << x }; u.feed("\x03".b); u.each { |x| got << x }; got }
t("unpacker break") { u = MessagePack::Unpacker.new; u.feed("\x01\x02\x03".b); r = u.each { |x| break x * 10 if x == 2 }; [r, u.read] }
require "stringio"
t("io") { io = StringIO.new("".b); MessagePack.pack([1, 2], io); io.string.bytes }
t("load io") { MessagePack.load(StringIO.new("\x93\x01\x02\x03".b)) }
class Point; attr_reader :x, :y; def initialize(x, y) = (@x, @y = x, y); def to_ext = [x, y].pack("NN"); def self.from_ext(s) = new(*s.unpack("NN")); end
f = MessagePack::Factory.new
t("register") { f.register_type(1, Point, packer: :to_ext, unpacker: :from_ext); f.registered_types.size }
t("ext") { f.dump(Point.new(3, 4)).bytes }
t("ext trip") { q = f.load(f.dump([Point.new(3, 4), 5])); [q[0].class, q[0].x, q[0].y, q[1]] }
g = MessagePack::Factory.new
t("proc types") { g.register_type(2, Symbol, packer: ->(s) { s.to_s }, unpacker: ->(s) { s.to_sym }); g.load(g.dump({ k: :v })) }
t("pool") { f.pool(2).then { |pl| pl.load(pl.dump([1, Point.new(1, 2)]))[1].y } }
t("ext value") { MessagePack.unpack("\xd4\x05a".b, allow_unknown_ext: true).then { |e| [e.class, e.type, e.payload] } }
t("timestamp") { MessagePack::Timestamp.from_msgpack_ext([1].pack("N")).sec }
t("hash str keys frozen") { MessagePack.unpack(MessagePack.pack({ "a" => 1 })).keys[0].frozen? }
t("times") { s = 0; 2000.times { |i| s += MessagePack.unpack(MessagePack.pack([i, i + 1]))[1] }; s }
