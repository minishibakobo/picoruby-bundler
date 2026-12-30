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
PLUGIN = "plugin \"bundler-picoruby\", path: #{File.expand_path("../..", __dir__).inspect}\n"
EXTENSION_GEM = {
  "probe.gemspec" => "Gem::Specification.new(\"probe\", \"1.0.0\") do |spec|\n  spec.summary = spec.author = \"probe\"\n  spec.files = [\"lib/probe.rb\"]\n  spec.extensions = [\"ext/probe/extconf.rb\"]\nend\n",
  "ext/probe/extconf.rb" => "require \"mkmf\"\ncreate_makefile(\"probe/probe\")\n",
  "ext/probe/probe.c" => "#include <ruby.h>\nstatic VALUE answer(VALUE self) { return INT2FIX(42); }\nvoid Init_probe(void) { rb_define_singleton_method(rb_define_module(\"Probe\"), \"answer\", answer, 0); }\n",
  "lib/probe.rb" => "require \"probe/probe\"\n"
}.freeze

def make_repository(directory, files)
  files.each do |name, content|
    FileUtils.mkdir_p(File.dirname(File.join(directory, name)))
    File.write(File.join(directory, name), content)
  end
  git = ["git", "-C", directory, "-c", "user.name=probe", "-c", "user.email=probe@example.com", "-c", "commit.gpgsign=false"]
  [%w[init --quiet], %w[add .], %w[commit --quiet -m probe]].each { system(*git, *it, exception: true) }
end

def files(directory)

  Dir.glob("**/*", base: directory).select { File.file?(File.join(directory, it)) }.to_h { [it, File.binread(File.join(directory, it)).gsub(directory.b, "PREFIX".b)] }
end

def run(directory, *command, environment: {})
  output, status = Open3.capture2e(ENVIRONMENT.merge(environment), "timeout", "-s", "KILL", LIMIT.to_s, *command, chdir: directory, unsetenv_others: true)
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
  ENV["PICORUBY"] = File.expand_path(ENV.fetch("PICORUBY"))
  installed = Array.new(2) { Bundler::Picoruby.install([prefix]) }
  File.write(File.join(app, "Gemfile"), GEMFILE)
  File.write(File.join(app, "program.rb"), PROGRAM)
  FileUtils.mkdir_p(File.join(root, "other"))
  File.write(File.join(root, "other", "kept.txt"), "")
  other = Bundler::Picoruby.install([File.join(root, "other")])
  real = File.realpath(prefix)
  made = files(real)
  maker, again = File.join(root, "maker"), File.join(File.realpath(root), "again")
  FileUtils.mkdir_p(maker)
  File.write(File.join(maker, "Gemfile"), "source \"https://rubygems.org\"\n#{PLUGIN}")
  repository, extension = File.join(root, "repository"), File.join(root, "extension")
  make_repository(repository, EXTENSION_GEM)
  FileUtils.mkdir_p(extension)
  File.write(File.join(extension, "Gemfile"), "gem \"probe\", git: #{"file://#{repository}".inspect}\n")
  version = File.join(real, "lib/ruby/gems", RbConfig::CONFIG.fetch("ruby_version"))

  library = File.join(root, "library")
  %w[operating_system other].each { Bundler::Picoruby.write_file(File.join(library, "rubygems/defaults/#{it}.rb"), "") }
  copied = Bundler::Picoruby::Install.ruby_files(library).grep(%r{\Arubygems/defaults/})

  [
    check("install and install again", "[0, 0]", [installed.inspect, 0]),
    check("install into a directory with other files", "[1, true]", [[other, File.file?(File.join(root, "other", "kept.txt"))].inspect, 0]),
    check("the file of a distributor of CRuby is not taken", "[\"rubygems/defaults/other.rb\"]", [copied.inspect, 0]),
    check("ruby -v", /\Apicoruby /, run(app, "ruby", "-v")),
    check("Gem.dir and RbConfig.ruby", [version, File.join(real, "bin/ruby")].inspect, run(app, "ruby", "-e", "p [Gem.dir, RbConfig.ruby]")),
    check("exit while a thread waits (exit 3)", "", run(app, "ruby", "-e", WAITING_THREAD)),
    check("gem install", /Successfully installed rake-/, run(app, "gem", "install", "rake")),
    check("a command of an installed RubyGem", /rake, version /, run(app, "rake", "--version")),
    check("ruby -S", /rake, version /, run(app, "ruby", "-S", "rake", "--version")),
    check("bundle install", /Bundle complete! 3 Gemfile dependencies/, run(app, "bundle", "install")),
    check("bundle install again", /Bundle complete!/, run(app, "bundle", "install")),
    check("the RubyGem packages are in the prefix", "1", [Dir.glob(File.join(version, "gems", "rackup-*")).size.to_s, 0]),
    check("ruby with bundler/setup", '{"engine":"mruby","status":200}', run(app, "ruby", "program.rb")),
    check("bundle exec ruby", '{"engine":"mruby","status":200}', run(app, "bundle", "exec", "ruby", "program.rb")),
    check("bundle exec with a command of a RubyGem", /\ARack \d/, run(app, "bundle", "exec", "rackup", "--version")),
    check("gem install of a C extension", /Successfully installed bcrypt_pbkdf-/, run(app, "gem", "install", "bcrypt_pbkdf")),
    check("a RubyGem with its C extension", "32", run(app, "ruby", "-e", "require \"bcrypt_pbkdf\"; puts BCryptPbkdf.key(\"a\", \"b\", 32, 1).bytesize")),
    check("bundle install of a C extension from git", /Bundle complete!/, run(extension, "bundle", "install")),
    check("a RubyGem from git with its C extension", "42", run(extension, "ruby", "-rbundler/setup", "-e", "require \"probe\"; puts Probe.answer")),
    check("bundle install with the plugin", /Bundle complete!/, run(maker, "bundle", "install")),
    check("bundle picoruby install", /#{Regexp.escape(again)}\z/, run(maker, "bundle", "picoruby", "install", again, environment: { "PICORUBY" => File.expand_path(ENV.fetch("PICORUBY")) })),
    check("CRuby installs the commands and the libraries", "[]", [(%w[bin/ruby bin/gem bin/bundle bin/picoruby lib/picoruby/boot.rb] - made.keys).inspect, made.size > 500 ? 0 : 1]),
    check("the files are those that CRuby installs", "[]", [(made.to_a - files(again).to_a | files(again).to_a - made.to_a).map(&:first).uniq.inspect, 0]),
    check("gem install in what PicoRuby installed", /Successfully installed rake-/, run(app, "gem", "install", "rake", environment: { "PATH" => [File.join(again, "bin"), cruby, "/usr/bin", "/bin"].join(":") })),
    check("no index of all RubyGem packages is read", "[]", [Dir.glob(File.join(root, "home", "**", "specs.4.8*"), File::FNM_DOTMATCH).inspect, 0])
  ]
end
puts results.all? ? "PASS prefix" : "FAIL prefix"
exit results.all?
