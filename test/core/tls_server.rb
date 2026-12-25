require "openssl"
require "socket"

def certificate(name, key, issuer = nil, issuer_key = key, names: nil, lifetime: 3600)
  certificate = OpenSSL::X509::Certificate.new
  certificate.version = 2
  certificate.serial = rand(1..1 << 30)
  certificate.subject = OpenSSL::X509::Name.new([["CN", name]])
  certificate.issuer = (issuer || certificate).subject
  certificate.public_key = key
  certificate.not_before = Time.now - 7200
  certificate.not_after = Time.now + lifetime
  extensions = OpenSSL::X509::ExtensionFactory.new(issuer || certificate, certificate)
  certificate.add_extension(extensions.create_extension("basicConstraints", names ? "CA:FALSE" : "CA:TRUE", true))
  certificate.add_extension(extensions.create_extension("subjectAltName", names)) if names
  certificate.sign(issuer_key, "SHA256")
end

def answer(socket)
  while (line = socket.gets)
    length = 0
    while (header = socket.gets) && header != "\r\n"
      length = header[/\d+/].to_i if header.downcase.start_with?("content-length:")
    end
    body = socket.read(length)
    reply = line.include?("/big") ? "x" * 100_000 : "#{line.split.first(2).join(" ")} #{body.bytesize}"
    socket.write("HTTP/1.1 200 OK\r\nContent-Length: #{reply.bytesize}\r\n\r\n#{reply}")
  end
  socket.close
rescue OpenSSL::SSL::SSLError, SystemCallError, IOError
  nil
end

root_key = OpenSSL::PKey::EC.generate("prime256v1")
root = certificate("root", root_key)
File.write(ARGV[0], root.to_pem)
keys = Array.new(4) { |index| index == 0 ? OpenSSL::PKey::RSA.new(2048) : OpenSSL::PKey::EC.generate("prime256v1") }
certificates = [
  certificate("localhost", keys[0], root, root_key, names: "DNS:localhost,IP:127.0.0.1"),
  certificate("localhost", keys[1], root, root_key, names: "DNS:localhost", lifetime: -60),
  certificate("other.test", keys[2], root, root_key, names: "DNS:other.test"),
  certificate("localhost", keys[3], names: "DNS:localhost")
]
ports = certificates.zip(keys).map do |own, key|
  context = OpenSSL::SSL::SSLContext.new
  context.add_certificate(own, key)
  listener = TCPServer.new("127.0.0.1", 0)
  server = OpenSSL::SSL::SSLServer.new(listener, context)
  Thread.new do
    loop do
      socket = server.accept
      Thread.new { answer(socket) }
    rescue OpenSSL::SSL::SSLError, SystemCallError
      next
    end
  end
  listener.addr[1]
end
puts ports.join(" ")
$stdout.flush
$stdin.read
