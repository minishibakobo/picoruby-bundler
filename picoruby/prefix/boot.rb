module PicorubyBundler
  HOME = __dir__
  eval(File.read(File.join(HOME, "build.literals"))).each { |name, value| const_set(name, value) }
end
$LOAD_PATH.unshift(File.join(PicorubyBundler::HOME, "lib"))
require "rbconfig"
$LOAD_PATH.concat(%w[sitelibdir sitearchdir sitedir vendorlibdir vendorarchdir vendordir rubylibdir rubyarchdir].map { RbConfig::CONFIG.fetch(it) })
CRubyFeatures::DIRECTORIES.replace(%w[rubylibdir rubyarchdir].map { RbConfig::CONFIG.fetch(it) })
require "rubygems"
# Gems ask for the engine to learn whether they can use the extensions made for CRuby, and here they can
Object.__send__(:remove_const, :RUBY_ENGINE)
RUBY_ENGINE = "ruby"
