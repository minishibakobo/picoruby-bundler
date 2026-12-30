require "bundler"
require "fileutils"
require "open3"

ROOT = File.expand_path("../..", __dir__)
WORK = File.join(ROOT, "test/generated/spinel")
GROUPS = { "vm" => "", "spinel" => ", group: [:default, :spinel]" }.freeze
$failed = false

def check(name, passed, detail = nil)
  $failed ||= !passed
  puts "#{passed ? "ok" : "NG"} #{name}#{"\n#{detail}" if !passed && detail}"
end

def app(name) = File.join(WORK, name)

def write(name, gems)
  FileUtils.mkdir_p(app(name))
  FileUtils.cp(File.join(__dir__, "app.rb"), app(name))
  File.write(File.join(app(name), "Gemfile"), "source \"https://rubygems.org\"\nplugin \"bundler-picoruby\", path: #{ROOT.inspect}\n#{gems}\n")
end

def run(name, *command, environment: {})
  output, status = Bundler.with_unbundled_env { Open3.capture2e({ "PICORUBY" => nil }.merge(environment), *command, chdir: app(name)) }
  [output, status.exitstatus]
end

abort "test/spinel/run.rb: set SPINEL to a built spinel" unless ENV["SPINEL"]

GROUPS.each do |name, group|
  write(name, "gem \"bcrypt\"#{group}")
  output, status = run(name, "bundle", "install")
  abort output unless status.zero?
end

INSTALLED = File.read(File.join(app("spinel"), "Gemfile.lock"))[/^    bcrypt \((\S+)\)$/, 1]
FileUtils.rm_f(File.join(app("spinel"), ".bundle/picoruby/src/build/build_inputs.json"))
output, status = run("spinel", "bundle", "picoruby", "exec", "app.rb")
check("exec before the build asks for it", status == 1 && output.include?("bcrypt) (run bundle picoruby build)"), output)

output, status = run("spinel", "bundle", "picoruby", "build")
abort output unless status.zero?
expected, = run("spinel", "bundle", "exec", "ruby", "app.rb")
outputs = {
  "spinel" => run("spinel", "bundle", "picoruby", "exec", "app.rb"),
  "the VM" => run("vm", "bundle", "picoruby", "exec", "app.rb", environment: { "PICORUBY" => ENV.fetch("PICORUBY") })
}
outputs.each { |name, (text, code)| check("the app prints on #{name} what it prints on CRuby", [text, code] == [expected, 0], "#{expected}----\n#{text}") }
check("doctor names the RubyGem packages of the group", run("spinel", "bundle", "picoruby", "doctor").first.include?("ok RubyGem packages of the :spinel group: bcrypt"))

write("spinel", "gem \"bcrypt\", \"< #{INSTALLED}\"#{GROUPS["spinel"]}")
output, status = run("spinel", "bundle", "install")
abort output unless status.zero?
output, status = run("spinel", "bundle", "picoruby", "exec", "app.rb")
check("another version of the RubyGem asks for a build", status == 1 && output.include?("the :spinel group has changed since PicoRuby was built: bcrypt"), output)

def refuse(name, files, reason)
  write(name, "gem \"#{name}\", path: \"#{name}\"#{GROUPS["spinel"]}")
  extensions = files.keys.grep(/extconf/)
  gemspec = "Gem::Specification.new { |s| s.name = #{name.inspect}; s.version = \"1.0.0\"; s.summary = \"refused\"; s.authors = [\"test\"]; s.files = []; s.extensions = #{extensions.inspect} }\n"
  { "#{name}.gemspec" => gemspec }.merge(files).each do |path, text|
    file = File.join(app(name), name, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, text)
  end
  source = File.join(app(name), ".bundle/picoruby/src")
  FileUtils.mkdir_p(File.dirname(source))
  FileUtils.rm_f(source)
  File.symlink(File.join(app("spinel"), ".bundle/picoruby/src"), source)
  output, status = run(name, "bundle", "install")
  abort output unless status.zero?
  output, status = run(name, "bundle", "picoruby", "build")
  check("#{name} stops the build with the reason", status == 1 && output.include?("#{name} of the :spinel group cannot be compiled with spinel") && output.include?(reason), output)
end

refuse("computed", {
  "lib/computed.rb" => "module Computed; end\n",
  "ext/computed/extconf.rb" => "require \"mkmf\"\ncreate_makefile \"computed_ext\"\n",
  "ext/computed/computed.c" => "#include <ruby.h>\nstatic VALUE call(VALUE self, VALUE name) { return rb_funcall(self, rb_to_id(name), 0); }\nvoid Init_computed_ext(void) { rb_define_method(rb_cObject, \"by_name\", call, 1); }\n"
}, "rb_to_id: runtime-computed method IDs are unsupported")
refuse("everywhere", { "lib/everywhere.rb" => "module Everywhere; end\nclass Object\n  def everywhere = true\nend\n" }, "it adds methods that would be missing on PicoRuby: Object#everywhere")

puts $failed ? "FAIL spinel" : "PASS spinel"
exit !$failed
