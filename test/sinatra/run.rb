require "fileutils"
require "net/http"
require "open3"
require "rbconfig"
require "socket"
require "timeout"

DIR = File.expand_path(__dir__)
ROOT = File.expand_path("../..", DIR)
NOFILE = [256, Process.getrlimit(:NOFILE)[1]]
BOOT_TIMEOUT = (ENV["BOOT_TIMEOUT"] || "60").to_i
PROBE_TIMEOUT = (ENV["RUN_TIMEOUT"] || "120").to_i
LOG_DIR = File.join(ROOT, "test/generated/sinatra")
ENV_BASE = { "BUNDLE_GEMFILE" => File.join(DIR, "Gemfile") }
CONFIG = File.join(DIR, "config.ru")

def free_port
  server = TCPServer.new("127.0.0.1", 0)
  server.addr[1]
ensure
  server&.close
end

def accepting?(port)
  TCPSocket.new("127.0.0.1", port).close
  true
rescue SystemCallError
  false
end

def start_server(name, port, *argv)
  log = File.join(LOG_DIR, "#{name}.log")
  pid = Process.spawn(ENV_BASE, *argv, "-o", "127.0.0.1", "-p", port.to_s, CONFIG, chdir: ROOT, pgroup: true, rlimit_nofile: NOFILE, in: File::NULL, out: log, err: [:child, :out])
  { name: name, port: port, pid: pid, log: log }
end

def wait_until_ready(server)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + BOOT_TIMEOUT
  loop do
    return if accepting?(server[:port])
    raise "#{server[:name]} server exited before accepting connections" if Process.wait(server[:pid], Process::WNOHANG)
    raise "#{server[:name]} server did not accept connections on port #{server[:port]} within #{BOOT_TIMEOUT}s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    sleep 0.2
  end
end

def stop_server(server)
  Process.kill("TERM", -server[:pid])
  Process.wait(server[:pid])
rescue Errno::ESRCH, Errno::ECHILD
  nil
end

def probe(server)
  out, status = nil
  Timeout.timeout(PROBE_TIMEOUT) do
    out, status = Open3.capture2e(RbConfig.ruby, File.join(DIR, "sinatra_probe.rb"), server[:port].to_s, rlimit_nofile: NOFILE)
  end
  raise "probe against #{server[:name]} exited #{status.exitstatus}:\n#{out}" unless status.success?
  out
end

def answer_beside_idle_connection(server)
  idle = TCPSocket.new("127.0.0.1", server[:port])
  Timeout.timeout(PROBE_TIMEOUT) { "beside an idle connection: #{Net::HTTP.get_response(URI("http://127.0.0.1:#{server[:port]}/")).code}\n" }
ensure
  idle&.close
end

def end_by_term(server)
  Process.kill("TERM", server[:pid])
  _, status = Timeout.timeout(PROBE_TIMEOUT) { Process.wait2(server[:pid]) }
  "ended by TERM: signal #{status.termsig.inspect}\n"
end

def normalize(out, port)
  out.gsub(/hello from (?:ruby|mruby) \d+(?:\.\d+)*/, "hello from ENGINE VERSION")
     .gsub(/\\"engine\\":\\"(?:ruby|mruby)\\"/, "\\\"engine\\\":\\\"ENGINE\\\"")
     .gsub("http://127.0.0.1:#{port}/", "http://127.0.0.1:PORT/")
end

def line_diff(a, b)
  la = a.lines(chomp: true)
  lb = b.lines(chomp: true)
  out = []
  [la.size, lb.size].max.times do |i|
    next if la[i] == lb[i]
    out << "line #{i + 1}: cruby=#{la[i].inspect} picoruby=#{lb[i].inspect}"
  end
  out
end

FileUtils.mkdir_p(LOG_DIR)

picoruby_port = free_port
cruby_port = free_port
servers = []
outputs = {}

begin
  servers << start_server("picoruby", picoruby_port, "bundle", "picoruby", "exec", "rackup")
  servers << start_server("cruby", cruby_port, "bundle", "exec", "rackup", "-r", File.join(ROOT, "picoruby/lib/rackup/handler/picoruby.rb"), "-s", "picoruby")
  servers.each { |server| wait_until_ready(server) }
  servers.each { |server| outputs[server[:name]] = normalize(probe(server), server[:port]) + answer_beside_idle_connection(server) + end_by_term(server) }
rescue => e
  puts "FAIL sinatra: #{e.message}"
  servers.each { |server| puts "-- #{server[:name]} server log (#{server[:log]})", File.read(server[:log]) }
  exit 1
ensure
  servers.each { |server| stop_server(server) }
end

EXPECTED = {
  "GET /" => 200, "GET /hello/picoruby" => 200, "POST /echo" => 200, "GET /redirect" => 302, "GET /halt" => 403, "GET /erb/world" => 200,
  "GET /json" => 200, "GET /count" => 200, "GET /static.txt" => 200, "GET /nosuch" => 404, "beside an idle connection" => 200
}.freeze

answered = outputs["cruby"].scan(/^(\S+ \S+) -> (\d+)|^(beside an idle connection): (\d+)/).to_h { |route, code, idle, idle_code| [route || idle, (code || idle_code).to_i] }
diffs = line_diff(outputs["cruby"], outputs["picoruby"])
diffs << "CRuby answered #{answered}, expected #{EXPECTED}" unless answered == EXPECTED
if diffs.empty?
  puts "PASS sinatra: #{outputs["cruby"].lines.size} lines match"
else
  puts "FAIL sinatra"
  puts diffs
  puts "-- CRuby output", outputs["cruby"], "-- PicoRuby output", outputs["picoruby"]
  exit 1
end
