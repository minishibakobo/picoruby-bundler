require "json"

load File.join(MRUBY_ROOT, "build_config", "default.rb")

%w[host host/mrbc].each { |name| MRuby.targets[name].linker.libraries -= %w[ssl crypto] }

MRuby.targets["host"].instance_eval do
  mrbgems = File.expand_path("../../mrbgems", __dir__)
  linker.flags << "-Wl,-S" if RUBY_PLATFORM.include?("darwin")
  %w[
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
    picoruby-date
    picoruby-strscan
    picoruby-sqlite3
    picoruby-yaml
    picoruby-dfu
    picoruby-rapicco
    picoruby-shell
    picoruby-bin-r2p2
    picoruby-prism
    picoruby-openssl
    picoruby-digest
    picoruby-zlib
    mruby-stringio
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
