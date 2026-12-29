require_relative "check"
require "rbconfig"
require "io/wait"

RUNNER = RUBY_DESCRIPTION.start_with?("ruby") ? [RbConfig.ruby] : [File.expand_path("../generated/core/bin/ruby", __dir__)]
SCRIPT = File.expand_path("../../tmp/signal_test_script.rb", __dir__)
OUTPUT = "#{SCRIPT}.out"

def script(source)
  File.write(SCRIPT, source)
  Process.wait(spawn(*RUNNER, SCRIPT, out: OUTPUT))
  [File.read(OUTPUT), $?.exitstatus, $?.termsig]
ensure
  File.delete(SCRIPT, OUTPUT)
end

def later(signal)
  parent = $$
  fork do
    sleep 0.2
    Process.kill(signal, parent)
    exit!(0)
  end
end

%i[TERM HUP QUIT USR1 USR2 CHLD WINCH].each do |name|
  check("Signal.trap(#{name})", [:handled, Signal.list[name.to_s]]) do
    queue = Queue.new
    trap(name) { |number| queue << [:handled, number] }
    Process.kill(name, $$)
    sleep 0.05
    trap(name, "DEFAULT")
    queue.pop
  end
end
check("Signal.trap returns the handler before", ["DEFAULT", "IGNORE", true]) do
  handler = proc {}
  [trap("SIGTERM", "IGNORE"), trap(:TERM, handler), trap(15, :DEFAULT).equal?(handler)]
end
check("Signal.trap ignores a signal", :alive) do
  trap(:TERM, "IGNORE")
  Process.kill(:TERM, $$)
  sleep 0.05
  trap(:TERM, "DEFAULT")
  :alive
end
check_raises("Signal.trap of a reserved signal", ArgumentError, "can't trap reserved signal: SIGSEGV") { trap(:SEGV) {} }
check_raises("Signal.trap of an unknown signal", ArgumentError, "unsupported signal 'SIGNOPE'") { trap(:NOPE) {} }
check("Signal.trap wakes wait_readable through a pipe", true) do
  reader, writer = IO.pipe
  trap(:TERM) { writer.write_nonblock(".") }
  later(:TERM)
  ready = !!reader.wait_readable(3)
  trap(:TERM, "DEFAULT")
  Process.wait
  ready
end
check("SignalException is raised in the main thread", ["SIGTERM", 15, SignalException]) do
  later(:TERM)
  begin
    sleep 3
  rescue SignalException => error
    Process.wait
    [error.message, error.signo, error.class]
  end
end
check("SignalException.new", [["SIGHUP", 1], ["SIGTERM", 15], ["Interrupt", 2]]) do
  [SignalException.new("HUP"), SignalException.new(15), Interrupt.new].map { [it.message, it.signo] }
end
check("SignalException ends a script with its signal after ensure and at_exit", ["ensure\nat_exit\n", nil, 15]) do
  script(%(at_exit { puts "at_exit" }\nbegin\n  Process.kill(:TERM, $$)\n  sleep 3\nensure\n  puts "ensure"\nend\n))
end
check("Signal.trap whose handler exits runs at_exit", ["bye\n", 3, nil]) do
  script(%(at_exit { puts "bye" }\ntrap(:TERM) { exit 3 }\nProcess.kill(:TERM, $$)\nsleep 3\n))
end
check("Signal.trap is reset in a program run by exec", [nil, 15]) do
  trap(:TERM) {}
  pid = spawn("sleep 5")
  sleep 0.1
  Process.kill(:TERM, pid)
  Process.wait(pid)
  trap(:TERM, "DEFAULT")
  [$?.exitstatus, $?.termsig]
end

def write_to_closed_pipe
  reader, writer = IO.pipe
  reader.close
  writer.write_nonblock("x")
rescue Errno::EPIPE => e
  e.class
end
check("a write to a closed pipe raises", Errno::EPIPE) { write_to_closed_pipe }
check("Signal.trap of PIPE", [nil, Errno::EPIPE, nil, "IGNORE"]) { [trap(:PIPE, "DEFAULT"), write_to_closed_pipe, trap(:PIPE, "IGNORE"), trap(:PIPE, "DEFAULT")] }
check("a child process has the PIPE of the system", 13) do
  system("sh", "-c", "kill -PIPE $$")
  $?.termsig
end

check("Signal.trap of INT in a program that was started with INT ignored", [["handler\n", 0], ["went on\n", 0]]) do
  interpreter = RUBY_DESCRIPTION.start_with?("ruby") ? RbConfig.ruby : ENV.fetch("PICORUBY", "picoruby")
  ['trap(:INT) { print "handler\n"; $stdout.flush; exit 0 }; ', ""].map do |start|
    program = "#{start}$stdout.sync = true; $stdout.syswrite(%(ready\n)); sleep 1; print %(went on\n)"
    reader, writer = IO.pipe
    pid = spawn("sh", "-c", "trap '' INT; exec \"$@\"", "sh", interpreter, "-e", program, out: writer)
    writer.close
    reader.gets
    Process.kill(:INT, pid)
    rest = reader.read
    Process.wait(pid)
    [rest, $?.exitstatus]
  end
end

check_finish
