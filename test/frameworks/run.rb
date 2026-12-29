require "fileutils"
require "open3"

DIR = __dir__
ENV_BASE = { "BUNDLE_GEMFILE" => File.join(DIR, "Gemfile") }
NOFILE = [256, Process.getrlimit(:NOFILE)[1]]
SEARCH_PATH = ENV["PATH"].split(File::PATH_SEPARATOR)
PICO_BINARY = File.expand_path(ENV.fetch("PICORUBY") { SEARCH_PATH.map { |dir| File.join(dir, "picoruby") }.find { |path| File.executable?(path) } })
BUILT_BINARY = File.join(DIR, ".bundle/picoruby/src/build/host/bin/picoruby")

FRAMEWORKS = {
  "minitest" => {
    command: ["minitest_sample.rb", "--seed", "1", "--verbose"],
    results: ->(out) { out.scan(/^(\S+#\S+) = [\d.]+ s = (\S)$/).to_h },
    summary: /^\d+ runs, .*$/
  },
  "test-unit" => {
    command: ["test_unit_sample.rb", "--verbose=verbose"],
    results: ->(out) { out.scan(/^  (test_\w+):\t+(\S)/).to_h },
    summary: /^\d+ tests, .*$/
  },
  "rspec" => {
    command: ["rspec", "rspec_sample_spec.rb", "--seed", "1", "--format", "documentation"],
    results: ->(out) do
      out.split(/^(?:Failures:|Finished in)/).first.scan(/^  (\S.*?)( \(FAILED - \d+\))?$/).to_h { |name, failed| [name, failed ? "F" : "."] }
    end,
    summary: /^\d+ examples?, .*$/
  }
}

def unsupported
  path = File.join(DIR, "unsupported.txt")
  return {} unless File.file?(path)
  File.readlines(path, chomp: true).reject(&:empty?).to_h { |line| line.split(": ", 2) }
end

EXEC_CHECKS = {
  "ruby" => ["ruby", "-e", "print RUBY_DESCRIPTION[/[a-z]+/]"],
  "sh running ruby" => ["sh", "-c", "ruby -e 'print RUBY_DESCRIPTION[/[a-z]+/]'"],
  "sh running bundle exec ruby" => ["sh", "-c", "bundle exec ruby -e 'print RUBY_DESCRIPTION[/[a-z]+/]'"]
}

NESTED_CHECKS = {
  "sh running bundle exec rake" => ["sh", "-c", "bundle exec rake --version"]
}

BUILT_CHECKS = {
  "bundle picoruby exec" => ["bundle", "picoruby", "exec", "ruby", "-e", "print RUBY_DESCRIPTION[/[a-z]+/]"],
  "bin/ruby" => [File.join(DIR, ".bundle/picoruby/bin/ruby"), "-e", "print RUBY_DESCRIPTION[/[a-z]+/]"]
}

def exec_argv(command)
  command.first.end_with?(".rb") ? ["ruby", *command] : command
end

def run_cruby(command)
  Open3.capture2e(ENV_BASE, "bundle", "exec", *exec_argv(command), chdir: DIR, rlimit_nofile: NOFILE)
end

def run_picoruby(command)
  Open3.capture2e(ENV_BASE, "bundle", "picoruby", "exec", *exec_argv(command), chdir: DIR, rlimit_nofile: NOFILE)
end

def outcome(framework, out, status)
  { results: framework[:results].(out), summary: out[framework[:summary]], exit: status.exitstatus }
end

skips = unsupported
names = ARGV.empty? ? FRAMEWORKS.keys : ARGV
failed = []

names.each do |name|
  framework = FRAMEWORKS.fetch(name)
  if skips.key?(name)
    puts "SKIP #{name}: #{skips[name]}"
    next
  end
  cruby_out, cruby_status = run_cruby(framework[:command])
  pico_out, pico_status = run_picoruby(framework[:command])
  cruby = outcome(framework, cruby_out, cruby_status)
  pico = outcome(framework, pico_out, pico_status)
  problems = []
  problems << "CRuby reported no test results" if cruby[:results].empty?
  problems << "CRuby printed no summary" unless cruby[:summary]
  problems << "results differ: CRuby #{cruby[:results]} PicoRuby #{pico[:results]}" if cruby[:results] != pico[:results]
  problems << "summary differs: CRuby #{cruby[:summary].inspect} PicoRuby #{pico[:summary].inspect}" if cruby[:summary] != pico[:summary]
  problems << "exit status differs: CRuby #{cruby[:exit]} PicoRuby #{pico[:exit]}" if cruby[:exit] != pico[:exit]
  if problems.empty?
    puts "PASS #{name}: #{cruby[:results]} #{cruby[:summary]}"
  else
    failed << name
    puts "FAIL #{name}"
    problems.each { |problem| puts "  #{problem}" }
    puts "-- PicoRuby output", pico_out
  end
end

pico_engine = "picoruby"
EXEC_CHECKS.each do |name, command|
  out, status = run_picoruby(command)
  if status.success? && out == pico_engine
    puts "PASS exec #{name}: #{out}"
  else
    failed << "exec #{name}"
    puts "FAIL exec #{name}: expected #{pico_engine.inspect}, got #{out.inspect} (exit #{status.exitstatus})"
  end
end

NESTED_CHECKS.each do |name, command|
  cruby_out, cruby_status = run_cruby(command)
  pico_out, pico_status = run_picoruby(command)
  if cruby_status.success? && pico_out == cruby_out && pico_status.exitstatus == cruby_status.exitstatus
    puts "PASS nested #{name}: #{cruby_out.strip}"
  else
    failed << "nested #{name}"
    puts "FAIL nested #{name}: CRuby #{cruby_out.inspect} (exit #{cruby_status.exitstatus}), PicoRuby #{pico_out.inspect} (exit #{pico_status.exitstatus})"
  end
end

FileUtils.mkdir_p(File.dirname(BUILT_BINARY))
FileUtils.ln_sf(PICO_BINARY, BUILT_BINARY)
built_env = ENV_BASE.merge("PICORUBY" => nil, "PATH" => SEARCH_PATH.reject { |dir| File.executable?(File.join(dir, "picoruby")) }.join(File::PATH_SEPARATOR))
BUILT_CHECKS.each do |name, command|
  out, status = Open3.capture2e(built_env, *command, chdir: DIR, rlimit_nofile: NOFILE)
  if status.success? && out == pico_engine
    puts "PASS built #{name}: #{out}"
  else
    failed << "built #{name}"
    puts "FAIL built #{name}: expected #{pico_engine.inspect}, got #{out.inspect} (exit #{status.exitstatus})"
  end
end

exit(failed.empty? ? 0 : 1)
