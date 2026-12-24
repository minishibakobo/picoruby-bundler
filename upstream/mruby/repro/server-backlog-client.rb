require "socket"
port = ARGV[0].to_i
now = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
t = now.()
ts = 20.times.map { Thread.new { s = TCPSocket.new("127.0.0.1", port); s.read; s.close; now.() - t } }.map(&:value).sort
puts "20 clients at once: all done after #{ts.last.round(2)} s (the server starts to accept after 1 s)"
