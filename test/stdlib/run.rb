require "open3"
require "rbconfig"
require "stringio"
require_relative "../parallel"

unless Encoding.default_external == Encoding::UTF_8
  ENV["LC_ALL"] = "C.UTF-8"
  Encoding.default_external = Encoding::UTF_8
end

DIR = File.expand_path(__dir__)
ROOT = File.expand_path("../..", DIR)
PICORUBY = ENV.fetch("PICORUBY", "picoruby")
TIMEOUT = (ENV["RUN_TIMEOUT"] || "120").to_i
NOFILE = [256, Process.getrlimit(:NOFILE)[1]]
NAMES = %w[bundler_require rubygems specification rubygems_constants rbconfig ruby_command bundle_selection call_depth boot socket drb scale]

SETUP_DIR = File.join(ROOT, "test/generated/stdlib")

$LOAD_PATH.unshift(File.join(ROOT, "lib"))
ENV["BUNDLER_VERSION"] = File.read(File.join(DIR, "bundler_require_fixtures/Gemfile.lock"))[/^BUNDLED WITH\n\s+(\S+)/, 1]
require "bundler"
require "bundler/picoruby"
GEMFILE = File.join(DIR, "bundler_require_fixtures/Gemfile")
ENV["BUNDLE_GEMFILE"] = GEMFILE
definition = Bundler.definition
specs = definition.specs
ENV.delete("BUNDLE_GEMFILE")
Bundler::Picoruby.write(SETUP_DIR, GEMFILE, definition.dependencies, specs)

def run_interpreter(env, *argv)
  out = err = nil
  status = nil
  Open3.popen3(env, *argv, pgroup: true, rlimit_nofile: NOFILE) do |stdin, stdout, stderr, wait|
    stdin.close
    reader_out = Thread.new { stdout.read }
    reader_err = Thread.new { stderr.read }
    if wait.join(TIMEOUT)
      status = wait.value
    else
      Process.kill("KILL", -wait.pid)
      wait.join
      status = :timeout
    end
    out = reader_out.value
    err = reader_err.value
  end
  [out, err, status]
end

def read_tokens(path)
  return [] unless File.exist?(path)
  File.readlines(path, chomp: true).reject(&:empty?)
end

def read_unsupported(path)
  read_tokens(path).to_h do |line|
    token, reason = line.split(": ", 2)
    [token, reason]
  end
end

def line_diff(a, b)
  la = a.lines(chomp: true)
  lb = b.lines(chomp: true)
  out = []
  [la.size, lb.size].max.times do |i|
    next if la[i] == lb[i]
    out << "line #{i + 1}: cruby=#{la[i].inspect} picoruby=#{lb[i].inspect}"
  end
  out
end

def run_test(name)
  log = StringIO.new
  test = File.join(DIR, "#{name}_test.rb")
  log.puts "=" * 72
  log.puts "== #{name}"
  log.puts "=" * 72

  c_out, c_err, c_status = run_interpreter({}, RbConfig.ruby, test)
  p_out, p_err, p_status = run_interpreter({"PICO_LOAD_PATH" => $LOAD_PATH.join(":"), "PICO_SETUP" => File.join(DIR, "setup.rb"), "PICORUBY_HEAP_SIZE" => ENV.fetch("PICORUBY_HEAP_SIZE", Bundler::Picoruby::DEFAULT_HEAP_SIZE)}, PICORUBY, test)

  log.puts "-- CRuby stdout"
  log.puts c_out
  log.puts "-- CRuby stderr"
  log.puts c_err
  log.puts "-- CRuby exit: #{c_status.respond_to?(:exitstatus) ? c_status.exitstatus : c_status}"
  log.puts "-- PicoRuby stdout"
  log.puts p_out
  log.puts "-- PicoRuby stderr"
  log.puts p_err
  log.puts "-- PicoRuby exit: #{p_status.respond_to?(:exitstatus) ? p_status.exitstatus : p_status}"

  problems = []
  problems << "CRuby did not exit 0" unless c_status.respond_to?(:success?) && c_status.success?
  problems << "PicoRuby did not exit 0" unless p_status.respond_to?(:success?) && p_status.success?
  problems << "CRuby printed NG lines" if c_out.lines.any? { |l| l.start_with?("NG ") }
  problems << "PicoRuby printed NG lines" if p_out.lines.any? { |l| l.start_with?("NG ") }
  diffs = line_diff(c_out, p_out)
  unless diffs.empty?
    problems << "stdout differs"
    log.puts "-- diff"
    log.puts diffs
  end

  methods = read_tokens(File.join(DIR, "#{name}_methods.txt"))
  unsupported = read_unsupported(File.join(DIR, "#{name}_unsupported.txt"))
  covered = c_out.lines.grep(/\Aok /).map { |l| l.split(" ")[1] }.uniq
  stray = unsupported.keys - methods
  problems << "unsupported entries not in the method list: #{stray.join(' ')}" unless stray.empty?
  unsupported.each do |token, reason|
    problems << "unsupported entry without reason: #{token}" if reason.nil? || reason.empty?
  end
  missing = methods - unsupported.keys - covered
  problems << "methods without a check: #{missing.join(' ')}" unless missing.empty?
  log.puts "-- coverage"
  methods.group_by { |t| t[/\A[^#.]+(?:::[^#.]+)*/] }.each do |klass, tokens|
    u = tokens.count { |t| unsupported.key?(t) }
    line = "#{klass}: listed=#{tokens.size} implemented=#{tokens.size - u} unsupported=#{u}"
    log.puts line
  end
  unsupported.each { |t, r| log.puts "unsupported #{t}: #{r}" }

  if problems.empty?
    log.puts "-- RESULT #{name}: PASS"
    summary = "PASS #{name}"
  else
    log.puts "-- RESULT #{name}: FAIL"
    problems.each { |pr| log.puts "   #{pr}" }
    summary = "FAIL #{name}"
  end
  [log.string, summary]
end

summary = []
Parallel.each_in_order(ARGV.empty? ? NAMES : ARGV, method(:run_test)) do |log, result|
  puts log
  summary << result
end

puts "=" * 72
puts summary
exit(summary.any? { it.start_with?("FAIL ") } ? 1 : 0)
