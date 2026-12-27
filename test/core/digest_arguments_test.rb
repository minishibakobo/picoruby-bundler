require_relative "check"
require "openssl"
require "digest"

class Text
  def to_str = "abc"
end

def raised = yield.then { "no error" } rescue $!.class

NOT_STRINGS = [nil, false, 1, :a, []].freeze
ALGORITHMS = [Digest::MD5, Digest::SHA1, Digest::SHA256, Digest::SHA384, Digest::SHA512, Digest::SHA2, OpenSSL::Digest::SHA256].freeze

%i[digest hexdigest base64digest].each do |name|
  check("Digest::Class.#{name} not a String", [TypeError]) { ALGORITHMS.product(NOT_STRINGS).map { |klass, value| raised { klass.public_send(name, value) } }.uniq }
  check("Digest::Instance##{name} not a String", [TypeError]) { ALGORITHMS.product(name == :base64digest ? NOT_STRINGS.select(&:itself) : NOT_STRINGS).map { |klass, value| raised { klass.new.public_send(name, value) } }.uniq }
  check("Digest::Instance##{name} to_str", true) { ALGORITHMS.all? { |klass| klass.new.public_send(name, Text.new) == klass.public_send(name, "abc") } }
  check("Digest::Instance##{name} arguments", [ArgumentError, ArgumentError]) { [raised { Digest::SHA256.public_send(name) }, raised { Digest::SHA256.new.public_send(name, "a", "b") }] }
  check("OpenSSL::Digest.#{name} not a String", [TypeError]) { NOT_STRINGS.map { |value| raised { OpenSSL::Digest.public_send(name, "SHA256", value) } }.uniq }
  check("OpenSSL::HMAC.#{name} key not a String", [TypeError]) { NOT_STRINGS.map { |value| raised { OpenSSL::HMAC.public_send(name, "SHA256", value, "data") } }.uniq }
  check("OpenSSL::HMAC.#{name} data not a String", [TypeError]) { NOT_STRINGS.map { |value| raised { OpenSSL::HMAC.public_send(name, "SHA256", "key", value) } }.uniq }
end

check("Digest::Instance#hexdigest goes on", %w[ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb fb8e20fc2e4c3f248c60c39bd652f3c1347298bb977b8b4d5903b85055620603]) do
  digest = Digest::SHA256.new << "a"
  [digest.hexdigest, (digest << "b").hexdigest]
end
check("Digest::Instance#hexdigest of one String", ["3e23e8160039594a33894f6564e1b1348bbd7a0088d42c4acb73eeaed59c009d", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"]) do
  digest = Digest::SHA256.new << "a"
  [digest.hexdigest("b"), digest.hexdigest]
end
check("Digest::Instance#base64digest nil", ["ypeBEsobvcr6wjGzmiPcTaeG7/gUfE5yuYB3ha/uSLs="]) { [nil, false].map { |value| (Digest::SHA256.new << "a").base64digest(value) }.uniq }
check("OpenSSL::Digest#initialize data", [true, true, true, TypeError, TypeError]) do
  empty = OpenSSL::Digest.new("SHA256").hexdigest
  [OpenSSL::Digest.new("SHA256", nil).hexdigest == empty, OpenSSL::Digest::SHA256.new(nil).hexdigest == empty,
   OpenSSL::Digest.new("SHA256", Text.new).hexdigest == Digest::SHA256.hexdigest("abc"),
   raised { OpenSSL::Digest.new("SHA256", false) }, raised { OpenSSL::Digest::SHA256.new(false) }]
end
check("OpenSSL::HMAC#initialize key", [true, [TypeError]]) do
  [OpenSSL::HMAC.new(Text.new, "SHA256").hexdigest == OpenSSL::HMAC.hexdigest("SHA256", "abc", ""), NOT_STRINGS.map { |value| raised { OpenSSL::HMAC.new(value, "SHA256") } }.uniq]
end
check("OpenSSL::PKCS5.pbkdf2_hmac not a String", [TypeError]) do
  NOT_STRINGS.flat_map { |value| [raised { OpenSSL::PKCS5.pbkdf2_hmac(value, "salt", 1, 16, "SHA256") }, raised { OpenSSL::PKCS5.pbkdf2_hmac("password", value, 1, 16, "SHA256") }] }.uniq
end
check("OpenSSL::Cipher#update not a String", [TypeError]) do
  NOT_STRINGS.map do |value|
    cipher = OpenSSL::Cipher.new("aes-128-cbc").encrypt
    cipher.key = "k" * 16
    cipher.iv = "i" * 16
    raised { cipher.update(value) }
  end.uniq
end
check("OpenSSL.secure_compare not a String", [false, true, false, [TypeError]]) do
  [OpenSSL.secure_compare("abc", Text.new), OpenSSL.secure_compare("abc", "abc"), OpenSSL.secure_compare("abc", "abd"), NOT_STRINGS.flat_map { |value| [raised { OpenSSL.secure_compare("abc", value) }, raised { OpenSSL.secure_compare(value, "abc") }] }.uniq]
end

check_finish
