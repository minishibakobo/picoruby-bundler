require_relative "../names/gate"
require "fileutils"
require "net/http"
require "open3"
require "socket"
require "tempfile"
require "timeout"
require "tmpdir"
require_relative "../sandbox"
require_relative "../outside"

LIMIT = Integer(ENV["RUN_TIMEOUT"] || 120)
ENGINE = ENV.reject { |name, _| name.match?(/\A(?:BUNDLE|BUNDLER|GEM|RUBY)/) }.merge("PATH" => "#{ARGV.fetch(0)}:#{ENV["PATH"]}", "RAILS_LOG_TO_STDOUT" => nil)

BOX = Sandbox.new(Integer(ARGV.fetch(1)))
PICORUBY, INSIDE, PROCESSES = ARGV.drop(2)
WATCHES = []
at_exit { WATCHES.each(&:join) }
COUNT = Enumerator.produce(1, &:succ)

def started(name, command)
  pid = BOX.pid(name)
  WATCHES << Outside.watch(command.join(" "), BOX.outer(pid), PICORUBY, INSIDE, PROCESSES) if PICORUBY
  pid
end

def run(directory, *command)
  name = "step-#{COUNT.next}"
  Open3.popen2e(ENGINE, *BOX.command(name, directory, *command), unsetenv_others: true, pgroup: true) do |input, output, thread|
    input.close
    started(name, command)
    limiter = Thread.new { sleep(LIMIT) && Process.kill("KILL", -thread.pid) }
    text = output.read
    limiter.kill
    [text, thread.value.exitstatus || "signal #{thread.value.termsig}"]
  end
end

def show(name, result)
  puts "== #{name}: exit #{result.last}", result.first
end

def free_port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }

def serve(directory, *command, port)
  Tempfile.create("server") do |log|
    name = "server"
    pid = Process.spawn(ENGINE, *BOX.command(name, directory, *command, port.to_s), unsetenv_others: true, in: File::NULL, out: log.path, err: [:child, :out], pgroup: true)
    inner = started(name, command)
    begin
      wait_for(port, pid, log.path)
      yield Net::HTTP.start("127.0.0.1", port, read_timeout: LIMIT)
      stopped(BOX.outer(inner), port) if PICORUBY
      BOX.signal("TERM", inner)
      status = Timeout.timeout(LIMIT) { Process.wait2(pid).last }
      puts "== ended by TERM: #{status.termsig.inspect} #{status.exitstatus.inspect}"
    ensure
      Process.kill("KILL", -pid) rescue Errno::ESRCH
      warn "what the server wrote:", File.read(log.path)
    end
  end
end

def stopped(pid, port)
  WATCHES.last.join(LIMIT) || abort("the server is not seen in time")
  Outside.held(pid, INSIDE) do
    answer = Net::HTTP.start("127.0.0.1", port, read_timeout: 3) { |http| http.get("/up").code }
    abort("the server is not PicoRuby: it answers #{answer} while PicoRuby in it is stopped")
  rescue Net::ReadTimeout
    nil
  end
  answer = Net::HTTP.start("127.0.0.1", port, read_timeout: LIMIT) { |http| http.get("/up").code }
  abort("the server answers #{answer} when PicoRuby goes on") unless answer == "200"
end

def wait_for(port, pid, log)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + LIMIT
  loop do
    return TCPSocket.new("127.0.0.1", port).close
  rescue Errno::ECONNREFUSED
    abort("the server ended\n#{File.read(log)}") if Process.wait(pid, Process::WNOHANG)
    abort("the server does not answer\n#{File.read(log)}") if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    sleep 0.1
  end
end

