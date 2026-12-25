require_relative "check"

check("io/nonblock require returns true the first time", true) { require "io/nonblock" }
check("io/nonblock require returns false the second time", false) { require "io/nonblock" }

reader, writer = IO.pipe
check("IO#nonblock? after nonblock = false", false) { reader.nonblock = false; reader.nonblock? }
check("IO#nonblock? after nonblock = true", true) { reader.nonblock = true; reader.nonblock? }
check("IO#nonblock? of a file", false) { File.open(__FILE__) { |file| file.nonblock? } }
check_raises("IO#nonblock? of a closed IO", IOError, "closed stream") { closed, other = IO.pipe; closed.close; closed.nonblock? }
check("IO#nonblock= returns the IO", true) { reader.send(:nonblock=, false).equal?(reader) }
check("IO#nonblock= takes any truthy value", true) { reader.nonblock = 1; reader.nonblock? }
check("IO#nonblock= leaves the other flags", "x") do
  writer.nonblock = true
  writer.nonblock = false
  writer.write("x")
  reader.nonblock = false
  reader.read(1)
end
check("IO#nonblock(false) sets the flag for the block and restores it", [false, true]) do
  reader.nonblock = true
  [reader.nonblock(false) { reader.nonblock? }, reader.nonblock?]
end
check("IO#nonblock(true) sets the flag for the block and restores it", [true, false]) do
  reader.nonblock = false
  [reader.nonblock(true) { reader.nonblock? }, reader.nonblock?]
end
check("IO#nonblock without an argument sets the flag", [true, false]) do
  reader.nonblock = false
  [reader.nonblock { reader.nonblock? }, reader.nonblock?]
end
check("IO#nonblock yields the IO and returns the block's value", [true, :value]) do
  seen = nil
  value = reader.nonblock { |io| seen = io.equal?(reader); :value }
  [seen, value]
end
check("IO#nonblock restores the flag when the block raises", false) do
  reader.nonblock = false
  begin
    reader.nonblock(true) { raise "stop" }
  rescue RuntimeError
  end
  reader.nonblock?
end

check("IO.pipe opens both ends nonblocking", [true, true]) { IO.pipe.map(&:nonblock?) }
check("IO.pipe with a block opens both ends nonblocking", [true, true]) { IO.pipe { |r, w| [r.nonblock?, w.nonblock?] } }
check("IO.popen opens the pipe nonblocking", true) { IO.popen("true") { |io| io.nonblock? } }
check("IO#read on an empty nonblocking pipe waits for the writer", "late\n") do
  IO.popen("sleep 0.2; echo late") { |io| io.read }
end
check("IO#gets on an empty nonblocking pipe waits for the writer", "late\n") do
  IO.popen("sleep 0.2; echo late") { |io| io.gets }
end
check("IO#syswrite on a nonblocking pipe writes what fits", true) do
  r, w = IO.pipe
  written = w.syswrite("x" * 1_000_000)
  r.close
  w.close
  written > 0 && written < 1_000_000
end
check("Process.spawn clears the flag of a pipe it hands to the child", [true, false]) do
  r, w = IO.pipe
  before = r.nonblock?
  pid = spawn("cat > /dev/null", in: r)
  w.close
  Process.wait(pid)
  [before, r.nonblock?]
end

require "socket"

server = TCPServer.new("127.0.0.1", 0)
port = server.addr[1]
check("TCPServer.new opens the socket nonblocking", true) { server.nonblock? }
check("TCPSocket.new opens the socket nonblocking", [true, true]) do
  client = TCPSocket.new("127.0.0.1", port)
  peer = server.accept
  result = [client.nonblock?, peer.nonblock?]
  client.close
  peer.close
  result
end
check("TCPServer#accept waits for a client of another process", "hi") do
  pid = fork do
    IO.select(nil, nil, nil, 0.2)
    client = TCPSocket.new("127.0.0.1", port)
    client.write("hi")
    client.close
    exit!(0)
  end
  peer = server.accept
  data = peer.read
  peer.close
  Process.wait(pid)
  data
end
check("BasicSocket#recv waits for data", "late") do
  client = TCPSocket.new("127.0.0.1", port)
  peer = server.accept
  pid = fork do
    IO.select(nil, nil, nil, 0.2)
    client.write("late")
    exit!(0)
  end
  data = peer.recv(10)
  Process.wait(pid)
  client.close
  peer.close
  data
end
check("BasicSocket#recv_nonblock leaves the socket nonblocking", true) do
  client = TCPSocket.new("127.0.0.1", port)
  peer = server.accept
  client.write("x")
  IO.select([peer])
  peer.recv_nonblock(1)
  result = peer.nonblock?
  client.close
  peer.close
  result
end
server.close
check("UNIXSocket.pair opens both ends nonblocking", [true, true]) do
  a, b = UNIXSocket.pair
  result = [a.nonblock?, b.nonblock?]
  a.close
  b.close
  result
end

require "socket"
def nonblocking(expected, name)
  result = begin; yield({}); rescue IO::WaitReadable => e; [e.class, e.message]; end
  check(name, [[IO::EAGAINWaitReadable, "Resource temporarily unavailable - #{expected} would block"], :wait_readable]) { [result, yield({ exception: false })] }
end
server = TCPServer.new("127.0.0.1", 0)
nonblocking("accept(2)", "TCPServer#accept_nonblock") { |options| server.accept_nonblock(**options) }
client = TCPSocket.new("127.0.0.1", server.addr[1])
IO.select([server], nil, nil, 1)
accepted = server.accept_nonblock
nonblocking("recvfrom(2)", "BasicSocket#recv_nonblock") { |options| accepted.recv_nonblock(1, **options) }
client.write("ab")
IO.select([accepted], nil, nil, 1)
check("BasicSocket#recv_nonblock reads", "ab") { accepted.recv_nonblock(5) }
udp = UDPSocket.new
udp.bind("127.0.0.1", 0)
nonblocking("recvfrom(2)", "UDPSocket#recvfrom_nonblock") { |options| udp.recvfrom_nonblock(1, **options) }
[client, accepted, server, udp].each(&:close)

check("TCPServer#listen queue takes 40 connections", true) do
  waiting_server = TCPServer.new("127.0.0.1", 0)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  clients = Array.new(40) { TCPSocket.new("127.0.0.1", waiting_server.addr[1]) }
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  [*clients, waiting_server].each(&:close)
  elapsed < 0.9
end
check("IO.select in a thread wakes when the data comes", ["x", true]) do
  reader, writer = IO.pipe
  received = nil
  thread = Thread.new do
    IO.select([reader])
    received = [reader.readpartial(1), Process.clock_gettime(Process::CLOCK_MONOTONIC)]
  end
  sleep 0.05
  sent = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  writer.write("x")
  writer.flush
  thread.join
  [reader, writer].each(&:close)
  [received[0], received[1] - sent < 0.5]
end

check_finish
