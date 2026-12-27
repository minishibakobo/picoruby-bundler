load File.expand_path("../generated/core/boot.rb", __dir__)
environment = ENV.to_hash
ENV["BUNDLE_GEMFILE"] = File.expand_path("Gemfile", __dir__)
require "bundler/setup"
ENV.replace(environment)
$LOAD_PATH.unshift(ENV["JSON_LIB"]) if ENV["JSON_LIB"]
