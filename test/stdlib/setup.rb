load File.expand_path("../generated/stdlib/boot.rb", __dir__)
environment = ENV.to_hash
ENV["BUNDLE_GEMFILE"] = File.expand_path("bundler_require_fixtures/Gemfile", __dir__)
require "bundler/setup"
ENV.replace(environment)
