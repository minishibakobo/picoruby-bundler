require_relative "check"
require "rbconfig"
require "tmpdir"

FIXTURES = File.join(__dir__, "ruby_command_fixtures")
SHOW = File.join(FIXTURES, "show.rb")
FIXTURE_LIB = File.join(FIXTURES, "lib")

def command(*args) = [RbConfig.ruby, *args].map { "'#{it.gsub("'", "'\\''")}'" }.join(" ")
def child(*args) = IO.popen(command(*args)) { it.read }
def status(*args) = Dir.chdir(FIXTURES) { [IO.popen("#{command(*args)} 2>&1") { it.read }, $?.exitstatus] }

check("RbConfig.ruby runs the same engine", RUBY_ENGINE) { child("-e", "print RUBY_ENGINE") }
check("RbConfig.ruby runs a script with its arguments", '["show.rb", true, ["a", "b"], false, false]') { child("-W1", SHOW, "a", "b") }
check("RbConfig.ruby with -w", '["show.rb", true, [], true, false]') { child("-w", SHOW) }
check("RbConfig.ruby with -W0", '["show.rb", true, [], nil, false]') { child("-W0", SHOW) }
check("RbConfig.ruby with -I and -r", '["show.rb", true, [], false, true]') { child("-W1", "-I", FIXTURE_LIB, "-r", "ruby_command_fixture_lib", SHOW) }
check("RbConfig.ruby with joined -I and -r", '["show.rb", true, [], false, true]') { child("-W1", "-I#{FIXTURE_LIB}", "-rruby_command_fixture_lib", SHOW) }
check("RbConfig.ruby with -I of two directories", "[true, true]") do
  child("-I", "#{FIXTURES}:#{FIXTURE_LIB}", "-e", "print [$LOAD_PATH[0] == #{FIXTURES.inspect}, $LOAD_PATH[1] == #{FIXTURE_LIB.inspect}].inspect")
end
check("RbConfig.ruby stops reading options at --", '["show.rb", true, ["-x"], false, false]') { child("-W1", "--", SHOW, "-x") }
check("RbConfig.ruby with a script relative to the current directory", '["show.rb", true, [], false, false]') do
  Dir.chdir(FIXTURES) { child("-W1", "show.rb") }
end
check("RbConfig.ruby runs the relative script in the current directory, not in -I", "cwd") do
  Dir.chdir(FIXTURES) { child("-I", "lib", "shadow.rb") }
end
check("RbConfig.ruby runs the script as the main program", '[1, 2, "frames.rb", "frames.rb"]') do
  Dir.chdir(FIXTURES) { child("frames.rb") }
end
check("RbConfig.ruby with -e sets $0", '"-e"') { child("-e", "print $0.inspect") }
check("RbConfig.ruby sets Process.argv0 before -r", ["[\"-e\", \"-e\"]", "[\"show.rb\", true]"]) do
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, "argv0.rb"), "print [File.basename(Process.argv0), $0 == Process.argv0 || $0].inspect; exit")
    [child("-e", "$0 = %q(x); print [Process.argv0, Process.argv0].inspect"), child("-r", File.join(dir, "argv0.rb"), SHOW)]
  end
end
check("RbConfig.ruby with -e and arguments", '["a"]') { child("-e", "print ARGV.inspect", "a") }
check("RbConfig.ruby with -e and arguments after --", '["-x"]') { child("-e", "print ARGV.inspect", "--", "-x") }
check("RbConfig.ruby passes no option through the environment", "[]") do
  child("-I", FIXTURE_LIB, "-rruby_command_fixture_lib", "-w", "-e", "print ENV.keys.grep(/\\APICORUBY_RUBY_/).inspect")
end
check("RbConfig.ruby with two -e", "[1, \"-e\", 2]") { child("-e", "a = [1, __FILE__]", "-e", "print (a << __LINE__).inspect") }
check("RbConfig.ruby with -", '["-", ["a"]]') { IO.popen("echo 'print [$0, ARGV].inspect' | #{command("-", "a")}") { it.read } }
check("RbConfig.ruby with an error as the last value and an alias of $!", ["x", 0]) { status("last_value.rb") }
check("RbConfig.ruby with an uncaught error", 1) do
  output, code = status("uncaught.rb")
  code if output.match?(/\Aat_exit uncaught\.rb:1:in '(Object#)?fail_in': uncaught \(IOError\)\n\tfrom uncaught\.rb:3:in '<main>'\n\z/)
end
check("RbConfig.ruby with a subclass of SystemExit", ["", 3]) { status("exit_subclass.rb") }
check("RbConfig.ruby with DATA", ["one\ntwo\nFile", 0]) { status("data.rb") }
check("RbConfig.ruby with a syntax error", 1) do
  output, code = status("broken.rb")
  code if output.include?("broken.rb:2: syntax error found (SyntaxError)\n") && output.include?("> 2 | def broken( = 3\n")
end

check_finish
