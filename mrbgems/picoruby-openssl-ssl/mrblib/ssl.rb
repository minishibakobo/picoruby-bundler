module OpenSSL
  module X509
    DEFAULT_CERT_FILES = %w[/etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt /etc/ssl/cert.pem]

    V_OK = 0
    V_ERR_CERT_HAS_EXPIRED = 10
    V_ERR_CERT_NOT_YET_VALID = 9
    V_ERR_CERT_REJECTED = 28
    V_ERR_CERT_UNTRUSTED = 27
    V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT = 18
    V_ERR_INVALID_CA = 79
    V_ERR_INVALID_PURPOSE = 26
    V_ERR_SELF_SIGNED_CERT_IN_CHAIN = 19
    V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY = 20
    V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE = 21

    StoreContext = Struct.new(:error, :error_string, :current_cert) do
      def error_depth = 0
    end

    class StoreError < OpenSSLError
    end

    class CertificateError < OpenSSLError
    end

    class Certificate
      def initialize(source)
        @source = source.respond_to?(:read) ? source.read : source
      end

      def to_der
        return @source unless @source.include?("-----BEGIN CERTIFICATE-----")
        @source.split("-----BEGIN CERTIFICATE-----")[1].split("-----END CERTIFICATE-----")[0].unpack("m")[0]
      end

      def to_pem
        return @source if @source.include?("-----BEGIN CERTIFICATE-----")
        "-----BEGIN CERTIFICATE-----\n#{[@source].pack("m")}-----END CERTIFICATE-----\n"
      end
      alias to_s to_pem
    end

    class Store
      attr_reader :roots

      def initialize
        @roots = TLSNative::Roots.new
      end

      def add_file(path)
        @roots.add(File.open(path, "r") { |file| file.read })
        self
      rescue TLSNative::Error, SystemCallError => e
        raise StoreError, e.message
      end

      def add_path(path)
        Dir.entries(path).each { |name| add_file(File.join(path, name)) if name.end_with?(".pem", ".crt", ".0") }
        self
      end

      def add_cert(certificate)
        @roots.add(certificate.to_pem)
        self
      rescue TLSNative::Error => e
        raise StoreError, e.message
      end

      def set_default_paths
        named = ENV["SSL_CERT_FILE"]
        path = named && !named.empty? ? named : DEFAULT_CERT_FILES.find { |file| File.exist?(file) }
        add_file(path) if path
        nil
      end
    end
  end

  module SSL
    VERIFY_NONE = 0
    VERIFY_PEER = 1
    VERIFY_FAIL_IF_NO_PEER_CERT = 2
    VERIFY_CLIENT_ONCE = 4
    TLS1_VERSION = 0x0301
    TLS1_1_VERSION = 0x0302
    TLS1_2_VERSION = 0x0303
    TLS1_3_VERSION = 0x0304

    class SSLError < OpenSSLError
    end

    class SSLErrorWaitReadable < SSLError
      include IO::WaitReadable
    end

    class SSLErrorWaitWritable < SSLError
      include IO::WaitWritable
    end

    class Session
    end

    class SSLContext
      SESSION_CACHE_OFF = 0
      SESSION_CACHE_CLIENT = 1
      SESSION_CACHE_NO_INTERNAL_STORE = 512

      attr_accessor :ca_file, :ca_path, :cert_store, :verify_mode, :verify_hostname, :verify_callback, :timeout, :session_cache_mode, :options
      attr_reader :min_version, :max_version

      def initialize(_version = nil)
        @verify_mode = nil
        @verify_hostname = nil
        @default_store = nil
      end

      def set_params(params = {})
        @verify_mode = VERIFY_PEER
        @verify_hostname = true
        params.each { |name, value| send("#{name}=", value) }
        params
      end

      def min_version=(version)
        @min_version = version
        __check_versions
      end

      def max_version=(version)
        @max_version = version
        __check_versions
      end

      %w[cert key ciphers alpn_protocols extra_chain_cert client_cert_cb ssl_version verify_depth].each do |name|
        define_method("#{name}=") do |value|
          raise NotImplementedError, "OpenSSL::SSL::SSLContext##{name}= is not in picoruby-openssl-ssl" unless value.nil?
        end
      end

      def __roots
        return nil if @verify_mode.nil? || @verify_mode == VERIFY_NONE
        return @cert_store.roots if @cert_store && !@ca_file && !@ca_path
        @default_store ||= __build_store
        @default_store.roots
      end

      private

      def __build_store
        store = X509::Store.new
        store.add_file(@ca_file) if @ca_file
        store.add_path(@ca_path) if @ca_path
        store.set_default_paths unless @ca_file || @ca_path
        store
      end

      def __check_versions
        first = __version_number(@min_version)
        last = __version_number(@max_version)
        return if (first.nil? || first <= TLS1_2_VERSION) && (last.nil? || last >= TLS1_2_VERSION)
        raise SSLError, "TLS 1.2 is the only version of picoruby-openssl-ssl"
      end

      def __version_number(version)
        return version if version.nil? || version.is_a?(Integer)
        {"TLS1" => TLS1_VERSION, "TLS1_1" => TLS1_1_VERSION, "TLS1_2" => TLS1_2_VERSION, "TLS1_3" => TLS1_3_VERSION}.fetch(version.to_s) do
          raise ArgumentError, "unrecognized version #{version.inspect}"
        end
      end
    end
  end

  module Buffering
    BLOCK_SIZE = 16 * 1024

    attr_accessor :sync

    def read(length = nil, buffer = nil)
      return __replace(buffer, "") if length == 0
      until @eof || (length && @rbuffer.bytesize >= length)
        __fill
      end
      return __replace(buffer, __take(@rbuffer.bytesize)) unless length
      if @rbuffer.empty?
        buffer.clear if buffer
        return nil
      end
      __replace(buffer, __take(length))
    end

    def readpartial(length, buffer = nil)
      return __replace(buffer, "") if length == 0
      __fill if @rbuffer.empty?
      raise EOFError, "end of file reached" if @rbuffer.empty?
      __replace(buffer, __take(length))
    end

    def read_nonblock(length, buffer = nil, exception: true)
      return __replace(buffer, "") if length == 0
      if @rbuffer.empty?
        bytes = sysread_nonblock(length, nil, exception: exception)
        return bytes unless bytes.is_a?(String)
        return __replace(buffer, bytes)
      end
      __replace(buffer, __take(length))
    end

    def gets(separator = $/, limit = nil, chomp: false)
      if separator.is_a?(Integer)
        limit = separator
        separator = $/
      end
      return read if separator.nil? && limit.nil?
      index = nil
      until @eof || (separator && (index = @rbuffer.byteindex(separator))) || (limit && @rbuffer.bytesize >= limit)
        __fill
      end
      index ||= @rbuffer.byteindex(separator) if separator
      size = index ? index + separator.bytesize : @rbuffer.bytesize
      size = limit if limit && limit < size
      return nil if @rbuffer.empty?
      line = __take(size)
      chomp && separator ? line.chomp(separator) : line
    end

    def readline(*args, chomp: false) = gets(*args, chomp: chomp) || raise(EOFError, "end of file reached")

    def each(separator = $/)
      while (line = gets(separator))
        yield line
      end
      self
    end
    alias each_line each

    def getc = read(1)

    def eof?
      __fill if @rbuffer.empty? && !@eof
      @rbuffer.empty?
    end
    alias eof eof?

    def write(*strings)
      strings.inject(0) do |total, string|
        bytes = string.to_s.b
        offset = 0
        offset += syswrite(bytes.byteslice(offset, bytes.bytesize - offset)) while offset < bytes.bytesize
        total + offset
      end
    end

    def write_nonblock(string, exception: true) = syswrite_nonblock(string.to_s.b, exception: exception)

    def <<(string)
      write(string)
      self
    end

    def print(*strings)
      write(*strings)
      nil
    end

    def puts(*strings)
      strings = [""] if strings.empty?
      strings.flatten.each { |string| write(string.to_s.end_with?("\n") ? string : "#{string}\n") }
      nil
    end

    def flush = self

    def close
      sysclose
      nil
    end

    private

    def __fill
      @rbuffer << sysread(BLOCK_SIZE)
    rescue EOFError
      @eof = true
    end

    def __take(length)
      bytes = @rbuffer.byteslice(0, length)
      @rbuffer = @rbuffer.byteslice(bytes.bytesize, @rbuffer.bytesize - bytes.bytesize)
      bytes
    end

    def __replace(buffer, bytes)
      bytes = bytes.b
      buffer ? buffer.replace(bytes) : bytes
    end
  end

  module SSL
    class SSLSocket
      include Buffering

      attr_reader :io, :context, :hostname
      attr_accessor :sync_close, :session
      alias to_io io

      def self.open(host, port, context: SSLContext.new) = new(TCPSocket.new(host, port), context)

      def initialize(io, context = SSLContext.new)
        @io = io
        @context = context
        @hostname = nil
        @sync = true
        @sync_close = false
        @rbuffer = "".b
        @eof = false
        @native = nil
        @established = false
      end

      def hostname=(name)
        raise SSLError, "the hostname is set after the handshake began" if @native
        @hostname = name
      end

      def connect
        __wait { connect_nonblock(exception: false) }
      end

      def connect_nonblock(exception: true)
        @native ||= TLSNative::Session.new(@io.fileno, @context.__roots, @hostname, @context.verify_hostname ? true : false)
        result = __native(exception) { __handshake }
        return result unless result == true
        @established = true
        self
      end

      def __handshake
        result = @native.handshake
        return result unless result == true && @context.verify_callback && @context.__roots
        return result if @context.verify_callback.call(true, X509::StoreContext.new(X509::V_OK, "ok", peer_cert))
        raise TLSNative::Error, "certificate verify failed (the verify_callback refused the certificate)"
      rescue TLSNative::Error => error
        reason = error.message[/\Acertificate verify failed \((?!the verify_callback)(.*)\)\z/m, 1]
        @context.verify_callback&.call(false, X509::StoreContext.new(X509::V_ERR_CERT_UNTRUSTED, reason, nil)) if reason
        raise
      end
      private :__handshake

      def sysread(length, buffer = nil)
        bytes = __wait { __native(false) { __session.read(length) } }
        raise EOFError, "end of file reached" unless bytes
        buffer ? buffer.replace(bytes.b) : bytes.b
      end

      def sysread_nonblock(length, buffer = nil, exception: true)
        bytes = __native(exception) { __session.read(length) }
        return bytes if bytes.is_a?(Symbol)
        if bytes.nil?
          raise EOFError, "end of file reached" if exception
          return nil
        end
        buffer ? buffer.replace(bytes.b) : bytes.b
      end

      def syswrite(string) = __wait { __native(false) { __session.write(string) } }

      def syswrite_nonblock(string, exception: true) = __native(exception) { __session.write(string) }

      private :sysread_nonblock, :syswrite_nonblock

      def sysclose
        return if closed?
        @native.close_notify if @established
        @native = nil
        @closed = true
        @io.close if @sync_close && !@io.closed?
        nil
      end

      def closed? = @closed || @io.closed?

      def pending = @native ? @native.pending : 0

      def post_connection_check(name)
        return true if __session.named?(name)
        raise SSLError, "hostname \"#{name}\" does not match the server certificate"
      end

      def peer_cert
        der = @native&.peer_der
        der && X509::Certificate.new(der)
      end

      def ssl_version = @established ? @native.version : nil

      def cipher = @established ? [@native.cipher, @native.version, 0, 0] : nil

      def alpn_protocol = nil

      def session_reused? = false

      def fileno = @io.fileno

      def addr = @io.addr

      def peeraddr = @io.peeraddr

      def setsockopt(*args) = @io.setsockopt(*args)

      def getsockopt(*args) = @io.getsockopt(*args)

      def do_not_reverse_lookup=(value)
        @io.do_not_reverse_lookup = value
      end

      private

      def __session
        raise IOError, "closed stream" if closed?
        raise SSLError, "SSL session is not started yet" unless @established
        @native
      end

      def __native(exception)
        result = yield
        return result unless exception && result.is_a?(Symbol)
        raise SSLErrorWaitReadable, "read would block" if result == :wait_readable
        raise SSLErrorWaitWritable, "write would block"
      rescue TLSNative::Error => e
        raise SSLError, e.message
      end

      def __wait
        loop do
          case (result = yield)
          when :wait_readable then IO.select([@io])
          when :wait_writable then IO.select(nil, [@io])
          else return result
          end
        end
      end
    end
  end
end
