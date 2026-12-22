require "bundler/setup"
require_relative "../picoruby"

Bundler::Picoruby.write_bundle(ARGV.fetch(0), Bundler.default_gemfile.to_s, Bundler.definition.dependencies, Bundler.definition.requested_specs)
