DIR = __dir__
NAMES = %w[bundler_require rubygems specification rubygems_constants rbconfig ruby_command bundle_selection call_depth boot socket drb scale]

$LOAD_PATH.unshift(File.expand_path("../../lib", DIR))
ENV["BUNDLER_VERSION"] = File.read(File.join(DIR, "bundler_require_fixtures/Gemfile.lock"))[/^BUNDLED WITH\n\s+(\S+)/, 1]
require "bundler"
require "bundler/picoruby"
require_relative "../suite"

write_bundle(File.join(ROOT, "test/generated/stdlib"), File.join(DIR, "bundler_require_fixtures/Gemfile"))

run_suite(ARGV.empty? ? NAMES : ARGV) { |name| run_test(DIR, name) }
