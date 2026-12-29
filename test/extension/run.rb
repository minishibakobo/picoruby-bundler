require "bundler"
require "fileutils"
require "open3"
require "tmpdir"

Dir.chdir(__dir__)
SUFFIX = RbConfig::CONFIG["DLEXT"]

def doctor(app, cache = nil)
  output, status = Open3.capture2e({ "XDG_CACHE_HOME" => cache }.compact, "bundle", "picoruby", "doctor", chdir: app)
  [output.lines(chomp: true).grep(/C extension of probe/), status.exitstatus, output]
end

def check_doctor(work)
  app, library = File.join(work, "app"), File.join(work, "app/probe/lib/probe")
  FileUtils.mkdir_p(app)
  FileUtils.cp_r("probe", app)
  File.write(File.join(app, "Gemfile"), "source \"https://rubygems.org\"\nplugin \"bundler-picoruby\", path: #{File.expand_path("../..").inspect}\ngem \"probe\", path: \"probe\"\n")
  system("bundle", "install", chdir: app, out: File::NULL) or abort("run.rb: bundle install for doctor failed")
  empty = File.join(work, "cache")
  lacking = ["?? the C extension of probe-1.0.0 may call functions that PicoRuby lacks: rb_profile_frames"]
  results = { "built for PicoRuby" => [lacking, doctor(app)], "not built" => [["?? the C extension of probe-1.0.0 is not checked: it is not built yet"], doctor(app, empty)] }
  FileUtils.mkdir_p(library)
  FileUtils.cp(File.join(work, "probe/probe.#{SUFFIX}"), library)
  results["built for CRuby"] = [lacking, doctor(app, empty)]
  results.map do |name, (expected, (lines, status, output))|
    passed = lines == expected && status == 0
    puts passed ? "ok doctor: #{name}" : "NG doctor: #{name}: exit #{status}\n#{output}"
    passed
  end.all?
end

Dir.mktmpdir do |work|
  Dir.mkdir(File.join(work, "probe"))
  system(RbConfig.ruby, File.expand_path("probe/ext/probe/extconf.rb"), chdir: work, out: File::NULL) && system("make", chdir: work, out: File::NULL) or abort("run.rb: probe does not build for CRuby")
  File.rename(File.join(work, "probe.#{SUFFIX}"), File.join(work, "probe/probe.#{SUFFIX}"))
  system({ "BUNDLE_GEMFILE" => nil }, "bundle", "install", out: File::NULL) or abort("run.rb: bundle install failed")
  outputs = [[RbConfig.ruby, "-I#{work}", "-Iprobe/lib"], %w[bundle picoruby exec ruby]].map { Open3.capture2e(*it, "probe_test.rb").first }
  same = outputs.uniq.one?
  passed = [same, check_doctor(work)].all?
  puts passed ? "PASS extension" : "FAIL extension\n#{outputs.join("----\n")}"
  exit passed
end
