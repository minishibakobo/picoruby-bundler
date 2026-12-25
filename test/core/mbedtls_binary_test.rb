require_relative "check"
require "openssl"
require "digest"

BINARY = "ASCII-8BIT"

check("Digest::Base#digest encoding", [BINARY] * 4) { [Digest::MD5.digest("a"), Digest::SHA1.digest("a"), Digest::SHA256.new.update("a").digest, Digest::SHA512.digest("a")].map { it.encoding.to_s } }
check("OpenSSL::Digest#digest encoding", [BINARY] * 2) { [OpenSSL::Digest.digest("SHA256", "a"), OpenSSL::Digest.new("SHA1").digest].map { it.encoding.to_s } }
check("OpenSSL::HMAC#digest encoding", [BINARY] * 2) { [OpenSSL::HMAC.digest("SHA256", "key", "data"), OpenSSL::HMAC.new("key", "SHA1").digest].map { it.encoding.to_s } }
check("OpenSSL::PKCS5.pbkdf2_hmac encoding", BINARY) { OpenSSL::PKCS5.pbkdf2_hmac("password", "salt", 2, 40, "SHA256").encoding.to_s }
check("OpenSSL::Cipher#final encoding", [BINARY, BINARY, BINARY, "é!"]) do
  enc = OpenSSL::Cipher.new("aes-128-gcm").encrypt
  key = enc.random_key
  iv = enc.random_iv
  enc.auth_data = ""
  body = [enc.update("é!"), enc.final]
  dec = OpenSSL::Cipher.new("aes-128-gcm").decrypt
  dec.key = key
  dec.iv = iv
  dec.auth_tag = enc.auth_tag
  dec.auth_data = ""
  plain = [dec.update(body.join), dec.final]
  parts = [body, plain].map { |strings| strings.reject(&:empty?).map { it.encoding.to_s }.uniq.join(" ") }
  [*parts, enc.auth_tag.encoding.to_s, plain.join.force_encoding("UTF-8")]
end

check_finish
