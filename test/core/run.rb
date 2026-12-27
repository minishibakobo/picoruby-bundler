require "bundler"
require_relative "../suite"
require_relative "../../lib/bundler/picoruby"

DIR = __dir__
ENV["CRUBY"] = RbConfig.ruby
NAMES = %w[marshal thread_inside_c bundler_needs time_native collections transcode frozen_literal signal racc core_gaps bcrypt fiddle ffi random method_owner syntax_error numeric require_relative nio4r kernel copy module conversion yaml encoding concurrent_engine nokogiri process_system cooperative_io stringio strscan openssl_classes zlib_inflate openssl_ssl mbedtls_binary date syslog time time_kernel exceptions io_file_constants io_wait io_nonblock ruby_constants raise objspace object_space env enumerable errno file_stat io file_ops enumerator messages backtrace exit string_compare ractor sqlite3 json json_common json_2 json_common_2 json_add time_core unicode_normalize regexp libll liboga liboga_parse liboga_query liboga_ast prism ripper global_alias herb msgpack ox redcarpet redcloth set skiptrace]

REQUIRED_CONSTANTS = {
  "fiddle" => ["FiddleNative", "needs a PicoRuby built with examples/build_config/host-bundler.rb and libffi, which defines FiddleNative"],
  "ffi" => ["FFINative", "needs a PicoRuby built with examples/build_config/host-bundler.rb and libffi, which defines FFINative"]
}

Dir.mkdir(File.join(ROOT, "tmp")) unless Dir.exist?(File.join(ROOT, "tmp"))
write_bundle(File.join(ROOT, "test/generated/core"), File.join(DIR, "Gemfile"))

def locked_version(lockfile, name) = File.read(lockfile)[/^    #{name} \((\S+)\)$/, 1]

JSON_2_VERSION = ENV["JSON_2_VERSION"] || locked_version(File.join(DIR, "json_2/Gemfile.lock"), "json")
JSON_2_TESTS = { "json_2" => "json", "json_common_2" => "json_common", "json_add" => "json_add" }

def environment_of(name)
  return {} unless JSON_2_TESTS.key?(name)
  lib = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems", "json-#{JSON_2_VERSION}", "lib")
  File.directory?(lib) or abort("run.rb: json #{JSON_2_VERSION} is not installed (BUNDLE_GEMFILE=test/core/json_2/Gemfile bundle install)")
  { "JSON_VERSION" => JSON_2_VERSION, "JSON_LIB" => lib }
end

run_suite(ARGV.empty? ? NAMES : ARGV) do |name|
  run_test(DIR, name, file: JSON_2_TESTS.fetch(name, name), environment: environment_of(name), required: REQUIRED_CONSTANTS[name])
end
