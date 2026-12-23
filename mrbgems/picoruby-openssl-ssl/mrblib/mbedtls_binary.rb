{MbedTLS::Digest => %i[finish], MbedTLS::Cipher => %i[update finish write_tag]}.each do |owner, names|
  names.each do |name|
    unmarked = owner.instance_method(name)
    owner.define_method(name) { |*args| unmarked.bind_call(self, *args).force_encoding(Encoding::BINARY) }
  end
end
