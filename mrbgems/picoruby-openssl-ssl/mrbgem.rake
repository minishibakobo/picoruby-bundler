MRuby::Gem::Specification.new('picoruby-openssl-ssl') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'OpenSSL::SSL::SSLContext and SSLSocket of the openssl gem, a TLS client over the Mbed TLS of picoruby-mbedtls'

  spec.add_dependency 'picoruby-mbedtls'
  spec.add_dependency 'picoruby-openssl'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
  spec.add_dependency 'mruby-io', core: 'mruby-io'
  spec.add_dependency 'mruby-string-ext'

  spec.rbfiles = %w[ssl openssl_classes mbedtls_binary digest_arguments].map { |name| "#{dir}/mrblib/#{name}.rb" }

  mbedtls = "#{MRUBY_ROOT}/mrbgems/picoruby-mbedtls"
  cc.include_paths << "#{mbedtls}/lib/mbedtls/include"
  cc.defines << %(MBEDTLS_CONFIG_FILE='"#{mbedtls}/include/mbedtls_config.h"')
end
