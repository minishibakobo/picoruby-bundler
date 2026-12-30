require "fileutils"
require "open3"
require "rbconfig"

ROOT = File.expand_path("..", __dir__)
WORK = File.join(ROOT, "tmp/linux_verify")
CHECKOUT = File.join(WORK, "checkout")
HOME = File.join(WORK, "home")
NETWORK = %w[http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY SSL_CERT_FILE SSL_CERT_DIR CURL_CA_BUNDLE GIT_SSL_CAINFO]
COMPILER_CACHES = %w[/usr/lib/ccache /usr/lib64/ccache].select { |directory| File.executable?(File.join(directory, "gcc")) }
PATH = [File.dirname(RbConfig.ruby), *COMPILER_CACHES, "/usr/local/bin", "/usr/bin", "/bin"].join(":")
ENVIRONMENT = ENV.slice(*NETWORK).merge("HOME" => HOME, "PATH" => PATH, "CCACHE_DIR" => File.join(WORK, "ccache"), "CCACHE_COMPILERCHECK" => "content").freeze

def capture!(*command, chdir: ROOT)
  output, status = Open3.capture2e(*command, chdir: chdir)
  status.success? or abort("linux_verify: #{command.join(" ")} exited #{status.exitstatus}\n#{output}")
  output.strip
end

abort("linux_verify: this is not Linux") unless RUBY_PLATFORM.include?("linux")
$stdout.sync = true
FileUtils.mkdir_p(WORK)
lock = File.open(File.join(WORK, "lock"), File::RDWR | File::CREAT)
lock.flock(File::LOCK_EX | File::LOCK_NB) or abort("linux_verify: another run is in progress")
FileUtils.rm_rf([HOME, CHECKOUT])
FileUtils.mkdir_p(HOME)
capture!("git", "worktree", "prune")
capture!("git", "worktree", "add", "--detach", CHECKOUT, capture!("git", "rev-parse", "--verify", "#{ARGV[0] || "HEAD"}^{commit}"))

puts capture!("uname", "-srm"), File.read("/etc/os-release")[/^PRETTY_NAME="?([^"\n]*)/, 1], RUBY_DESCRIPTION, capture!("gcc", "--version").lines.first
puts "commit #{capture!("git", "rev-parse", "HEAD", chdir: CHECKOUT)}", "environment #{ENVIRONMENT.keys.join(" ")}"

passed = %w[test picoruby:verify].all? do |task|
  log = File.join(WORK, "#{task.tr(":", "_")}.log")
  done = system(ENVIRONMENT, RbConfig.ruby, "-S", "rake", task, chdir: CHECKOUT, out: log, err: [:child, :out], unsetenv_others: true)
  text = File.read(log, encoding: "UTF-8").scrub
  puts "rake #{task}: #{$?}, #{text.scan(/^PASS /).size} PASS, log #{log}", text.lines.grep(/\A(?:FAIL|NG) /)
  puts text.lines.last(30) unless done
  done
end
changes = capture!("git", "status", "--short", chdir: CHECKOUT)
puts "git status --short: #{changes.empty? ? "clean" : "\n#{changes}"}"
capture!("git", "worktree", "remove", "--force", CHECKOUT) if passed
puts passed ? "PASS linux_verify" : "FAIL linux_verify"
exit passed
