require_relative "check"
require "openssl"

%w[
  BN BNError PKey::DH PKey::DSA PKey::EC PKey::PKey PKey::PKeyError PKey::RSA
  X509::Name
].each do |name|
  observe("OpenSSL::#{name}") do
    klass = Object.const_get("OpenSSL::#{name}")
    [klass.name, klass.superclass.name, klass.include?(IO::WaitReadable), klass.include?(IO::WaitWritable)]
  end
end

check("OpenSSL::Cipher#iv_len=", [12, "body"]) do
  enc = OpenSSL::Cipher.new("aes-256-gcm").encrypt
  enc.key = key = "k" * 32
  enc.iv_len = 12
  iv = enc.random_iv
  enc.auth_data = ""
  body = enc.update("body") + enc.final
  dec = OpenSSL::Cipher.new("aes-256-gcm").decrypt
  dec.iv_len = 12
  dec.key = key
  dec.iv = iv
  dec.auth_tag = enc.auth_tag
  dec.auth_data = ""
  [iv.bytesize, dec.update(body) + dec.final]
end
check_raises("OpenSSL::Cipher#iv_len= of a cipher without AEAD", OpenSSL::Cipher::CipherError) { OpenSSL::Cipher.new("aes-256-cbc").encrypt.iv_len = 12 }

check("OpenSSL::OPENSSL_VERSION", [true, true]) { [OpenSSL::OPENSSL_VERSION.start_with?("OpenSSL"), OpenSSL::OPENSSL_VERSION_NUMBER >= 0x30000000] }

check_finish
