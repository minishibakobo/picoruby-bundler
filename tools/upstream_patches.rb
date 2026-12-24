require "fileutils"
require "open3"

ROOT = File.expand_path("..", __dir__)
PATCHES = Dir[File.join(ROOT, "upstream/mruby/*.patch")].sort
WORK = File.join(ROOT, "tmp/upstream/mruby")

def git(*arguments) = Open3.capture2e("git", "-C", WORK, *arguments)

def git!(*arguments)
  output, status = git(*arguments)
  status.success? ? output.strip : abort(output)
end

def applies?(patch, *options) = git("apply", "--check", *options, patch).last.success?

def state(patch)
  return :applies if applies?(patch)

  applies?(patch, "-R") ? :merged : :conflicts
end

revision = ARGV.fetch(0, "HEAD")
unless File.directory?(File.join(WORK, ".git"))
  FileUtils.mkdir_p(WORK)
  git!("init", "-q")
  git!("remote", "add", "origin", "https://github.com/mruby/mruby")
end
git!("fetch", "-q", "--depth", "1", "origin", revision)
git!("checkout", "-q", "--force", "--detach", "FETCH_HEAD")
git!("clean", "-q", "-fd")
puts "mruby #{git!("log", "-1", "--format=%h %cs")}"

states = PATCHES.to_h { |patch| [patch, state(patch)] }
states.each { |patch, state| puts "#{state.to_s.ljust(10)}#{File.basename(patch, ".patch")}" }
applying = states.select { |_, state| state == :applies }.keys
applying.each { |patch| git!("apply", patch) }
puts "#{applying.size} applied together in #{WORK}"
exit(states.value?(:conflicts) ? 1 : 0)
