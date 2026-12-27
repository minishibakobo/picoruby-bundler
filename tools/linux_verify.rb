require "digest"
require "etc"
require "fileutils"
require "open3"
require "yaml"
require_relative "cache_key"

ROOT = File.expand_path("..", __dir__)
CONFIG = YAML.safe_load_file(File.join(__dir__, "linux_verify.yml"))
WORK = File.join(ROOT, "tmp/linux_verify")
RUBY_VERSION_WANTED = CONFIG["ruby"]["version"]
PREFIX = File.join(WORK, "ruby-#{RUBY_VERSION_WANTED}")
HOME = File.join(WORK, "home")
CHECKOUT = File.join(WORK, "checkout")
CACHE = File.join(WORK, "cache")
CACHES = { "XDG_CACHE_HOME" => CACHE, "CCACHE_DIR" => File.join(CACHE, "ccache"), "CCACHE_COMPILERCHECK" => "content" }
CONFIGURE = ["./configure", "--prefix=#{PREFIX}", "--disable-install-doc"]
PATH = ["#{PREFIX}/bin", *CONFIG["compiler_caches"].select { |directory| File.executable?(File.join(directory, "gcc")) }, *CONFIG["path"]]
ENVIRONMENT = ENV.slice(*CONFIG["pass"]).merge(CACHES, "HOME" => HOME, "PATH" => PATH.join(":"))

def capture(*command, chdir: ROOT)
  out, status = Open3.capture2e(ENVIRONMENT, *command, chdir: chdir, unsetenv_others: true)
  [out.scrub.strip, status.exitstatus]
end

def capture!(*command, chdir: ROOT)
  out, status = capture(*command, chdir: chdir)
  status == 0 or abort("linux_verify: #{command.join(" ")} exited #{status.inspect}\n#{out}")
  out
end

def git!(*arguments)
  out, status = Open3.capture2e("git", *arguments, chdir: ROOT)
  status.success? or abort("linux_verify: git #{arguments.join(" ")} exited #{status.exitstatus}\n#{out}")
  out.strip
end

def logged(log, *command, chdir:)
  system(ENVIRONMENT, *command, chdir: chdir, out: log, err: [:child, :out], unsetenv_others: true)
  $?.exitstatus || "signal #{$?.termsig}"
end

def logged!(log, *command, chdir:)
  status = logged(log, *command, chdir: chdir)
  status == 0 or abort("linux_verify: #{command.join(" ")} exited #{status}, see #{log}")
end

def check_requirements
  missing = CONFIG["commands"].reject { |name| CONFIG["path"].any? { |dir| File.executable?(File.join(dir, name)) } }
  if missing.empty?
    missing = CONFIG["headers"].reject do |header|
      Open3.capture2e(ENVIRONMENT, "gcc", "-E", "-x", "c", "-", stdin_data: "#include <#{header}>\n", unsetenv_others: true).last.success?
    end
  end
  missing.empty? or abort("linux_verify: missing #{missing.join(", ")} (README.md, Requirements)")
end

def ruby_archive
  headers = CONFIG["headers"].map { |header| "#include <#{header}>\n" }.join
  system_inputs = capture!("gcc", "-v") + Open3.capture2(ENVIRONMENT, "gcc", "-E", "-x", "c", "-", stdin_data: headers, unsetenv_others: true).first
  "#{PREFIX}-#{CacheKey.of(CONFIG["ruby"], CONFIGURE, system_inputs)}.tar"
end

def build_ruby(ruby_archive)
  source = File.join(WORK, "source")
  FileUtils.rm_rf([PREFIX, source])
  FileUtils.mkdir_p(source)
  archive = File.join(WORK, File.basename(CONFIG["ruby"]["url"]))
  capture!("curl", "-fsSL", "--retry", "3", "-o", archive, CONFIG["ruby"]["url"])
  Digest::SHA256.file(archive).hexdigest == CONFIG["ruby"]["sha256"] or abort("linux_verify: the SHA256 of #{archive} differs")
  capture!("tar", "xf", archive, "-C", source, "--strip-components=1")
  log = File.join(WORK, "ruby.log")
  logged!(log, *CONFIGURE, chdir: source)
  logged!(log, "make", "-j#{Etc.nprocessors}", chdir: source)
  logged!(log, "make", "install", chdir: source)
  capture!("ruby", "-ropenssl", "-rpsych", "-rzlib", "-e", "exit(RUBY_VERSION == ARGV[0])", RUBY_VERSION_WANTED)
  pack(ruby_archive)
  FileUtils.rm_rf(source)
end

def gems_archive(ruby_archive, directory) = ruby_archive.sub(/\.tar\z/, "-gems-#{CacheKey.of(CacheKey.bundles(directory))}.tar")

def pack(archive)
  capture!("tar", "cf", "#{archive}.part", "-C", WORK, File.basename(PREFIX))
  File.rename("#{archive}.part", archive)
end

