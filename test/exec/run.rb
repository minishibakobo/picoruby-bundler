require "bundler"
require "fileutils"
require "open3"
require "tmpdir"

ROOT = File.expand_path("../..", __dir__)
BINARY = File.expand_path(ENV.fetch("PICORUBY"))
$failed = false

def check(name, expected, actual)
  passed = expected.zip(actual).all? { |wanted, given| wanted === given }
  $failed ||= !passed
  puts "#{passed ? "ok" : "NG"} #{name}#{"\nexpected #{expected.inspect}\ngot #{actual.inspect}" unless passed}"
end

Dir.mktmpdir do |app|
  shared = File.join(app, "shared")
  run = lambda do |*command|
    output, status = Open3.capture2e(Bundler.unbundled_env.merge("PICORUBY" => BINARY, "PATH" => "#{File.dirname(RbConfig.ruby)}:#{ENV["PATH"]}"), "bundle", *command, chdir: app, unsetenv_others: true)
    [output, status.exitstatus]
  end
  File.write(File.join(app, "Gemfile"), "source \"https://rubygems.org\"\nplugin \"bundler-picoruby\", path: #{ROOT.inspect}\ngem \"rake\"\ngem \"rbtree\"\n")
  File.write(File.join(app, "Rakefile"), "task(:default) { puts RUBY_ENGINE, RUBY_DESCRIPTION[/\\A\\w+/] }\n")
  File.write(File.join(app, "program.rb"), "require \"bundler/setup\"\nrequire \"rbtree\"\nputs RUBY_DESCRIPTION[/\\A\\w+/], RBTree[2, :b, 1, :a].keys.inspect, ARGV.inspect\nexit 3\n")
  FileUtils.mkdir_p(File.join(app, ".bundle"))
  File.write(File.join(app, ".bundle/config"), "---\nBUNDLE_PATH: #{shared.inspect}\n")

  check("bundle install", [/Bundle complete!/, 0], run.call("install"))
  check("doctor before the first exec", [/^NG .*not made of this binary/, 1], run.call("picoruby", "doctor"))
  check("the first exec installs the RubyGem packages for PicoRuby", [/^picoruby\n\[1, 2\]\n\["a", "b"\]\n\z/, 3], run.call("picoruby", "exec", "program.rb", "a", "b"))
  check("exec of a script", [/\Apicoruby\n\[1, 2\]\n\[\]\n\z/, 3], run.call("picoruby", "exec", "program.rb"))
  check("exec of a command of a RubyGem", ["mruby\npicoruby\n", 0], run.call("picoruby", "exec", "rake"))
  check("exec of a missing command", [/not found/, 127], run.call("picoruby", "exec", "no-such-command"))
  check("exec without a command", [/exec needs a command to run/, 128], run.call("picoruby", "exec"))
  check("the RubyGem packages of the two are apart in BUNDLE_PATH", [%w[mruby ruby]], [Dir.children(shared).sort])
  check("doctor", [/^(?:ok|\?\?) the C extension of rbtree-\S+ /, 0], run.call("picoruby", "doctor"))
end
puts $failed ? "FAIL exec" : "PASS exec"
exit !$failed
