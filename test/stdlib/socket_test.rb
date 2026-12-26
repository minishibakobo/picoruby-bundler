require_relative "check"
require "socket"

check("BasicSocket is a subclass of IO", IO) { BasicSocket.superclass }
check("IPSocket is a subclass of BasicSocket", BasicSocket) { IPSocket.superclass }
check("TCPSocket is a subclass of IPSocket", IPSocket) { TCPSocket.superclass }
check("UDPSocket is a subclass of IPSocket", IPSocket) { UDPSocket.superclass }
check("TCPServer is a subclass of TCPSocket", TCPSocket) { TCPServer.superclass }
check("Socket is a subclass of BasicSocket", BasicSocket) { Socket.superclass }
check("TCPSocket reopened with IPSocket", :reopened) do
  class TCPSocket < IPSocket; end
  :reopened
end
check("IPSocket.getaddress of a numeric address", "127.0.0.1") { IPSocket.getaddress("127.0.0.1") }

server = TCPServer.new("127.0.0.1", 0)
port = server.addr[1]
check("TCPServer is an IO", true) { server.is_a?(IO) }
check("IO.select of a TCPServer without a client", nil) { IO.select([server], nil, nil, 0) }
check("TCPServer#accept after TCPSocket.new", ["ping\n", "pong"]) do
  client = TCPSocket.new("127.0.0.1", port)
  peer = server.accept
  client.write("ping\n")
  line = peer.gets
  peer.write("pong")
  peer.close
  reply = client.read
  client.close
  [line, reply]
end
check("IO.select of a TCPServer with a client", true) do
  client = TCPSocket.new("127.0.0.1", port)
  ready = IO.select([server], nil, nil, 5)
  server.accept.close
  client.close
  ready[0].include?(server)
end
server.close

listener = TCPServer.new("127.0.0.1", 0)
answering = Thread.new { 2.times { peer = listener.accept; peer.write(peer.gets.upcase); peer.close } }
check("Socket.tcp", ["HI\n", true, true]) { socket = Socket.tcp("127.0.0.1", listener.addr[1], connect_timeout: 5); socket.write("hi\n"); answer = socket.gets; socket.close; [answer, socket.closed?, Socket === socket] }
check("Socket.tcp with a block", "YO\n") { Socket.tcp("127.0.0.1", listener.addr[1]) { |socket| socket.write("yo\n"); socket.gets } }
answering.join
closed = listener.addr[1]
listener.close
check_raises("Socket.tcp to a closed port", Errno::ECONNREFUSED) { Socket.tcp("127.0.0.1", closed) }
puts "Socket.tcp to a closed port with connect_timeout: #{begin; Socket.tcp("127.0.0.1", closed, connect_timeout: 5).class; rescue SystemCallError => e; e.class; end}"

check_finish
