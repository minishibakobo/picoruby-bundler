require "open3"

ROOT = File.expand_path("../..", __dir__)
Dir.chdir(ROOT)
listed, status = Open3.capture2("git", "ls-files", "--cached", "--others", "--exclude-standard")
status.success? or abort("test:static: git ls-files failed")
RUBY_FILES = listed.lines(chomp: true).select do |path|
  File.file?(path) && (path.end_with?(".rb", ".rake", ".gembox", ".gemspec", ".ru") || %w[Rakefile Gemfile].include?(File.basename(path)))
end
BROKEN_ON_PURPOSE, PARSED = RUBY_FILES.partition { |path| path.end_with?("_fixtures/broken.rb") }
FOR_PICORUBY, FOR_CRUBY = PARSED.partition do |path|
  path.match?(%r{\Amrbgems/[^/]+/mrblib/|\Apicoruby/|\Aupstream/|\Atest/(core|stdlib)/(\w+_test|check|setup)\.rb\z|_fixtures/.*\.rb\z|\Atest/\w+/.*sample.*\.rb\z|\Atest/core/liboga_samples\.rb\z})
end

def report(name, checks)
  checks.each { |check, problems| puts(problems.empty? ? "ok #{check}" : "NG #{check}", problems.map { |problem| "   #{problem}" }) }
  passed = checks.any? && checks.values.all?(&:empty?)
  puts "#{passed ? "PASS" : "FAIL"} #{name}"
  exit passed
end
