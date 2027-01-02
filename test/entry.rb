require_relative "names/gate"
require "fileutils"
require "json"
require "net/http"
require "open3"
require "rbconfig"
require "securerandom"
require "socket"
require "tmpdir"
require_relative "apps/apart"
require_relative "index"
require_relative "stand"

class EntryCheck
  LINE = "plugin \"bundler-picoruby\", git: \"https://github.com/minishibakobo/picoruby-bundler\"\n"
  ROOT = File.expand_path("..", __dir__)
  PLACE = File.join(".bundle", "picoruby")

  def initialize(work)
    @work = work
    @given = JSON.parse(File.read(Stand.place("inputs")))
    @failed = []
  end

  def start
    Index.open(@given.fetch("rubygems"), File.join(@given.fetch("cache"), "published")) { |config| @config = config and run }
  end

  def run
    @plain, @app = %w[plain app].map { |name| File.join(@work, name).tap { |path| FileUtils.cp_r(@given.fetch("made"), path) } }
    File.write(File.join(@app, "Gemfile"), LINE, mode: "a")
    seed
    missing
    made
    same
    served
    again
    more
    puts @failed.empty? ? "entry: passed" : "entry: FAILED, #{@failed.size} of them: #{@failed.join("; ")}"
    exit(@failed.empty?)
  end

  private

  def step(name)
    began = now
    reason = yield
    puts "#{reason ? "FAILED" : "passed"} #{name}, #{(now - began).round}s#{"\n  #{reason}" if reason}"
    $stdout.flush
    @failed << name if reason
    reason.nil?
  end

  def seed
    place = File.join(@app, PLACE, "rubygems")
    FileUtils.mkdir_p(place)
    FileUtils.cp(Dir.glob(File.join(@given.fetch("rubygems"), "*.gem")), place)
    own = File.join(@work, "own.git")
    ok("git", "clone", "-q", "--bare", ROOT, own)
    head = ok("git", "-C", ROOT, "rev-parse", "HEAD").strip
    ok("git", "-C", own, "update-ref", "refs/heads/entry", head)
    ok("git", "-C", own, "symbolic-ref", "HEAD", "refs/heads/entry")
  end

  def missing
    room = File.join(@work, "few")
    FileUtils.mkdir_p(room)
    lacking = "clang"
    path.flat_map { |place| Dir.glob(File.join(place, "*")) }.each { |file| FileUtils.ln_sf(file, room) unless File.basename(file).start_with?(lacking) || File.exist?(File.join(room, File.basename(file))) }
    step("a tool that is not there is named") do
      text, status = command(@app, "bundle", "install", more: { "PATH" => room })
      "exit #{status}\n#{text.lines.last(5).join}" unless status != 0 && text.lines.any? { |line| line.include?(lacking) && line.include?("bundler-picoruby") }
    end
  end

  def made
    step("bundle install makes what PicoRuby runs") do
      text, status = command(@app, "bundle", "install")
      "exit #{status}\n#{text.lines.last(20).join}" unless status == 0 && engine
    end
  end

  def same
    step("it is what bin/generate makes at once") do
      whole, parts = Stand.place(File.join(Made.here, "output")), File.dirname(engine.to_s, 2)
      both = [whole, parts].map { |place| Dir.glob("{bin,engine,lib}/**/*", base: place).select { |file| File.file?(File.join(place, file)) } }
      alone = (both.reduce(:|) - both.reduce(:&)).grep_v(%r{\A(?:bin|lib/ruby/gems)/})
      next "only one has #{alone.size} files: #{alone.first(5).join(" ")}" if alone.any?

      files = both.reduce(:&)
      others = files.reject { |file| FileUtils.identical?(File.join(whole, file), File.join(parts, file)) }
      "#{others.size} of #{files.size} files differ: #{others.first(5).join(" ")}" if others.any? || files.size < 1000
    end
  end

  def served
    step("bin/rails server answers as on CRuby, and PicoRuby is what runs it") do
      wanted, = answers(@plain)
      got, runs = answers(@app)
      next "the server is #{runs}, and not in #{PLACE}" unless runs&.start_with?(File.join(File.realpath(@app), PLACE))

      Apart.told(wanted, got) unless wanted == got
    end
  end

  def again
    step("a second bundle install makes nothing") do
      before = held
      text, status = command(@app, "bundle", "install")
      next "exit #{status}\n#{text.lines.last(20).join}" unless status == 0

      changed = differing(before, held)
      "#{changed.size} files are new or written again: #{changed.first(5).join(" ")}" if before.empty? || changed.any?
    end
  end

  def more
    name = "n#{SecureRandom.hex(6)}"
    package(name)
    File.write(File.join(@app, "Gemfile"), "gem \"#{name}\", \"1\"\n", mode: "a")
    step("one more RubyGem with an extension is made, and nothing else again") do
      before = wherever(held)
      text, status = command(@app, "bundle", "install", "--local")
      next "exit #{status}\n#{text.lines.last(20).join}" unless status == 0

      changed = differing(before, wherever(held)).grep_v(/#{name}/).select { |file| File.extname(file) == ".so" }
      next "made again: #{changed.size} files, #{changed.first(5).join(" ")}" if before.empty? || changed.any?

      text, status = command(@app, "bundle", "exec", "ruby", "-Ilone", "-e", "require #{name.dump}; puts #{name.capitalize}.twice(21), File.readlink(\"/proc/self/exe\"), ARGV.join(\" \"), $:.include?(File.expand_path(\"lone\"))", "one", "-two")
      "exit #{status}\n#{text.lines.last(20).join}" unless status == 0 && text.lines(chomp: true).then { |number, place, *rest| number == "42" && place.to_s.include?(PLACE) && rest == ["one -two", "true"] }
    end
    step("it is PicoRuby also where Bundler reads the Gemfile before its setup, and with a place of its own set") do
      wrong = [{ "BUNDLE_AUTO_INSTALL" => "1" }, { "BUNDLE_PATH" => File.join(@work, "elsewhere") }, { "BUNDLE_DEPLOYMENT" => "1" }].map do |more|
        text, status = command(@app, "bundle", "exec", "ruby", "-e", "puts File.readlink(\"/proc/self/exe\"), Gem.loaded_specs.fetch(#{name.dump}).full_gem_path", more: more)
        "#{more}: exit #{status}\n#{text.lines.last(5).join}" unless status == 0 && text.lines(chomp: true).last(2).all? { |place| place.include?(PLACE) }
      end.compact
      wrong.join("\n") if wrong.any?
    end
    step("a Gemfile without the plugin is run by CRuby") do
      plain = File.join(@app, "Gemfile.plain")
      File.write(plain, (File.readlines(File.join(@app, "Gemfile")) - [LINE]).join)
      FileUtils.cp(File.join(@app, "Gemfile.lock"), "#{plain}.lock")
      text, status = command(@app, "bundle", "exec", "ruby", "-e", "puts File.readlink(\"/proc/self/exe\")", more: { "BUNDLE_GEMFILE" => plain })
      "exit #{status}\n#{text.lines.last(5).join}" unless status == 0 && !text.include?(PLACE)
    end
  end

  def package(name)
    place = File.join(@work, name)
    FileUtils.mkdir_p(%w[lib ext].map { |part| File.join(place, part, *(name if part == "ext")) })
    File.write(File.join(place, "#{name}.gemspec"), "Gem::Specification.new { |s| s.name = #{name.dump}; s.version = \"1\"; s.summary = s.author = \"one\"; s.files = Dir.glob(\"{lib,ext}/**/*\").select { |file| File.file?(file) }; s.extensions = [\"ext/#{name}/extconf.rb\"] }\n")
    File.write(File.join(place, "lib", "#{name}.rb"), "require \"#{name}/#{name}\"\n")
    File.write(File.join(place, "ext", name, "extconf.rb"), "require \"mkmf\"\ncreate_makefile(\"#{name}/#{name}\")\n")
    File.write(File.join(place, "ext", name, "#{name}.c"), "#include <ruby.h>\nstatic VALUE twice(VALUE self, VALUE n) { return LONG2NUM(NUM2LONG(n) * 2); }\nvoid Init_#{name}(void) { rb_define_singleton_method(rb_define_module(\"#{name.capitalize}\"), \"twice\", twice, 1); }\n")
    ok(tool("gem"), "build", "#{name}.gemspec", chdir: place)
    ok(tool("gem"), "install", "--local", "--no-document", "--install-dir", own, File.join(place, "#{name}-1.gem"))
  end

  def answers(app)
    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    log = File.join(@work, "#{File.basename(app)}.log")
    pid = Process.spawn(environment, "bin/rails", "server", "-b", "127.0.0.1", "-p", port.to_s, unsetenv_others: true, chdir: app, in: File::NULL, out: log, err: [:child, :out], pgroup: true)
    runs = nil
    text = %w[/up /].map do |page|
      answer = reach(pid, port, page) or return ["no answer\n#{File.readlines(log).last(20).join}", runs]
      runs ||= File.readlink("/proc/#{pid}/exe")
      "== #{page} #{answer.code} #{answer["Content-Type"]}\n#{alike(answer.body.to_s.dup.force_encoding("UTF-8"), app, port)}\n"
    end
    [text.join, runs]
  ensure
    Process.kill("TERM", -pid) rescue nil
    Process.wait(pid) rescue nil
  end

  def reach(pid, port, page)
    ends = now + 120
    begin
      Net::HTTP.start("127.0.0.1", port, read_timeout: 120) { |http| http.get(page) }
    rescue Errno::ECONNREFUSED
      return if Process.wait(pid, Process::WNOHANG) || now > ends

      sleep(0.2)
      retry
    end
  end

  def alike(text, app, port)
    places(app).reduce(text) { |made, (place, name)| made.gsub(place, name) }.gsub(":#{port}", ":PORT").gsub(/((?:authenticity_token|csrf-token|csp-nonce)" (?:value|content)=")[^"]*/, "\\1TOKEN").gsub(/nonce="[^"]*"/, "nonce=\"NONCE\"").gsub(/(session_id[^&]*&quot;|data-session-id=')[^&']*/, "\\1TOKEN").gsub(/\d{4}-\d\d-\d\dT[\d:.]+Z/, "TIME")
  end

  def places(app)
    prefix = File.dirname(@given.fetch("ruby"), 2)
    made = engine && gems.sub(prefix, File.dirname(engine, 2))
    [*(made && [[made, "GEMS"], [made.delete_prefix("#{@app}/"), "GEMS"]]), [gems, "GEMS"], [own, "GEMS"], [app, "APP"]]
  end

  def engine = Dir.glob(File.join(@app, PLACE, "outputs", "*", "engine", "made")).max_by { |file| File.mtime(file) }

  def held = Dir.glob(File.join(@app, PLACE, "**", "*")).select { |file| File.file?(file) && !File.symlink?(file) }.to_h { |file| [file.delete_prefix("#{@app}/"), File.stat(file).then { |stat| [stat.size, stat.mtime.to_r] }] }

  def wherever(files) = files.transform_keys { |file| file.sub(%r{\A(#{PLACE}/outputs/)[^/]+}, "\\1KEY") }

  def differing(before, after) = after.reject { |file, stat| before[file] == stat }.keys + (before.keys - after.keys)

  def gems = @gems ||= ok(@given.fetch("ruby"), "-e", "print Gem.dir")

  def own = File.join(@work, "gems")

  def tool(name) = File.join(File.dirname(@given.fetch("ruby")), name)

  def path = [File.dirname(@given.fetch("ruby")), @given["lean"], "/usr/bin", "/bin"].compact

  def environment
    home = File.join(@work, "home")
    FileUtils.mkdir_p(File.join(home, ".bundle"))
    File.write(File.join(home, ".bundle", "config"), @config) unless File.exist?(File.join(home, ".bundle", "config"))
    { "HOME" => home, "LANG" => "C.UTF-8", "PATH" => path.join(":"), "CRUBY_SOURCE" => @given.fetch("cruby"), "PICORUBY_SOURCE" => @given.fetch("picoruby"), "GIT_CONFIG_COUNT" => "2",
      "GIT_CONFIG_KEY_0" => "url.#{File.join(@work, "own.git")}.insteadOf", "GIT_CONFIG_VALUE_0" => LINE[/https:[^"]+/], "GIT_CONFIG_KEY_1" => "safe.directory", "GIT_CONFIG_VALUE_1" => "*", "GEMSRC_SKIP" => "1", "GEM_HOME" => own }.merge(ENV.slice("TMPDIR"))
  end

  def command(place, *words, more: {})
    text, status = Open3.capture2e(environment.merge(more), *words, unsetenv_others: true, chdir: place)
    [text, status.exitstatus || "signal #{status.termsig}"]
  end

  def ok(*words, **options)
    text, status = Open3.capture2e(*words, **options)
    status.success? ? text : abort("#{words.join(" ")}: #{status}\n#{text}")
  end

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

ENV.delete_if { |name, _| name.start_with?("GIT_") } if $PROGRAM_NAME == __FILE__
Dir.mktmpdir { |work| Stand.alone(true) { EntryCheck.new(File.realpath(work)).start } } if $PROGRAM_NAME == __FILE__
