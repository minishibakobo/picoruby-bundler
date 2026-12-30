module PicorubyBundler
  HOME = __dir__
  eval(File.read(File.join(HOME, "build.literals"))).each { |name, value| const_set(name, value) }
end
%i[RUBY_ENGINE RUBY_VERSION RUBY_PLATFORM].each { Object.__send__(:remove_const, it) }
RUBY_ENGINE = "ruby"
RUBY_VERSION = PicorubyBundler::VERSION
require PicorubyBundler::RBCONFIG
[RbConfig::CONFIG, RbConfig::MAKEFILE_CONFIG].each { it.update("DLEXT" => CRubyFeatures::EXTENSION, "ruby_install_name" => "ruby", "RUBY_INSTALL_NAME" => "ruby", "EXEEXT" => "") }
RUBY_PLATFORM = RbConfig::CONFIG["arch"]
$LOAD_PATH.concat(%w[sitelibdir sitearchdir sitedir vendorlibdir vendorarchdir vendordir rubylibdir rubyarchdir].map { RbConfig::CONFIG.fetch(it) })
CRubyFeatures::DIRECTORIES.replace(%w[rubylibdir rubyarchdir].map { RbConfig::CONFIG.fetch(it) })
require "rubygems"
