require "open3"
require "rbconfig"
require "stringio"
require_relative "parallel"

unless Encoding.default_external == Encoding::UTF_8
  ENV["LC_ALL"] = "C.UTF-8"
  Encoding.default_external = Encoding::UTF_8
end

ROOT = File.expand_path("..", __dir__)
PICORUBY = ENV.fetch("PICORUBY", "picoruby")
TIMEOUT = (ENV["RUN_TIMEOUT"] || "120").to_i
NOFILE = [256, Process.getrlimit(:NOFILE)[1]]

def write_bundle(directory, gemfile)
  Bundler.reset!
  ENV["BUNDLE_GEMFILE"] = gemfile
  definition = Bundler.definition
  specs = definition.specs
  ENV.delete("BUNDLE_GEMFILE")
  Bundler::Picoruby.write(directory, gemfile, definition.dependencies, specs)
end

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

def picoruby_defines?(constant)
  _, _, status = run_interpreter({}, PICORUBY, "-e", "exit(defined?(#{constant}) ? 0 : 1)")
  status.respond_to?(:success?) && status.success?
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

def checks_run(output) = output.lines.last.to_s[/\Achecks (\d+)\n\z/, 1].to_i

def problems_of(c_out, c_status, p_out, p_status)
  problems = []
  { "CRuby" => [c_out, c_status], "PicoRuby" => [p_out, p_status] }.each do |engine, (out, status)|
    problems << "#{engine} did not exit 0" unless status.respond_to?(:success?) && status.success?
    problems << "#{engine} printed NG lines" if out.lines.any? { |line| line.start_with?("NG ") }
    problems << "#{engine} ran no check, or did not reach check_finish" unless checks_run(out).positive?
  end
  problems
end

def run_test(directory, name, file: name, environment: {}, required: nil)
  log = StringIO.new
  test = File.join(directory, "#{file}_test.rb")
  log.puts "=" * 72
  log.puts "== #{name}"
  log.puts "=" * 72

  constant, reason = required
  if constant && !picoruby_defines?(constant)
    log.puts "-- RESULT #{name}: SKIP"
    return [log.string, "SKIP #{name}: #{reason}"]
  end

  c_out, c_err, c_status = run_interpreter(environment, RbConfig.ruby, test)
  p_out, p_err, p_status = run_interpreter({**environment, "PICO_LOAD_PATH" => $LOAD_PATH.join(":"), "PICO_SETUP" => File.join(directory, "setup.rb"), "PICORUBY_HEAP_SIZE" => ENV.fetch("PICORUBY_HEAP_SIZE", Bundler::Picoruby::DEFAULT_HEAP_SIZE)}, PICORUBY, test)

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

  problems = problems_of(c_out, c_status, p_out, p_status)
  diffs = line_diff(c_out, p_out)
  unless diffs.empty?
    problems << "stdout differs"
    log.puts "-- diff"
    log.puts diffs
  end

  methods = read_tokens(File.join(directory, "#{name}_methods.txt"))
  unsupported = read_unsupported(File.join(directory, "#{name}_unsupported.txt"))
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

def run_suite(names)
  summary = []
  Parallel.each_in_order(names, ->(name) { yield(name) }) do |log, result|
    puts log
    summary << result
  end
  puts "=" * 72
  puts summary
  exit(summary.empty? || summary.any? { |line| line.start_with?("FAIL ") } ? 1 : 0)
end
