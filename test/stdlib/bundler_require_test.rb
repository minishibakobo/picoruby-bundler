require_relative "check"
ENV["BUNDLE_GEMFILE"] = File.join(__dir__, "bundler_require_fixtures/Gemfile") if RUBY_DESCRIPTION.start_with?("ruby")
require "bundler/setup"

def gem_require_error(*groups)
  Bundler.require(*groups)
  :nothing_raised
rescue Bundler::GemRequireError => e
  [e.message.lines.first.chomp, e.orig_exception.class.name]
end

$brq_loaded = []

check("Bundler.require loads each gem by its name, retrying with slashes, and skips a gem with neither file", ["brqplain", "brq/slash"]) do
  Bundler.require
  $brq_loaded
end
check("Bundler.require with a require option of a missing file", ["There was an error while trying to load the gem 'brq_explicit_missing'.", "LoadError"]) { gem_require_error(:explicit) }
check("Bundler.require of a gem whose file requires a missing file", ["There was an error while trying to load the gem 'brqbroken'.", "LoadError"]) { gem_require_error(:broken) }
check("Bundler.require of a gem whose file raises", ["There was an error while trying to load the gem 'brqraising'.", "ArgumentError"]) { gem_require_error(:raising) }
check("Bundler.require loads gems whose C extensions have replacements", [true, true]) do
  Bundler.require(:native)
  [Object.const_defined?(:BigDecimal), Object.const_defined?(:Date)]
end
check("Bundler::GemRequireError superclasses", ["Bundler::BundlerError", "StandardError"]) { [Bundler::GemRequireError.superclass.name, Bundler::BundlerError.superclass.name] }
check("Bundler::GemRequireError#orig_exception", "ArgumentError") { Bundler::GemRequireError.new(ArgumentError.new("x").tap { |e| e.set_backtrace([]) }, "m").orig_exception.class.name }
check("Bundler::GemRequireError#status_code", 24) { Bundler::GemRequireError.new(ArgumentError.new("x").tap { |e| e.set_backtrace([]) }, "m").status_code }

check_finish
