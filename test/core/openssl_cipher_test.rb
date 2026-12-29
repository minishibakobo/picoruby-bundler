require_relative "check"
require "openssl"

check("OpenSSL::Cipher#final", [12, Encoding::BINARY, Encoding::BINARY, "é!"]) do
  encrypting = OpenSSL::Cipher.new("aes-256-gcm").encrypt
  key, iv = encrypting.random_key, encrypting.random_iv
  encrypting.auth_data = "head"
  body = encrypting.update("é!") + encrypting.final
  decrypting = OpenSSL::Cipher.new("aes-256-gcm").decrypt
  decrypting.key = key
  decrypting.iv = iv
  decrypting.auth_tag = encrypting.auth_tag
  decrypting.auth_data = "head"
  [iv.bytesize, body.encoding, encrypting.auth_tag.encoding, (decrypting.update(body) + decrypting.final).force_encoding("UTF-8")]
end
check_raises("OpenSSL::Cipher#final of a changed text", OpenSSL::Cipher::CipherError) do
  cipher = OpenSSL::Cipher.new("aes-128-cbc").decrypt
  cipher.key = "k" * 16
  cipher.iv = "i" * 16
  cipher.update("x" * 16) + cipher.final
end
check("OpenSSL::PKCS5.pbkdf2_hmac", "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957") { OpenSSL::PKCS5.pbkdf2_hmac("password", "salt", 2, 20, "SHA1").unpack1("H*") }
check("OpenSSL::PKey::RSA#sign and verify", [true, false, true]) do
  key = OpenSSL::PKey::RSA.new(2048)
  signature = key.sign("SHA256", "text")
  public_key = OpenSSL::PKey.read(key.public_to_pem)
  [public_key.verify("SHA256", signature, "text"), public_key.verify("SHA256", signature, "other"), OpenSSL::PKey.read(key.to_pem).private?]
end
check("OpenSSL::PKey::EC#dh_compute_key", true) do
  left, right = Array.new(2) { OpenSSL::PKey::EC.generate("prime256v1") }
  left.dh_compute_key(right.public_key) == right.dh_compute_key(left.public_key)
end

check_finish