def install_ruby(ruby_archive, gems_archive)
  unless File.file?(ruby_archive)
    FileUtils.rm_f(Dir.glob("#{PREFIX}*.tar"))
    build_ruby(ruby_archive)
  end
  FileUtils.rm_rf(PREFIX)
  capture!("tar", "xf", File.file?(gems_archive) ? gems_archive : ruby_archive, "-C", WORK)
end

def keep_gems(ruby_archive, gems_archive)
  return if File.file?(gems_archive)
  FileUtils.rm_f(Dir.glob(ruby_archive.sub(/\.tar\z/, "-gems-*.tar")))
  pack(gems_archive)
end

def remove_checkout
  FileUtils.rm_rf(CHECKOUT)
  git!("worktree", "prune")
end

def checkout(commit)
  return ROOT unless commit
  sha = git!("rev-parse", "--verify", "#{commit}^{commit}")
  remove_checkout
  git!("worktree", "add", "--detach", CHECKOUT, sha)
  CHECKOUT
end

def failures(text)
  text.split(/^={72}\n(?=== )/).filter_map do |section|
    name = section[/^-- RESULT (\S+): FAIL$/, 1] or next
    stderr = section[/^-- PicoRuby stderr\n(.*?)^-- PicoRuby exit/m, 1].to_s.lines.first(15)
    diff = section[/^-- diff\n.*?^-- coverage$/m]
    after = section[/^-- RESULT \S+: FAIL\n(.*)/m, 1].lines.take_while { |line| line.start_with?("   ") }
    ["## #{name}", diff, "-- PicoRuby stderr", stderr.join, "-- problems", after.join].compact.join("\n")
  end
end

def report_step(name, status, log)
  text = File.read(log, encoding: "UTF-8").scrub
  puts "#{name} exit #{status}, #{text.scan(/^PASS /).size} PASS"
  puts text.lines.grep(/\A(?:FAIL|SKIP|N\/A|NG) /)
  return if status == 0
  details = failures(text)
  puts details.empty? ? text.lines.last(30) : details
end

abort("linux_verify: this is not Linux") unless RUBY_PLATFORM.include?("linux")
$stdout.sync = true
FileUtils.mkdir_p(WORK)
lock = File.open(File.join(WORK, "lock"), File::RDWR | File::CREAT)
lock.flock(File::LOCK_EX | File::LOCK_NB) or abort("linux_verify: another run is in progress")

FileUtils.rm_rf(HOME)
FileUtils.mkdir_p(HOME)
check_requirements
directory = checkout(ARGV[0])
ruby = ruby_archive
gems = gems_archive(ruby, directory)
installed = File.file?(gems)
install_ruby(ruby, gems)
steps = ["test:static", "picoruby", "test:bundles", "test", "picoruby:verify"]

puts capture!("uname", "-srm"), File.read("/etc/os-release")[/^PRETTY_NAME="?([^"\n]*)/, 1]
puts capture!("ruby", "-v"), capture!("gcc", "--version").lines.first, "ulimit -n #{Process.getrlimit(:NOFILE).first}"
puts "commit #{git!("-C", directory, "rev-parse", "HEAD")}", "environment #{ENVIRONMENT.keys.join(" ")}", "gems #{installed ? "kept from a run with the same CRuby and lock files" : "installed by this run"}", "steps #{steps.join(" ")}"

logs = File.join(WORK, "logs")
FileUtils.rm_rf(logs)
FileUtils.mkdir_p(logs)
passed = true
steps.each do |task|
  log = File.join(logs, "#{task.tr(":", "_")}.log")
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  status = logged(log, "rake", task, chdir: directory)
  if CONFIG["passes"].key?(task) && File.read(log, encoding: "UTF-8").scrub.scan(/^PASS /).size < CONFIG["passes"][task]
    puts "NG #{task} printed fewer than #{CONFIG["passes"][task]} PASS lines"
    passed = false
  end
  report_step("#{task} (#{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round} s)", status, log)
  passed &&= status == 0
  break if %w[test:static picoruby test:bundles].include?(task) && status != 0
  keep_gems(ruby, gems) if task == "test:bundles"
end

binary = Dir.glob(File.join(directory, "test/cache/picoruby/*/build/host/bin/picoruby")).max_by { |path| File.mtime(path) }
if binary
  script = "p RUBY_DESCRIPTION, RUBY_PLATFORM; exit([#{CONFIG["constants"].map { |name| "defined?(#{name})" }.join(", ")}].all?)"
  out, status = capture(binary, "-e", script)
  puts out, "constants #{CONFIG["constants"].join(", ")} exit #{status}"
  passed &&= status == 0
else
  puts "NG no binary of PicoRuby"
  passed = false
end
changes = git!("-C", directory, "status", "--short")
remove_checkout if passed && directory == CHECKOUT
puts "git status --short: #{changes.empty? ? "clean" : "\n#{changes}"}"
puts "logs #{logs}", passed ? "PASS linux_verify" : "FAIL linux_verify"
exit(passed ? 0 : 1)
