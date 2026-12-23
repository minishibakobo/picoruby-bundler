load File.join(MRUBY_ROOT, "build_config", "default.rb")

MRuby.targets["host"].instance_eval do
  cc.defines << "MRB_USE_ALL_SYMBOLS"
  cc.defines << "MRB_CALL_LEVEL_MAX=10000"
  cc.defines << "MRB_USE_C_STACK_CHECK"
  cc.defines << %(MBEDTLS_USER_CONFIG_FILE='"#{File.expand_path("../../mrbgems/picoruby-openssl-ssl/include/tls_user_config.h", __dir__)}"')
  gems.delete "picoruby-logger"
  gems.delete "picoruby-net-http"
  gems.delete "picoruby-drb"
  gems.delete "picoruby-regexp"
  gem gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-regexp"
  gems.delete "picoruby-net-ntp"
  gems.delete "picoruby-net-websocket"
  gems.delete "picoruby-net-mqtt"
  gem core: "picoruby-mbedtls"
  gem gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-socket"
  %w[
    picoruby-bin-picoirb
    picoruby-prism
    picoruby-regexp-ext
    picoruby-string-grapheme
    picoruby-rubygems
    picoruby-rbconfig
    picoruby-date
    picoruby-strscan
    picoruby-shell
    picoruby-bin-r2p2
    mruby-io-stat
  ].each { |name| gems.delete name }
  gem gemdir: File.expand_path("../../mrbgems/picoruby-prism-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-posix-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-scale", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-core-gaps", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-openssl-ssl", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-frame-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-herb-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-nokogiri-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-fiddle-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-racc-native", __dir__)
  gem gemdir: File.expand_path("../../mrbgems/picoruby-bcrypt-native", __dir__)
end
