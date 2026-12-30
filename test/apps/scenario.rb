require "fileutils"
require "json"
require "net/http"
require "open3"
require "socket"
require "tempfile"
require "timeout"
require "tmpdir"

APPS = __dir__
LIMIT = Integer(ENV["RUN_TIMEOUT"] || 120)
ENGINE = ENV.reject { |name, _| name.match?(/\A(?:BUNDLE|BUNDLER|GEM|RUBY)/) }.merge("PATH" => "#{ARGV.fetch(0)}:#{ENV["PATH"]}", "RAILS_LOG_TO_STDOUT" => nil)

def run(directory, *command, environment: {}, input: "")
  output, status = Open3.capture2e(ENGINE.merge(environment), "timeout", "-s", "KILL", LIMIT.to_s, *command, chdir: directory, unsetenv_others: true, stdin_data: input)
  [output, status.exitstatus || "signal #{status.termsig}"]
end

def run!(...)
  output, status = run(...)
  status == 0 or abort("#{output}\nexit #{status}")
  output
end

def show(name, result)
  puts "== #{name}: exit #{result.last}", result.first
end

def free_port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }

def serve(directory, *command, port)
  Tempfile.create("server") do |log|
    pid = Process.spawn(ENGINE, *command, port.to_s, chdir: directory, unsetenv_others: true, in: File::NULL, out: log.path, err: [:child, :out], pgroup: true)
    begin
      wait_for(port, pid, log.path)
      yield Net::HTTP.start("127.0.0.1", port, read_timeout: LIMIT)
      Process.kill("TERM", pid)
      status = Timeout.timeout(LIMIT) { Process.wait2(pid).last }
      puts "== ended by TERM: #{status.termsig.inspect} #{status.exitstatus.inspect}"
    ensure
      Process.kill("KILL", -pid) rescue Errno::ESRCH
    end
  end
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

  def initialize(http, port)
    @http, @port, @cookies = http, port, {}
  end

  def request(method, path, form = nil, headers = {})
    request = Net::HTTP.const_get(method.capitalize).new(path, headers)
    request["Cookie"] = @cookies.map { |pair| pair.join("=") }.join("; ") if @cookies.any?
    request.set_form_data(form) if form
    response = @http.request(request)
    response.get_fields("Set-Cookie").to_a.each { |cookie| @cookies.store(*cookie[/\A[^;]*/].split("=", 2)) }
    @body = response.body.to_s.dup.force_encoding("UTF-8")
    puts "== #{method} #{path}: #{response.code} #{response["Content-Type"]} #{normalize(response["Location"].to_s)}", (normalize(@body) if response.is_a?(Net::HTTPSuccess) && path != "/")
  end

  def token = @body[/name="authenticity_token" value="([^"]+)"/, 1]

  def normalize(text)
    text.gsub(":#{@port}", ":PORT").gsub(/((?:authenticity_token|csrf-token|csp-nonce)" (?:value|content)=")[^"]*/, "\\1TOKEN").gsub(/nonce="[^"]*"/, "nonce=\"NONCE\"").gsub(/\d{4}-\d\d-\d\dT[\d:.]+Z/, "TIME").gsub(/(?<=-)\h{8,64}(?=\.(?:js|css|png|svg))/, "DIGEST")
  end
end

def gem_scripts(name)
  show(name, run(File.join(APPS, "gems"), "bundle", "exec", "ruby", "#{name}.rb"))
end

def installs
  Dir.mktmpdir do |work|
    File.write(File.join(work, "Gemfile"), "source \"https://rubygems.org\"\ngem \"rack\"\ngem \"rbtree\"\n")
    settings = { "BUNDLE_PATH" => File.join(work, "gems") }
    output, status = run(work, "bundle", "install", environment: settings)
    show("bundle install", [output[/^Bundle complete!/].to_s, status])
    show("bundle exec", run(work, "bundle", "exec", "ruby", "-e", "require 'rack'; require 'rbtree'; p Rack::Utils.parse_query('a=1&b=2'), RBTree[2, 1, 1, 0].keys", environment: settings))
    output, status = run(work, "gem", "install", "rbtree", "--install-dir", File.join(work, "home"))
    show("gem install", [output[/^Successfully installed rbtree/].to_s, status])
  end
end

def rubicure
  directory = File.join(APPS, "rubicure")
  show("precure.rb", run(directory, "bundle", "exec", "ruby", File.expand_path("../../examples/rubicure/precure.rb", APPS)))
end

def mcp
  call = ->(id, method, params) { { jsonrpc: "2.0", id: id, method: method, params: params } }
  messages = [
    call.(1, "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "judge", version: "1" } }), { jsonrpc: "2.0", method: "notifications/initialized" },
    call.(2, "tools/list", {}), call.(3, "tools/call", { name: "greet", arguments: { name: "PicoRuby", times: 2 } }), call.(4, "tools/call", { name: "break", arguments: {} }),
    call.(5, "tools/call", { name: "greet", arguments: {} }), call.(6, "nonesuch", {}), call.(7, "ping", {})
  ]
  show("server.rb", run(File.join(APPS, "mcp"), "bundle", "exec", "ruby", "server.rb", input: messages.map { |message| "#{JSON.generate(message)}\n" }.join))
end

def framework(*command, results, summary)
  output, status = run(File.join(APPS, "frameworks"), "bundle", "exec", *command)
  abort(output) unless output.match?(summary)
  puts output.scan(results).sort.map(&:inspect), output[summary], "exit #{status}"
end

def minitest = framework("ruby", "minitest_sample.rb", "--seed", "1", "--verbose", /^(\S+#\S+) = [\d.]+ s = (\S)$/, /^\d+ runs, .*$/)

def test_unit = framework("ruby", "test_unit_sample.rb", "--verbose=verbose", /^  (test_\w+):\t+(\S)/, /^\d+ tests, .*$/)

def rspec = framework("rspec", "rspec_sample_spec.rb", "--seed", "1", "--format", "documentation", /^  (passes|fails)( \(FAILED - \d+\))?$/, /^\d+ examples?, .*$/)

def sinatra
  directory, port = File.join(APPS, "sinatra"), free_port
  serve(directory, "bundle", "exec", "rackup", "-o", "127.0.0.1", "-p", port) do |http|
    client = Client.new(http, port)
    %w[/ /hello/picoruby /redirect /halt /erb/world /json /count /count /count /static.txt /nosuch].each { |path| client.request("get", path) }
    client.request("post", "/echo", { message: "posted" })
    idle = TCPSocket.new("127.0.0.1", port)
    puts "== beside an idle connection: #{Net::HTTP.get_response(URI("http://127.0.0.1:#{port}/")).code}"
    idle.close
  end
end

def new_rails_app(work)
  app = File.join(work, "judged")
  if ENV["RAILS_APP"]
    FileUtils.cp_r(ENV["RAILS_APP"], app)
    return app
  end
  output, status = run(work, "rails", "new", app, "--skip-git")
  abort(output) unless status == 0 && !output.match?(/failed to load|aborted|LoadError/)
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
    port = free_port
    serve(app, "bin/rails", "server", "-b", "127.0.0.1", "-p", port) { |http| use_posts(Client.new(http, port)) }
  end
end

def use_posts(client)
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
end

$stdout.sync = true
name = ARGV.fetch(1)
File.file?(File.join(APPS, "gems", "#{name}.rb")) ? gem_scripts(name) : send(name.tr("-", "_"))
