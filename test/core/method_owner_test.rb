require_relative "check"

METHOD_OWNER_NAMES = {
  Array => %i[all? any? collect cycle detect drop drop_while filter find find_index map none? one? reject select sum take take_while zip freeze],
  Hash => %i[any? to_a freeze],
  Range => %i[count minmax reverse_each to_set],
  Enumerator => %i[each_with_object],
  Enumerator::Lazy => %i[chunk chunk_while compact filter filter_map slice_after slice_before slice_when],
  Integer => %i[-@ abs zero? ===],
  Float => %i[-@ angle arg eql? magnitude negative? phase positive? zero? ===],
  Rational => %i[abs fdiv positive?],
  Complex => %i[finite? infinite?],
  Numeric => %i[clone dup],
  String => %i[=== dup freeze],
  Symbol => %i[===],
  NilClass => %i[===],
  TrueClass => %i[===],
  FalseClass => %i[===],
  Module => %i[== freeze],
  Proc => %i[clone dup],
  Method => %i[=== clone dup hash],
  UnboundMethod => %i[clone dup hash],
  Exception => %i[respond_to?],
  IO => %i[inspect],
  Dir => %i[inspect]
}

METHOD_OWNER_NAMES.each do |owner, names|
  observe("Module#instance_method.owner of #{owner}") { names.map { [it, owner.instance_method(it).owner] } }
  observe("Module#instance_methods(false) of #{owner}") { names - owner.instance_methods(false) }
end
observe("Array#map after Enumerable#map is redefined") do
  Enumerable.define_method(:none?) { :redefined }
  [[1].none?, (1..2).none?]
end

check_finish
