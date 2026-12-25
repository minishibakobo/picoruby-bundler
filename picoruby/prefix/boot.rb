module PicorubyBundler
  HOME = __dir__
end
$LOAD_PATH.unshift(File.join(PicorubyBundler::HOME, "lib"), File.join(PicorubyBundler::HOME, "prism-#{Prism::VERSION}", "lib"))
require "rbconfig"
$LOAD_PATH.concat(%w[sitelibdir sitearchdir sitedir vendorlibdir vendorarchdir vendordir rubylibdir].map { RbConfig::CONFIG.fetch(it) })
require "rubygems"
ENV["RACKUP_HANDLER"] ||= "picoruby"
