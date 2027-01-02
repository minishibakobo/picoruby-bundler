require "digest"
require "rubygems/package"
require "socket"

class Index
  SOURCE = "https://rubygems.org/"

  def self.open(*directories)
    server = TCPServer.new("127.0.0.1", 0)
    index = new(directories)
    thread = Thread.new { loop { Thread.new(server.accept) { |socket| index.answer(socket) } } }
    yield("---\nBUNDLE_MIRROR__#{SOURCE.upcase.gsub(".", "__")}: \"http://127.0.0.1:#{server.addr[1]}/\"\n", "http://127.0.0.1:#{server.addr[1]}/")
  ensure
    thread&.kill
    server&.close
  end

  def initialize(directories)
    @files = directories.flat_map { |directory| Dir.glob(File.join(directory, "*.gem")) }.to_h { |file| ["/gems/#{File.basename(file)}", file] }.sort.to_h
  end

  def answer(socket)
    method, path = socket.gets.to_s.split
    nil until socket.gets.to_s.strip.empty?
    body = @files[path] ? File.binread(@files[path]) : texts[path]
    socket.write("HTTP/1.1 #{body ? "200 OK" : "404 Not Found"}\r\nContent-Length: #{body.to_s.bytesize}\r\nConnection: close\r\n\r\n", method == "HEAD" ? "" : body.to_s)
  rescue SystemCallError
    nil
  ensure
    socket.close
  end

  private

  def texts
    @texts ||= begin
      kept = @files.values.map { |file| [Gem::Package.new(file).spec, Digest::SHA256.file(file).hexdigest] }.group_by { |spec, _| spec.name }
      told = kept.to_h { |name, list| ["/info/#{name}", "---\n#{list.map { |spec, sum| line(spec, sum) }.join}"] }
      versions = kept.map { |name, list| "#{name} #{list.map { |spec, _| numbered(spec) }.join(",")} #{Digest::MD5.hexdigest(told["/info/#{name}"])}\n" }
      whole = kept.values.flatten(1).to_h { |spec, _| ["/quick/Marshal.4.8/#{spec.full_name}.gemspec.rz", Gem.deflate(Marshal.dump(spec))] }
      told.merge(whole, "/versions" => "created_at: 1970-01-01T00:00:00Z\n---\n#{versions.join}", "/names" => "---\n#{kept.keys.map { |name| "#{name}\n" }.join}")
    end
  end

  def line(spec, sum)
    needs = spec.runtime_dependencies.map { |one| "#{one.name}:#{asked(one.requirement)}" }
    "#{numbered(spec)} #{needs.join(",")}|checksum:#{sum},ruby:#{asked(spec.required_ruby_version)},rubygems:#{asked(spec.required_rubygems_version)}\n"
  end

  def numbered(spec) = [spec.version, (spec.platform unless spec.platform == Gem::Platform::RUBY)].compact.join("-")

  def asked(requirement) = requirement.as_list.join("&")
end
