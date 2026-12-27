require_relative "check"
require "net/http"
require "openssl"
require "rbconfig"

ROOT_FILE = File.join(ENV["TMPDIR"] || "/tmp", "picoruby-core-test-root-#{Process.pid}.pem")
SERVER = IO.popen([ENV.fetch("CRUBY", RbConfig.ruby), File.expand_path("tls_server.rb", __dir__), ROOT_FILE], "r+")
TRUSTED, EXPIRED, OTHER_NAME, SELF_SIGNED = SERVER.gets.split.map(&:to_i)

def fetch(port, host = "localhost", **options)
  http = Net::HTTP.new(host, port, nil)
  http.use_ssl = true
  http.ca_file = ROOT_FILE
  http.open_timeout = 10
  http.read_timeout = 10
  options.each { |name, value| http.public_send("#{name}=", value) }
  http.start { [http.get("/a").body, http.post("/b", "x" * 50_000).body, http.get("/big").body.bytesize] }
rescue OpenSSL::SSL::SSLError => e
  [e.class, e.message.include?("certificate verify failed")]
end

def connect(**parameters)
  context = OpenSSL::SSL::SSLContext.new
  context.set_params(ca_file: ROOT_FILE, **parameters)
  socket = OpenSSL::SSL::SSLSocket.new(TCPSocket.new("127.0.0.1", TRUSTED), context)
  socket.hostname = "localhost"
  socket.sync_close = true
  socket.connect
end

FETCHED = ["GET /a 0", "POST /b 50000", 100_000]
REFUSED = [OpenSSL::SSL::SSLError, true]

check("OpenSSL::SSL::SSLSocket#connect", FETCHED) { fetch(TRUSTED) }
check("OpenSSL::SSL::SSLSocket#connect to an address", FETCHED) { fetch(TRUSTED, "127.0.0.1") }
check("OpenSSL::SSL::SSLSocket#connect to an expired certificate", REFUSED) { fetch(EXPIRED) }
check("OpenSSL::SSL::SSLSocket#connect to a certificate of another name", REFUSED) { fetch(OTHER_NAME) }
check("OpenSSL::SSL::SSLSocket#connect to a self-signed certificate", REFUSED) { fetch(SELF_SIGNED) }
check("OpenSSL::SSL::SSLSocket#connect without the root", REFUSED) { fetch(TRUSTED, ca_file: nil) }
check("OpenSSL::SSL::SSLContext#verify_hostname=", [FETCHED, REFUSED]) { [fetch(OTHER_NAME, verify_hostname: false), fetch(SELF_SIGNED, verify_hostname: false)] }
check("OpenSSL::SSL::SSLContext#verify_mode=", FETCHED) { fetch(SELF_SIGNED, verify_mode: OpenSSL::SSL::VERIFY_NONE) }
check("OpenSSL::SSL::SSLContext#verify_callback=", [FETCHED, REFUSED, REFUSED, true, true]) do
  seen = []
  asked = ->(verified, context) { seen << [verified, context.error == OpenSSL::X509::V_OK, String === context.error_string]; verified }
  accepted = fetch(TRUSTED, verify_callback: asked)
  passed = seen.all? { it == [true, true, true] }
  seen.clear
  [accepted, fetch(EXPIRED, verify_callback: asked), fetch(TRUSTED, verify_callback: ->(*) { false }), passed, seen.include?([false, false, true])]
end
check("OpenSSL::SSL::SSLSocket#post_connection_check", [true, OpenSSL::SSL::SSLError]) do
  socket = connect
  refused = begin
    socket.post_connection_check("other.test")
  rescue OpenSSL::SSL::SSLError => e
    e.class
  end
  [socket.post_connection_check("localhost"), refused]
ensure
  socket&.close
