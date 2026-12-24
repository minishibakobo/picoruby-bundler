require "socket"
require "rackup/handler"

module Rackup
  module Handler
    class Picoruby
      STATUS_TEXT = {
        100 => "Continue", 101 => "Switching Protocols",
        200 => "OK", 201 => "Created", 202 => "Accepted", 204 => "No Content", 206 => "Partial Content",
        301 => "Moved Permanently", 302 => "Found", 303 => "See Other", 304 => "Not Modified",
        307 => "Temporary Redirect", 308 => "Permanent Redirect",
        400 => "Bad Request", 401 => "Unauthorized", 403 => "Forbidden", 404 => "Not Found",
        405 => "Method Not Allowed", 406 => "Not Acceptable", 408 => "Request Timeout",
        409 => "Conflict", 410 => "Gone", 413 => "Content Too Large", 415 => "Unsupported Media Type",
        422 => "Unprocessable Content", 429 => "Too Many Requests",
        500 => "Internal Server Error", 501 => "Not Implemented", 502 => "Bad Gateway",
        503 => "Service Unavailable", 504 => "Gateway Timeout"
      }

      class Input
        def initialize(string)
          @string = string
          @position = 0
        end

        def read(length = nil, buffer = nil)
          size = @string.bytesize
          if length.nil?
            data = @string.byteslice(@position, size - @position) || String.new
            @position = size
          else
            return String.new if length == 0
            return nil if @position >= size
            data = @string.byteslice(@position, length)
            @position += data.bytesize
          end
          buffer ? buffer.replace(data) : data
        end

        def gets
          size = @string.bytesize
          return nil if @position >= size
          index = @position
          index += 1 while index < size && @string.getbyte(index) != 10
          stop = index < size ? index + 1 : size
          line = @string.byteslice(@position, stop - @position)
          @position = stop
          line
        end

        def each
          while (line = gets)
            yield line
          end
        end

        def rewind
          @position = 0
          0
        end

        def close = nil
      end

      def self.run(app, **options)
        host = options[:Host] || options[:BindAddress]
        port = (options[:Port] || 8080).to_i
        @server = TCPServer.new(host, port)
        yield @server if block_given?
        serve(@server, app, host, port)
      end

      def self.shutdown
        server = @server
        @server = nil
        server.close if server && !server.closed?
      end

      def self.valid_options
        {
          "Host=HOST" => "Hostname to listen on (default: localhost)",
          "Port=PORT" => "Port to listen on (default: 8080)"
        }
      end

      STOP_TIMEOUT = 5

      STOP_TIMEOUT = 5

      def self.serve(server, app, host, port)
        requests = Queue.new
        connections = {}
        acceptor = Thread.new { accept(server, requests, connections, host, port) }
        while (env, reply = requests.pop)
          reply << response(env, *call_app(app, env))
        end
      ensure
        acceptor&.kill
        server.close unless server.closed?
        finish(requests, connections, app)
      end

      def self.accept(server, requests, connections, host, port)
        while true
          IO.select([server])
          Thread.new(server.accept) { answer(it, requests, connections, host, port) }
        end
      rescue IOError
        requests << nil
      end

      def self.answer(client, requests, connections, host, port)
        env = read_request(client, host, port)
        return unless env
        connections[client] = true
        hijacked = false
        env["rack.hijack?"] = true
        env["rack.hijack"] = -> do
          hijacked = true
          env["rack.hijack_io"] = client
        end
        reply = Queue.new
        requests << [env, reply]
        written = reply.pop
        client.write(written) unless hijacked
      rescue SystemCallError, IOError => e
        $stderr.puts "#{e.class}: #{e.message}"
      ensure
        connections.delete(client)
        client.close unless hijacked || client.closed?
      end

      def self.finish(requests, connections, app)
        limit = Process.clock_gettime(Process::CLOCK_MONOTONIC) + STOP_TIMEOUT
        until connections.empty? || Process.clock_gettime(Process::CLOCK_MONOTONIC) > limit
          env, reply = requests.pop unless requests.empty?
          reply ? reply << response(env, *call_app(app, env)) : sleep(0.005)
          reply = nil
        end
      end

      def self.call_app(app, env)
        app.call(env)
      rescue StandardError => e
        $stderr.puts "#{e.class}: #{e.message}"
        (e.backtrace || []).each { $stderr.puts "  #{it}" }
        [500, { "content-type" => "text/plain" }, ["Internal Server Error"]]
      end

      def self.read_request(client, host, port)
        request_line = client.gets("\r\n")
        return nil if request_line.nil?
        method, target, protocol = request_line.chomp.split(" ", 3)
        return nil if method.nil? || target.nil?

        env = {
          "REQUEST_METHOD" => method,
          "SCRIPT_NAME" => "",
          "SERVER_PROTOCOL" => protocol || "HTTP/1.1",
          "SERVER_NAME" => host || "localhost",
          "SERVER_PORT" => port.to_s,
          "REMOTE_ADDR" => client.peeraddr[3].to_s
        }
        path, query = target.split("?", 2)
        env["PATH_INFO"] = path
        env["QUERY_STRING"] = query || ""

        while true
          line = client.gets("\r\n")
          break if line.nil?
          line = line.chomp
          break if line.empty?
          name, value = line.split(":", 2)
          next if value.nil?
          key = name.strip.upcase.tr("-", "_")
          key = "HTTP_#{key}" unless key == "CONTENT_TYPE" || key == "CONTENT_LENGTH"
          value = value.strip
          env[key] = env.key?(key) ? "#{env[key]},#{value}" : value
        end

        if env["HTTP_HOST"]
          server_name, server_port = env["HTTP_HOST"].split(":", 2)
          env["SERVER_NAME"] = server_name
          env["SERVER_PORT"] = server_port if server_port
        end

        length = env["CONTENT_LENGTH"].to_i
        body = length > 0 ? (client.read(length) || String.new) : String.new
        env["rack.input"] = Input.new(body)
        env["rack.errors"] = $stderr
        env["rack.url_scheme"] = "http"
        env["rack.multithread"] = false
        env["rack.multiprocess"] = false
        env["rack.run_once"] = false
        env
      end

      def self.response(env, status, headers, body)
        payload = String.new
        if body.respond_to?(:to_path)
          payload << File.read(body.to_path)
        else
          body.each { payload << it.to_s }
        end
        body.close if body.respond_to?(:close)

        status = status.to_i
        head = String.new
        head << "HTTP/1.1 #{status} #{STATUS_TEXT.fetch(status, "Unknown")}\r\n"
        has_length = false
        headers.each do |name, value|
          name = name.to_s
          next if name.start_with?("rack.")
          has_length = true if name.downcase == "content-length"
          items = value.is_a?(Array) ? value : value.to_s.split("\n")
          items.each { head << "#{name}: #{it}\r\n" }
        end
        unless has_length || status < 200 || status == 204 || status == 304
          head << "content-length: #{payload.bytesize}\r\n"
        end
        head << "connection: close\r\n\r\n"

        env["REQUEST_METHOD"] == "HEAD" ? head : head.b << payload.b
      end
    end

    register :picoruby, Picoruby
  end
end
