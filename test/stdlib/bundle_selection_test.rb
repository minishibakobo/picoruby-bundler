require_relative "check"
require "fileutils"
require "rbconfig"

GEMS = File.join(__dir__, "bundler_require_fixtures")
WORK = File.join(ENV["TMPDIR"] || "/tmp", "picoruby_bundler_selection_#{Process.pid}")
FIRST = File.join(WORK, "first")
SECOND = File.join(WORK, "second")
NESTED = File.join(SECOND, "a/b")
OUTSIDE = File.join(WORK, "outside")
LOADED = 'print %w[brqplain brqskip].select { |name| Gem.loaded_specs.key?(name) }.join(" ")'
REQUIRE = 'print %w[brqplain brqskip].map { |name| begin; $brq_loaded = []; require name; "loaded"; rescue LoadError; "missing"; end }.join(" ")'

def gemfile(dir, *names)
  FileUtils.mkdir_p(dir)
  File.write(File.join(dir, "Gemfile"), names.map { |name| "gem #{name.inspect}, path: #{File.join(GEMS, name).inspect}\n" }.join)
end

def child(*args, dir: OUTSIDE, env: {})
  cleared = %w[BUNDLE_GEMFILE BUNDLE_LOCKFILE BUNDLE_BIN_PATH BUNDLER_SETUP RUBYOPT RUBYLIB].to_h { |key| [key, nil] }
  reader, writer = IO.pipe
  pid = Process.spawn(cleared.merge(env), RbConfig.ruby, *args, chdir: dir, out: writer, err: File::NULL)
  writer.close
  output = reader.read
  Process.wait(pid)
  [output, $?.exitstatus]
end

FileUtils.mkdir_p([NESTED, OUTSIDE])
gemfile(FIRST, "brqplain")
gemfile(SECOND, "brqskip")
first = { "BUNDLE_GEMFILE" => File.join(FIRST, "Gemfile") }

check("bundler/setup.BUNDLE_GEMFILE picks the bundle", ["brqplain", 0]) { child("-rbundler/setup", "-e", LOADED, env: first) }
check("bundler/setup.nearest Gemfile above the current directory", ["brqskip", 0]) { child("-rbundler/setup", "-e", LOADED, dir: NESTED) }
check("bundler/setup.BUNDLE_GEMFILE wins over the nearest Gemfile", ["brqplain", 0]) { child("-rbundler/setup", "-e", LOADED, dir: NESTED, env: first) }
check("bundler/setup.puts only the gems of the bundle on the load path", ["loaded missing", 0]) { child("-rbundler/setup", "-e", REQUIRE, env: first) }
check("bundler/setup.sets BUNDLE_GEMFILE for its children", [File.realpath(File.join(SECOND, "Gemfile")), 0]) { child("-rbundler/setup", "-e", 'print File.realpath(ENV["BUNDLE_GEMFILE"])', dir: NESTED) }
check("bundler/setup.its children use the same bundle", ["brqplain", 0]) do
  child("-rbundler/setup", "-e", "require %q(rbconfig); Dir.chdir(%q(/)); exec(RbConfig.ruby, %q(-e), #{LOADED.inspect})", env: first)
end
check("bundler/setup.RUBYOPT requires it", ["brqplain", 0]) { child("-e", LOADED, env: first.merge("RUBYOPT" => "-rbundler/setup")) }
check("bundler/setup.of a Gemfile changed after the first run", ["brqplain brqskip", 0]) do
  gemfile(FIRST, "brqplain", "brqskip")
  child("-rbundler/setup", "-e", LOADED, env: first)
end
check("bundler/setup.of a removed Gemfile.lock", ["brqplain brqskip", 0, true]) do
  lock = File.join(FIRST, "Gemfile.lock")
  File.delete(lock)
  child("-rbundler/setup", "-e", LOADED, env: first) + [File.file?(lock)]
end
check("bundler/setup.of a missing BUNDLE_GEMFILE", ["", 1]) { child("-rbundler/setup", "-e", LOADED, env: { "BUNDLE_GEMFILE" => File.join(FIRST, "nonesuch") }) }

check("Gem.bin_path of an installed gem without a bundle", ["rake", 0]) { child("-e", 'path = Gem.bin_path("rake", "rake"); print File.basename(path) if File.file?(path)') }
check("Gem.bin_path of an unknown gem", ["Gem::GemNotFoundException: can't find gem nonesuch (>= 0) with executable x", 0]) do
  child("-e", 'begin; Gem.bin_path("nonesuch", "x"); rescue => e; print e.class, ": ", e.message; end')
end
check("Gem.bin_path without an executable", ["ArgumentError: you must supply exec_name", 0]) do
  child("-e", 'begin; Gem.bin_path("rake"); rescue => e; print e.class, ": ", e.message; end')
end
check("Gem.bin_path in a bundle that lacks the gem", ["can't find executable rake for gem rake. rake is not currently included in the bundle, perhaps you meant to add it to your Gemfile?", 0]) do
  child("-rbundler/setup", "-e", 'begin; Gem.bin_path("rake", "rake"); rescue Gem::Exception => e; print e.message; end', env: first)
end
check("Gem.bin_path of bundler runs Bundler", [true, 0]) do
  output, status = child("-e", 'require "rbconfig"; exec(RbConfig.ruby, Gem.bin_path("bundler", "bundle"), "--version")')
  [output.match?(/\d+\.\d+\.\d+/), status]
end
check("Gem.bin_path of bundler runs exec on the same engine", ["#{RUBY_ENGINE} brqplain brqskip", 0]) do
  child("-e", "require %q(rbconfig); exec(RbConfig.ruby, Gem.bin_path(%q(bundler), %q(bundle)), %q(exec), %q(ruby), %q(-e), #{%(print RUBY_ENGINE, " "; #{LOADED}).inspect})", env: first)
end
check("Gem.activate_bin_path activates the gem", [[true, true].inspect, 0]) do
  child("-e", 'path = Gem.activate_bin_path("rake", "rake", ">= 0"); print [File.file?(path), Gem.loaded_specs.key?("rake")].inspect')
end
check("Gem.activate_and_load_bin_path runs the executable", [true, 0]) do
  output, status = child("-e", 'ARGV.replace(["--version"]); Gem.activate_and_load_bin_path("rake", "rake")')
  [output.start_with?("rake, version"), status]
end
check("Kernel#require of an installed gem without a bundle", [[true, true].inspect, 0]) { child("-e", 'print [require("rake"), Gem.loaded_specs.key?("rake")].inspect') }

FileUtils.rm_rf(WORK)
check_finish
