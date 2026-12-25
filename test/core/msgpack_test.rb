require_relative "check"
require "msgpack"

DOCUMENT = {"name" => "日本語", "list" => [1, -200, 2**40, 2.5, nil, true], "bytes" => "\xff\x00".b, "nested" => {"a" => "x" * 5000}}
Point = Struct.new(:x, :y)
Tree = Struct.new(:children)

def packed_tree(depth) = depth.zero? ? Tree.new([]) : Tree.new([packed_tree(depth - 1), "x" * 3000])

observe("MessagePack.pack") { MessagePack.pack(DOCUMENT.except("nested")) }
check("MessagePack.unpack", [DOCUMENT, ["UTF-8", "ASCII-8BIT"]]) { data = MessagePack.unpack(MessagePack.pack(DOCUMENT)); [data, [data["name"], data["bytes"]].map { it.encoding.name }] }
check("MessagePack.unpack of symbolized keys", {a: 1}) { MessagePack.unpack(MessagePack.pack("a" => 1), symbolize_keys: true) }
check("MessagePack::Factory#register_type", [Point.new(1, 2), 5]) do
  factory = MessagePack::Factory.new
  factory.register_type(1, Point, packer: ->(point) { [point.x, point.y].pack("CC") }, unpacker: ->(data) { Point.new(*data.unpack("CC")) })
  [factory.load(factory.dump(Point.new(1, 2))), factory.dump([Point.new(1, 2)]).bytesize]
end
check("MessagePack::Factory#register_type recursive", true) do
  factory = MessagePack::Factory.new
  factory.register_type(2, Tree, packer: ->(tree, packer) { packer.write(tree.children) }, unpacker: ->(unpacker) { Tree.new(unpacker.read) }, recursive: true)
  tree = packed_tree(20)
  5.times.all? { GC.start; factory.load(factory.dump(tree)) == tree }
end
check("MessagePack::Packer#write to_msgpack of an extended object", "\xC0".b) do
  object = Object.new
  object.extend(Module.new { def to_msgpack(packer) = packer.write_nil })
  MessagePack::Packer.new.write(object).to_s
end
check("MessagePack::Unpacker#feed_each", [1, "é", [2]]) { data = MessagePack.pack(1) + MessagePack.pack("é") + MessagePack.pack([2]); found = []; unpacker = MessagePack::Unpacker.new; data.each_byte { |byte| unpacker.feed_each(byte.chr) { found << it } }; found }
check_raises("MessagePack::Unpacker#read at the end", EOFError) { MessagePack::Unpacker.new.read }

check_finish
