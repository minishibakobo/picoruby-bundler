Socket::SOMAXCONN = PosixNative::SOMAXCONN unless Socket.const_defined?(:SOMAXCONN)

module ServerBacklog
  def initialize(*)
    super
    listen(Socket::SOMAXCONN)
  end
end

TCPServer.prepend(ServerBacklog)
UNIXServer.prepend(ServerBacklog)
