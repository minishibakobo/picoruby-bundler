require "msgpack"
value = { "a" => [1, -5, 2**40, 1.5, nil, true], "s" => "é", "b" => "\xff".b, "sym" => :x }
packed = value.to_msgpack
p packed.bytesize, MessagePack.unpack(packed), MessagePack.unpack(packed, symbolize_keys: true).keys
unpacker = MessagePack::Unpacker.new
unpacker.feed_each([1, "two", [3]].map(&:to_msgpack).join) { |object| p object }
Point = Struct.new(:x, :y)
factory = MessagePack::Factory.new
factory.register_type(1, Point, packer: ->(point) { point.to_a.pack("l>l>") }, unpacker: ->(data) { Point.new(*data.unpack("l>l>")) })
p factory.load(factory.dump([Point.new(1, -2)]))
packer = MessagePack::Packer.new
packer.write_array_header(2).write(1).write("x")
p packer.to_s
begin
  MessagePack.unpack("\x92\x01")
rescue EOFError => error
  p error.class
end
