module SocketNonblock
  def self.define(owner, name, function)
    original = owner.instance_method(name)
    owner.define_method(name) do |*arguments, exception: true|
      original.bind_call(self, *arguments)
    rescue Errno::EAGAIN
      raise IO::EAGAINWaitReadable, "#{function} would block" if exception
      :wait_readable
    end
  end

  define(BasicSocket, :recv_nonblock, "recvfrom(2)")
  define(UDPSocket, :recvfrom_nonblock, "recvfrom(2)")
  define(Socket, :recvfrom_nonblock, "recvfrom(2)")
  [Socket, TCPServer, UNIXServer].each { define(it, :accept_nonblock, "accept(2)") }
end
