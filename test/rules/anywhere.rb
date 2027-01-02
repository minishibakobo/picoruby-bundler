require "rubygems/package"
require_relative "case"
require_relative "../day"

def built(room, file, place)
  zone = Zone.new(File.join(room, place, "work"), File.join(room, place, "output"))
  held = ENV.to_h
  zone.enter
  Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) { Packages.new(File.dirname(file), zone, "gcc", File.join(room, "none")).write }
  Dir.glob("**/*", base: zone.output).sort.map { |made| File.join(zone.output, made) }.select { |made| File.file?(made) }.to_h { |made| [made.delete_prefix(zone.output), File.binread(made)] }
ensure
  ENV.replace(held)
end

Case.plain("a RubyGem that keeps the place and the time of its build gives the same bytes wherever and whenever it is built") do |name|
  Dir.mktmpdir do |room|
    source = File.join(room, "source")
    FileUtils.mkdir_p([File.join(source, "ext"), File.join(source, "lib"), File.join(room, "given"), File.join(room, "none", Packages::OWN)])
    File.write(File.join(source, "ext", "extconf.rb"), <<~RUBY)
      File.write("#{name}.log", Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond))
      File.write("#{name}.txt", Dir.pwd)
      File.write("Makefile", "all:\\n\\techo $(CURDIR) > ../#{name}.txt\\ninstall:\\nclean:\\n")
    RUBY
    spec = Gem::Specification.new { |own| own.name, own.version, own.summary, own.authors, own.files, own.extensions = name, "1", "one", ["one"], ["ext/extconf.rb"], ["ext/extconf.rb"] }
    Dir.chdir(source) { Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) { Gem::Package.build(spec, true, false, File.join(room, "given", "#{name}-1.gem")) } }
    first, second = %w[one another].map { |place| built(room, File.join(room, "given", "#{name}-1.gem"), place) }
    differing = (first.keys | second.keys).reject { |file| first[file] == second[file] }
    kept = first.select { |file, _| file.end_with?("#{name}.txt") }.values
    Case.expect([1, [], []], [kept.size, kept.grep_v(%r{\A/dev/null/}), differing])
  end
end

Case.plain("what is written here gives the same bytes wherever it lies and wherever it is called from") do |_|
  made = %w[one another].map do |place|
    Dir.mktmpdir do |room|
      here = File.join(room, place)
      FileUtils.mkdir_p(here)
      [*Made::PARTS, "test"].each { |part| FileUtils.cp_r(File.join(Made::ROOT, part), here) }
      script = "require #{File.join(here, "test", "rules", "case").dump}; puts Digest::SHA256.file(File.join(Case.joined.output, \"engine\", \"core.so\")).hexdigest"
      Case.alone { Open3.capture2e({ "JOINED_WORK" => ENV["JOINED_WORK"] || JSON.parse(File.read(Stand.place("inputs"))).fetch("work"), "GIT_DIR" => File.dirname(Stand.place("x"), 2) }, RbConfig.ruby, "-e", script, chdir: here).first.lines.first }
    end
  end
  Case.expect(made.first, made.last) & Case.expect(true, made.first.to_s.match?(/\A\h{64}$/))
end

Case.plain("the place of a build belongs to one at a time, and what an earlier one left is gone") do |name|
  place = Room.hold(name) { |room| room }
  Dir.mkdir(place, 0o700)
  File.write(File.join(place, "left"), "")
  alone = 6.times.map do |number|
    fork do
      found = Room.hold(name) do |room|
        File.write(File.join(room, number.to_s), "")
        sleep(0.05)
        Dir.children(room)
      end
      exit!(found == [number.to_s])
    end
  end.map { |pid| Process.wait2(pid).last.success? }
  Case.expect([[true] * 6, false], [alone, File.exist?(place)])
end

Case.plain("a file that a build lacks ends the build") do |name|
  tries = 0
  told = begin
    Room.hold(name) { (tries += 1) < 3 ? File.read(File.join(_1, name)) : "again" }
  rescue Errno::ENOENT => error
    error.message.include?(name)
  end
  Case.expect([1, true], [tries, told])
end

Case.plain("the language of the caller does not change what the generator reads") do |name|
  Dir.mktmpdir do |room|
    File.write(File.join(room, name), "\u3042")
    script = "require #{File.expand_path("../../lib/generator", __dir__).dump}; zone = Zone.new(*ARGV.first(2)); zone.enter; text = File.read(ARGV.last); puts [text.encoding, text.size, Open3.capture2(\"cat\", ARGV.last).first.size]"
    told = %w[C C.UTF-8].map { |language| Open3.capture2e({ "LC_ALL" => language, "LANG" => nil }, RbConfig.ruby, "-ropen3", "-e", script, File.join(room, "work"), File.join(room, "output"), File.join(room, name)).first }
    Case.expect(["UTF-8\n1\n1\n"] * 2, told)
  end
end

Case.plain("no tool sees what day it is, or whose repository the work lies in") do |name|
  Dir.mktmpdir do |room|
    own = ENV.keys.grep(/\AGIT_/).to_h { |key| [key, nil] }.merge("GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1")
    [%w[init -q], %W[-c user.name=#{name} -c user.email=#{name}@example.invalid commit -q --allow-empty -m one]].each { |words| system(own, "git", "-C", room, *words, exception: true) }
    File.write(File.join(room, "one.c"), "#include <stdio.h>\n#include <sys/time.h>\n#include <time.h>\nint main(void) { struct timeval one; struct timespec two; gettimeofday(&one, 0); timespec_get(&two, TIME_UTC); printf(\"%ld %ld %ld %ld %ld\\n\", (long)time(0), (long)one.tv_sec, (long)one.tv_usec, (long)two.tv_sec, two.tv_nsec); return 0; }\n")
    commands = [["ruby", "-e", "puts Time.now.to_f, Process.clock_gettime(Process::CLOCK_REALTIME)"], %w[date +%s.%N], ["sh", "-c", "gcc -o one ../one.c && ./one"], ["sh", "-c", "git log -1 --format=%h 2>/dev/null | wc -l"]]
    script = "require #{File.expand_path("../../lib/generator", __dir__).dump}; zone = Zone.new(*ARGV.first(2)); zone.enter; Dir.chdir(ARGV.first); commands = #{commands.inspect}; commands.each { |words| system(*words, exception: true) }; File.write(\"fresh\", \"\"); puts system(\"ruby\", \"-e\", \"exit(File.mtime('fresh') <= Time.now)\")"
    words = [RbConfig.ruby, "-e", script, File.join(room, "work"), File.join(room, "output"), room]
    first, second = [words, Day.other(File.join(room, "day"), 400, *words)].map { |list| Open3.capture2e(*list).first }
    Case.expect([first, "0", "true"], [second, *first.lines(chomp: true).last(2)])
  end
end
