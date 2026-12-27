require "bundler"
require "open3"
require "prism"

ROOT = File.expand_path("../..", __dir__)
GEMFILE = File.join(__dir__, "Gemfile")
BROKEN_ON_PURPOSE = %r{_fixtures/broken\.rb\z}
DIRECTIVE = /\A# frozen_string_literal: (true|false)\z/

Dir.chdir(ROOT)
listed, status = Open3.capture2("git", "ls-files", "--cached", "--others", "--exclude-standard")
status.success? or abort("test:static: git ls-files failed")
files = listed.lines(chomp: true).select do |path|
  File.file?(path) && (path.end_with?(".rb", ".rake", ".gembox", ".gemspec", ".ru") || %w[Rakefile Gemfile].include?(File.basename(path)))
end
parsed = files.reject { |path| path.match?(BROKEN_ON_PURPOSE) }.to_h { |path| [path, Prism.parse_file(path)] }

CHECKS = {
  "syntax" => parsed.flat_map { |path, result| result.errors.map { |error| "#{path}:#{error.location.start_line}: #{error.message}" } },
  "comments" => parsed.flat_map { |path, result| result.comments.reject { |comment| comment.slice.match?(DIRECTIVE) }.map { |comment| "#{path}:#{comment.location.start_line}: #{comment.slice}" } }
}

output, status = Bundler.with_unbundled_env do
  Open3.capture2e({ "BUNDLE_GEMFILE" => GEMFILE }, "bundle", "exec", "rubocop", "--format", "emacs", "--cache", "false", "--force-exclusion", "--", *files)
end
offenses = output.lines(chomp: true).reject { |line| line.empty? || line.start_with?("Don't run Bundler as root", "application for all non-root") }
CHECKS["rubocop"] = status.success? ? [] : ["rubocop exited #{status.exitstatus}", *offenses]

puts "#{files.size} files"
CHECKS.each { |name, problems| puts(problems.empty? ? "ok #{name}" : "NG #{name}", problems.map { |problem| "   #{problem}" }) }
passed = files.any? && CHECKS.values.all?(&:empty?)
puts passed ? "PASS static" : "FAIL static"
exit passed
