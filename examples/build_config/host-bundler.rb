require "json"

load File.join(MRUBY_ROOT, "build_config", "default.rb")

%w[host host/mrbc].each { |name| MRuby.targets[name].linker.libraries -= %w[ssl crypto] }

MRuby.targets["host"].instance_eval do
  mrbgems = File.expand_path("../../mrbgems", __dir__)
  cc.flags.flatten!
  cc.flags.map! { it == "-Os" ? "-O3" : it }
  cc.flags << "-g1"
  linker.flags << "-Wl,-S" if RUBY_PLATFORM.include?("darwin")
  cc.defines << "MRB_USE_ALL_SYMBOLS"
  cc.defines << "MRB_CALL_LEVEL_MAX=10000"
  cc.defines << "MRB_METHOD_CACHE_SIZE=4096"
  cc.defines << "MRB_IV_CACHE_SIZE=4096"
  cc.defines << "MRB_CONST_CACHE_SIZE=4096"
  cc.defines << "MRB_USE_C_STACK_CHECK"
  cc.defines << "MRB_REGEXP_STACK_LIMIT=1000000"
  cc.defines << "MRB_REGEXP_STEP_LIMIT=100000000"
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
    picoruby-marshal
    picoruby-prism
    picoruby-openssl
    picoruby-digest
    picoruby-zlib
    picoruby-bigdecimal
    picoruby-etc
    picoruby-base64
    mruby-stringio
    picoruby-benchmark
    picoruby-base16
    picoruby-uri
  ].each { |name| gems.delete name }
  %w[cruby-core cruby-posix].each { |name| gembox "#{mrbgems}/#{name}" }
  (ENV["PICORUBY_BUNDLER_SPINEL"] ? JSON.parse(File.read(ENV["PICORUBY_BUNDLER_SPINEL"])) : []).each do |compiled|
    gem(gemdir: compiled["directory"]) do |spec|
      spec.lazy_init = true
      spec.require_name = compiled["feature"]
      spec.require_features = compiled["features"]
    end
  end
end
