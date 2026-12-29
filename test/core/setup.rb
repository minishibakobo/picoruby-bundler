bundle = ENV["CORE_BUNDLE"] || "core"
load File.expand_path("../generated/#{bundle}/boot.rb", __dir__)
environment = ENV.to_hash
ENV["BUNDLE_GEMFILE"] = File.expand_path(bundle == "core" ? "Gemfile" : "#{bundle}/Gemfile", __dir__)
require "bundler/setup"
ENV.replace(environment)
