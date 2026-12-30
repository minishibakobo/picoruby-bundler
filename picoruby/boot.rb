module PicorubyBundler
  HOME = __dir__
  eval(File.read(File.join(HOME, "build.literals"))).each { |name, value| const_set(name, value) }
end
Object.__send__(:remove_const, :RUBY_VERSION)
RUBY_VERSION = PicorubyBundler::VERSION
require PicorubyBundler::RBCONFIG
[RbConfig::CONFIG, RbConfig::MAKEFILE_CONFIG].each { it.update("DLEXT" => CRubyExtensions::DLEXT, "ruby_install_name" => "ruby", "RUBY_INSTALL_NAME" => "ruby", "EXEEXT" => "") }
$LOAD_PATH.concat(%w[sitelibdir sitearchdir sitedir vendorlibdir vendorarchdir vendordir rubylibdir rubyarchdir].map { RbConfig::CONFIG.fetch(it) })
require "rubygems"
