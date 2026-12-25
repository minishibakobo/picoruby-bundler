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
observe("OpenSSL::SSL verify modes") { [OpenSSL::SSL::VERIFY_NONE, OpenSSL::SSL::VERIFY_PEER, OpenSSL::SSL::VERIFY_FAIL_IF_NO_PEER_CERT, OpenSSL::SSL::VERIFY_CLIENT_ONCE] }

SERVER.close
File.delete(ROOT_FILE)
check("OpenSSL::VERSION, by which net/smtp finds TLS", true) { Gem::Version.new(OpenSSL::VERSION) >= Gem::Version.new("3") }

check_finish
