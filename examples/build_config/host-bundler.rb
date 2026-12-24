load File.join(MRUBY_ROOT, "build_config", "default.rb")

MRuby.targets["host"].instance_eval do
  mrbgems = File.expand_path("../../mrbgems", __dir__)
  cc.flags.flatten!
  cc.flags.map! { it == "-Os" ? "-O3" : it }
  cc.flags << "-g1"
  cc.defines << "MRB_USE_ALL_SYMBOLS"
  cc.defines << "MRB_CALL_LEVEL_MAX=10000"
  cc.defines << "MRB_METHOD_CACHE_SIZE=4096"
  cc.defines << "MRB_IV_CACHE_SIZE=4096"
  cc.defines << "MRB_CONST_CACHE_SIZE=4096"
  cc.defines << "MRB_USE_C_STACK_CHECK"
  cc.defines << "MRB_REGEXP_STACK_LIMIT=1000000"
  cc.defines << %(MBEDTLS_USER_CONFIG_FILE='"#{mrbgems}/picoruby-openssl-ssl/include/tls_user_config.h"')
  %w[
    picoruby-logger
    picoruby-net-http
    picoruby-drb
    picoruby-regexp
    picoruby-net-ntp
    picoruby-net-websocket
    picoruby-net-mqtt
    picoruby-bin-picoirb
    picoruby-regexp-ext
    picoruby-string-grapheme
    picoruby-rubygems
    picoruby-rbconfig
    picoruby-date
    picoruby-strscan
    picoruby-sqlite3
    picoruby-yaml
    picoruby-json
    picoruby-dfu
    picoruby-rapicco
    picoruby-shell
    picoruby-shinonome
    picoruby-terminus
    picoruby-karmatic_arcade
    picoruby-vim
    picoruby-picoline
    picoruby-bin-r2p2
    mruby-io-stat
  ].each { |name| gems.delete name }
  %w[cruby-core cruby-posix rails].each { |name| gembox "#{mrbgems}/#{name}" }
  gem gemdir: "#{mrbgems}/picoruby-ruby-ll-native"
  gem gemdir: "#{mrbgems}/picoruby-oga-native"
  gem gemdir: "#{mrbgems}/picoruby-syslog-native"
end