end
check("OpenSSL::Buffering#read", ["HTTP/1.1 200 OK\r\n", "Content-Length: 8", "\r\n", "GET", " /z", " 0", :wait_readable, OpenSSL::SSL::SSLErrorWaitReadable, [true, true]]) do
  socket = connect
  socket.write("GET /z HTTP/1.1\r\n", "\r\n")
  read = [socket.gets, socket.gets("\r\n", chomp: true), socket.gets, socket.read(3), socket.readpartial(3), socket.read_nonblock(9), socket.read_nonblock(5, exception: false)]
  blocked = begin
    socket.read_nonblock(5)
  rescue IO::WaitReadable => e
    e.class
  end
  socket.close
  [*read, blocked, [socket.closed?, socket.io.closed?]]
end
check("OpenSSL::SSL::SSLSocket#connect in threads", [FETCHED] * 3) { Array.new(3) { Thread.new { fetch(TRUSTED) } }.map(&:value) }
def message_of_store(&block) = fetch(TRUSTED, ca_file: nil, cert_store: OpenSSL::X509::Store.new.tap(&block))

check("OpenSSL::X509::Store#add_file", FETCHED) { message_of_store { it.add_file(ROOT_FILE) } }
check("OpenSSL::X509::Store#add_cert", FETCHED) { message_of_store { |store| store.add_cert(OpenSSL::X509::Certificate.new(File.read(ROOT_FILE))) } }
check("OpenSSL::X509::Store#set_default_paths does not trust the root of the test", REFUSED) { message_of_store(&:set_default_paths) }
check("OpenSSL::X509::Store without a certificate", REFUSED) { message_of_store { nil } }
check("OpenSSL::X509::Certificate#to_der and to_pem", [true, true]) do
  root = OpenSSL::X509::Certificate.new(File.read(ROOT_FILE))
  [root.to_pem == File.read(ROOT_FILE), OpenSSL::X509::Certificate.new(root.to_der).to_der == root.to_der]
end
check("OpenSSL::SSL::SSLSocket#peer_cert, ssl_version and sysclose", [true, "TLSv1.2", true]) do
  socket = connect(max_version: OpenSSL::SSL::TLS1_2_VERSION)
  [socket.peer_cert.to_der.bytesize > 100, socket.ssl_version, (socket.sysclose; socket.closed?)]
end
check("OpenSSL::SSL::SSLContext#min_version= and max_version=", FETCHED) { fetch(TRUSTED, min_version: OpenSSL::SSL::TLS1_2_VERSION, max_version: OpenSSL::SSL::TLS1_2_VERSION) }
check("OpenSSL::SSL::SSLSocket#connect_nonblock, write_nonblock and read_nonblock", ["HTTP/1.1 200 OK", :wait_readable, false, false]) do
  context = OpenSSL::SSL::SSLContext.new
  context.set_params(ca_file: ROOT_FILE)
  socket = OpenSSL::SSL::SSLSocket.new(TCPSocket.new("127.0.0.1", TRUSTED), context)
  socket.hostname = "localhost"
  begin
    socket.connect_nonblock
  rescue IO::WaitReadable
    socket.io.wait_readable(10)
    retry
  rescue IO::WaitWritable
    socket.io.wait_writable(10)
    retry
  end
  socket.write_nonblock("GET /z HTTP/1.1\r\n\r\n")
  text = +""
  until text.end_with?("GET /z 0")
    part = socket.read_nonblock(1000, exception: false)
    part == :wait_readable ? socket.io.wait_readable(10) : text << part
  end
  [text.lines(chomp: true).first, socket.read_nonblock(10, exception: false), socket.respond_to?(:sysread_nonblock), socket.respond_to?(:syswrite_nonblock)]
ensure
  socket&.close
  socket&.io&.close unless socket&.io&.closed?
end
observe("OpenSSL::SSL verify modes") { [OpenSSL::SSL::VERIFY_NONE, OpenSSL::SSL::VERIFY_PEER, OpenSSL::SSL::VERIFY_FAIL_IF_NO_PEER_CERT, OpenSSL::SSL::VERIFY_CLIENT_ONCE] }

SERVER.close
File.delete(ROOT_FILE)
check("OpenSSL::VERSION, by which net/smtp finds TLS", true) { Gem::Version.new(OpenSSL::VERSION) >= Gem::Version.new("3") }

check_finish
