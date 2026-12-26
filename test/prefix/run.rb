require "bundler"
require "fileutils"
require "open3"
require "tmpdir"
require_relative "../../lib/bundler/picoruby"

LIMIT = 90
WAITING_THREAD = "Thread.new { Queue.new.pop }; sleep 0.01; exit 3"
GEMFILE = <<~RUBY
  source "https://rubygems.org"
  gem "rack"
  gem "rackup"
  gem "json"
RUBY
PROGRAM = <<~RUBY
  require "bundler/setup"
  require "json"
  require "rack"
  puts JSON.generate(engine: RUBY_ENGINE, status: Rack::MockRequest.new(->(_) { [200, {}, ["ok"]] }).get("/").status)
RUBY

def run(directory, *command)
  output, status = Open3.capture2e(ENVIRONMENT, "timeout", "-s", "KILL", LIMIT.to_s, *command, chdir: directory, unsetenv_others: true)
  [output.strip, status.exitstatus]
end

def check(name, expected, actual)
  matched = expected === actual.first && actual.last == (name.end_with?("(exit 3)") ? 3 : 0)
  puts "#{matched ? "ok" : "NG"} #{name}#{": #{actual.inspect}" unless matched}"
  matched
end

results = Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root, "versions"))
  File.symlink(File.join(root, "versions"), File.join(root, "link"))
  prefix, app = File.join(root, "link", "prefix"), File.join(root, "app")
  cruby = File.join(root, "cruby")
  [app, File.join(root, "home"), cruby].each { FileUtils.mkdir_p(it) }
  %w[ruby gem bundle].each { Bundler::Picoruby.write_file(File.join(cruby, it), "#!/bin/sh\necho CRuby was started\nexit 9\n", 0o755) }
  proxy = ENV.slice(*%w[http_proxy https_proxy HTTP_PROXY HTTPS_PROXY no_proxy NO_PROXY SSL_CERT_FILE])
  ENVIRONMENT = { "HOME" => File.join(root, "home"), "PATH" => [File.join(prefix, "bin"), cruby, "/usr/bin", "/bin"].join(":"), "LANG" => "C.UTF-8", **proxy }.freeze
  Bundler::Picoruby.dir = File.join(root, "picoruby")
  installed = Array.new(2) { Bundler::Picoruby.install([prefix]) }
  File.write(File.join(app, "Gemfile"), GEMFILE)
  File.write(File.join(app, "program.rb"), PROGRAM)
  FileUtils.mkdir_p(File.join(root, "other"))
  File.write(File.join(root, "other", "kept.txt"), "")
  other = Bundler::Picoruby.install([File.join(root, "other")])
  real = File.realpath(prefix)
  version = File.join(real, "lib/ruby/gems", RbConfig::CONFIG.fetch("ruby_version"))

  [
    check("install and install again", "[0, 0]", [installed.inspect, 0]),
    check("install into a directory with other files", "[1, true]", [[other, File.file?(File.join(root, "other", "kept.txt"))].inspect, 0]),
    check("ruby -v", /\Apicoruby /, run(app, "ruby", "-v")),
    check("Gem.dir and RbConfig.ruby", [version, File.join(real, "bin/ruby")].inspect, run(app, "ruby", "-e", "p [Gem.dir, RbConfig.ruby]")),
    check("exit while a thread waits (exit 3)", "", run(app, "ruby", "-e", WAITING_THREAD)),
    check("gem install", /Successfully installed rake-13\.3\.0/, run(app, "gem", "install", "rake", "-v", "13.3.0")),
    check("a command of an installed gem", /13\.3\.0/, run(app, "rake", "--version")),
    check("ruby -S", /13\.3\.0/, run(app, "ruby", "-S", "rake", "--version")),
    check("bundle install", /Bundle complete! 3 Gemfile dependencies/, run(app, "bundle", "install")),
    check("bundle install again", /Bundle complete!/, run(app, "bundle", "install")),
    check("the gems are in the prefix", "1", [Dir.glob(File.join(version, "gems", "rackup-*")).size.to_s, 0]),
    check("ruby with bundler/setup", '{"engine":"mruby","status":200}', run(app, "ruby", "program.rb")),
    check("bundle exec ruby", '{"engine":"mruby","status":200}', run(app, "bundle", "exec", "ruby", "program.rb")),
    check("bundle exec with a command of a gem", /\ARack \d/, run(app, "bundle", "exec", "rackup", "--version")),
    check("a C extension that is not built in", /C extension of bcrypt_pbkdf-1\.1\.1 is not built into PicoRuby/, run(app, "gem", "install", "bcrypt_pbkdf", "-v", "1.1.1"))
  ]
end
puts results.all? ? "PASS prefix" : "FAIL prefix"
exit results.all?
