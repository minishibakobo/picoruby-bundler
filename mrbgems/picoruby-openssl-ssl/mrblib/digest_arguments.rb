module Digest
  module Instance
    def digest(data = (absent = true))
      return clone.__send__(:finish) if absent
      reset
      update(data)
      digest!
    end

    def hexdigest(data = (absent = true)) = Digest.hexencode(absent ? digest : digest(data))

    def base64digest(data = nil) = Base64.strict_encode64(data ? digest(data) : digest)
  end

  [Class, OpenSSL::Digest].each do |owner|
    owner.define_singleton_method(:base64digest) { |*args| Base64.strict_encode64(digest(*args)) }
  end
end

module OpenSSL
  {Digest => [:initialize, 1], HMAC => [:initialize, 0], Cipher => [:update, 0]}.each do |owner, (name, index)|
    unconverted = owner.instance_method(name)
    owner.define_method(name) do |*args|
      args[index] = CRubyCoreConvert.string(args[index]) unless args.size <= index || (owner == Digest && args[index].nil?)
      unconverted.bind_call(self, *args)
    end
  end
end
