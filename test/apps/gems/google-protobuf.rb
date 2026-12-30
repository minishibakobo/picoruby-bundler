require "google/protobuf"
require "google/protobuf/descriptor_pb"
require "google/protobuf/timestamp_pb"
require "google/protobuf/struct_pb"
require "google/protobuf/wrappers_pb"
field = ->(name, number, type, **options) { Google::Protobuf::FieldDescriptorProto.new(name: name, number: number, type: type, label: :LABEL_OPTIONAL, **options) }
message = Google::Protobuf::DescriptorProto.new(name: "Person", field: [field.("name", 1, :TYPE_STRING), field.("age", 2, :TYPE_INT32), field.("tags", 3, :TYPE_STRING, label: :LABEL_REPEATED), field.("friend", 4, :TYPE_MESSAGE, type_name: ".judge.Person"), field.("data", 5, :TYPE_BYTES)])
file = Google::Protobuf::FileDescriptorProto.new(name: "judge.proto", package: "judge", syntax: "proto3", message_type: [message])
pool = Google::Protobuf::DescriptorPool.new
pool.add_serialized_file(Google::Protobuf::FileDescriptorProto.encode(file))
Person = pool.lookup("judge.Person").msgclass
person = Person.new(name: "é", age: 30, tags: %w[a b], friend: Person.new(name: "f"), data: "\xff".b)
encoded = Person.encode(person)
decoded = Person.decode(encoded)
p encoded, decoded == person, decoded.tags.to_a, decoded.friend.name, decoded.to_h, decoded.has_friend?
puts Person.encode_json(person), Person.decode_json("{\"name\":\"j\",\"age\":5}").inspect
person.tags << "c"
person.age += 1
p person.tags.size, person.age, person.dup.age, person.hash == person.dup.hash
begin
  person.age = "x"
rescue Google::Protobuf::TypeError => error
  p error.class
end
begin
  Person.decode("\x0a\xff".b)
rescue Google::Protobuf::ParseError => error
  p error.class
end
p Google::Protobuf::Timestamp.new(seconds: 5, nanos: 6).to_h
struct = Google::Protobuf::Struct.new(fields: { "k" => Google::Protobuf::Value.new(number_value: 1.5) })
p struct.fields["k"].number_value, struct.fields.keys, Google::Protobuf::Struct.decode(struct.to_proto).fields.to_h.keys
p Person.descriptor.map(&:name), Google::Protobuf::StringValue.new(value: "v").value
