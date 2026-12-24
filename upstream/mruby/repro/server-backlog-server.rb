s = TCPServer.new("127.0.0.1", ARGV[0].to_i)
$stdout.puts "up"; $stdout.flush
sleep 1
20.times { c = s.accept; c.write "x"; c.close }