class Client
  attr_reader :body

  def initialize(http, port, places)
    @http, @port, @places, @cookies = http, port, places, {}
  end

  def request(method, path, form = nil, headers = {})
    request = Net::HTTP.const_get(method.capitalize).new(path, headers)
    request["Cookie"] = @cookies.map { |pair| pair.join("=") }.join("; ") if @cookies.any?
    request.set_form_data(form) if form
    response = @http.request(request)
    response.get_fields("Set-Cookie").to_a.each { |cookie| @cookies.store(*cookie[/\A[^;]*/].split("=", 2)) }
    @body = response.body.to_s.dup.force_encoding("UTF-8")
    puts "== #{method} #{path}: #{response.code} #{response["Content-Type"]} #{normalize(response["Location"].to_s)}", normalize(@body)
  end

  def token = @body[/name="authenticity_token" value="([^"]+)"/, 1]

  def normalize(text)
    @places.reduce(text) { |made, (place, name)| made.gsub(place, name) }.gsub(":#{@port}", ":PORT").gsub(/((?:_csrf_token|session_id): &quot;|data-session-id=')[^&']*/, "\\1TOKEN").gsub(/((?:authenticity_token|csrf-token|csp-nonce)" (?:value|content)=")[^"]*/, "\\1TOKEN").gsub(/nonce="[^"]*"/, "nonce=\"NONCE\"").gsub(/\d{4}-\d\d-\d\dT[\d:.]+Z/, "TIME").gsub(/(?<=-)\h{8,64}(?=\.(?:js|css|png|svg))/, "DIGEST")
  end
end

def new_rails_app(work)
  app = File.join(work, "judged")
  if ENV["RAILS_APP"]
    FileUtils.cp_r(ENV["RAILS_APP"], app)
    return app
  end
  output, status = run(work, "rails", "new", app, "--skip-git")
  abort("#{output}\nrails new ended with #{status}") unless status == 0 && !output.match?(/failed to load|aborted|LoadError/)
  puts "== versions", File.read(File.join(app, "Gemfile.lock")).scan(/^ {4}(\S+) \((\d[\d.]*[^-)]*)/).uniq.map { |pair| pair.join(" ") }
  app
end

def steps_of(output) = output.gsub(/\d{14}/, "VERSION").gsub(/[\d.]+m?s\b/, "TIME")

def rails
  Dir.mktmpdir do |work|
    app = new_rails_app(File.realpath(work))
    show("scaffold", run(app, "bin/rails", "generate", "scaffold", "Post", "title", "body:text", "views:integer").then { |output, status| [steps_of(output), status] })
    show("db:prepare", run(app, "bin/rails", "db:prepare").then { |output, status| [steps_of(output), status] })
    output, status = run(app, "bin/rails", "test")
    show("test", [output.lines.grep(/abort|error|failure|\d+ runs,/i).join, status])
    places, = run(app, "ruby", "-e", "turns = 0; turns += 1 while turns < 2_000_000; puts Gem.dir, RbConfig::CONFIG.fetch('rubylibdir')")
    places = places.split("\n").zip(%w[GEMS LIBRARY]).to_h
    port = free_port
    serve(app, "bin/rails", "server", "-b", "127.0.0.1", "-p", port) { |http| use_posts(Client.new(http, port, { app => "APP", **places }), app) }
  end
end

def use_posts(client, app)
  client.request("get", "/up")
  client.request("get", "/")
  client.request("get", "/posts/new")
  client.request("post", "/posts", { "authenticity_token" => client.token, "post[title]" => "一つ目 <b>", "post[body]" => "text\nlines", "post[views]" => "3" })
  client.request("get", "/posts/1")
  client.request("get", "/posts/1/edit")
  client.request("post", "/posts/1", { "_method" => "patch", "authenticity_token" => client.token, "post[title]" => "changed" })
  client.request("get", "/posts/1.json")
  client.request("post", "/posts.json", { "post[title]" => "no token" })
  client.request("get", "/posts")
  client.request("get", "/posts/1")
  client.request("post", "/posts/1", { "_method" => "delete", "authenticity_token" => client.token })
  client.request("get", "/posts.json")
  client.request("get", "/posts/1")
  File.write(File.join(app, "app/views/posts/index.html.erb"), "<p>\n  <%= nil.upcase %>\n</p>\n")
  client.request("get", "/posts")
end

$stdout.sync = true
rails
