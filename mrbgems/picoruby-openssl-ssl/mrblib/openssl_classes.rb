module OpenSSL
  VERSION = "4.1.0"
  OPENSSL_VERSION = "OpenSSL 3.0.0 (Mbed TLS)"
  OPENSSL_LIBRARY_VERSION = OPENSSL_VERSION
  OPENSSL_VERSION_NUMBER = 0x30000000

  def self.define_errors(owner, *names) = names.each { owner.const_set(it, Class.new(OpenSSLError)) }

  def self.define_classes(owner, *names, superclass: Object)
    names.each do |name|
      klass = Class.new(superclass)
      klass.define_method(:initialize) do |*|
        raise NotImplementedError, "#{self.class.name} needs a function of OpenSSL that picoruby-openssl does not have"
      end
      owner.const_set(name, klass)
    end
  end
  private_class_method :define_errors, :define_classes

  module ASN1; end
  module PKey; end

  define_errors(self, :BNError)
  define_classes(self, :BN)
  define_errors(PKey, :PKeyError)
  define_classes(PKey, :PKey)
  define_classes(PKey, :DH, :DSA, :EC, :RSA, superclass: PKey::PKey)
  define_classes(X509, :Name)

  class Cipher
    def iv_len=(length)
      raise CipherError, "cipher does not support AEAD" unless authenticated?
      raise CipherError, "the IV length is fixed at #{iv_len} bytes for #{name}" unless length == iv_len
      length
    end
  end
end
