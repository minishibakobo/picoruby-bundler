class Socket
  def self.tcp(host, port, local_host = nil, local_port = nil, connect_timeout: nil, resolv_timeout: nil, open_timeout: nil, **)
    failure = SocketError.new("no address for #{host}")
    Addrinfo.getaddrinfo(host, port, nil, SOCK_STREAM).each do |address|
      socket = new(address.afamily, SOCK_STREAM, 0)
      begin
        socket.bind(Addrinfo.getaddrinfo(local_host, local_port || 0, address.afamily, SOCK_STREAM)[0].to_sockaddr) if local_host || local_port
        socket.__connect_within(address.to_sockaddr, connect_timeout || open_timeout)
      rescue SystemCallError, IO::TimeoutError => error
        socket.close
        failure = error
        next
      end
      return socket unless block_given?
      begin
        return yield(socket)
      ensure
        socket.close
      end
    end
    raise failure
  end

  def __connect_within(sockaddr, seconds)
    return connect(sockaddr) unless seconds
    begin
      __coio_connect(sockaddr)
    rescue Errno::EINPROGRESS, Errno::EAGAIN
      raise Errno::ETIMEDOUT, "user specified timeout" unless IO.select(nil, [self], nil, seconds)
      failure = getsockopt(SOL_SOCKET, SO_ERROR).int
      raise SystemCallError.new(nil, failure) unless failure == 0
      begin
        __coio_connect(sockaddr)
      rescue Errno::EISCONN
        0
      end
    end
  end
end

class Socket::Option
  def unpack(template) = data.unpack(template)
end
