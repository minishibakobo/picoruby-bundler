# Runs probe_test.rb with the extension of probe/ on CRuby and on PicoRuby, each built from its extconf.rb, and compares the output.
require "bundler"
require "open3"
require "tmpdir"

Dir.chdir(__dir__)
Dir.mktmpdir do |work|
  Dir.mkdir(File.join(work, "probe"))
  system(RbConfig.ruby, File.expand_path("probe/ext/probe/extconf.rb"), chdir: work, out: File::NULL) && system("make", chdir: work, out: File::NULL) or abort("run.rb: probe does not build for CRuby")
  File.rename(File.join(work, "probe.#{RbConfig::CONFIG["DLEXT"]}"), File.join(work, "probe/probe.#{RbConfig::CONFIG["DLEXT"]}"))
  system({ "BUNDLE_GEMFILE" => nil }, "bundle", "install", out: File::NULL) or abort("run.rb: bundle install failed")
  outputs = [[RbConfig.ruby, "-I#{work}", "-Iprobe/lib"], %w[bundle picoruby exec ruby]].map { Open3.capture2e(*it, "probe_test.rb").first }
  same = outputs.uniq.one?
  puts same ? "PASS extension" : "FAIL extension\n#{outputs.join("----\n")}"
  exit same
end
