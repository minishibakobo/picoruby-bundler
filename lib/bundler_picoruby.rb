require "digest"
require "fileutils"
require "json"
require "rbconfig"
require "yaml"
require_relative "generator/made"
require_relative "generator/sources"

class BundlerPicoRuby
  class Failure < Bundler::BundlerError
    status_code(1)

    def initialize(text) = super("bundler-picoruby: #{text}")
  end

  NAME = "bundler-picoruby"
  TOOLS = %w[gcc clang lean make rake git curl tar].freeze
  OWN = /\A(?:GEM_HOME|GEM_PATH|RUBYLIB|BUNDLE_BIN_PATH|BUNDLER_(?:SETUP|VERSION|ORIG_\w+))\z/
  PLACED = /\ABUNDLE_(?:PATH|PLUGINS|DEPLOYMENT|FROZEN|LOCKFILE|APP_CONFIG|AUTO_INSTALL)/
  OURS = { "BUNDLE_PATH__SYSTEM" => "true", "BUNDLE_DEPLOYMENT" => "false", "BUNDLE_FROZEN" => "true", "BUNDLE_AUTO_INSTALL" => "false" }.freeze

  def self.asked? = installing? || caller_locations.any? { |place| File.basename(place.path) == "setup.rb" && File.basename(File.dirname(place.path)) == "bundler" || place.base_label == "setup" && File.basename(place.path) == "bundler.rb" }

  def self.installing? = caller_locations.any? { |place| place.base_label == "auto_install" && File.basename(place.path) == "bundler.rb" }

  def self.named?(gemfile)
    asked = Bundler::Plugin::DSL.new
    asked.eval_gemfile(gemfile)
    asked.dependencies.any? { |one| one.name == NAME }
  end

  def initialize(gemfile, lockfile)
    @gemfile, @lockfile = [gemfile, lockfile].map { |file| File.expand_path(file.to_s) }
    @place = File.join(File.dirname(@gemfile), ".bundle", "picoruby")
  end

  def make
    fitting
    FileUtils.mkdir_p(@place)
    File.open(at("lock"), File::RDWR | File::CREAT) do |lock|
      lock.flock(File::LOCK_EX)
      put(at("told"), JSON.generate(key: told["key"])) unless told["lock"] == lock_digest
      locked
      apart
      gather
      generate(lock) unless File.executable?(program(key))
      FileUtils.mkdir_p(File.join(own(lock_digest), "config"))
      put(File.join(own(lock_digest), "config", "config"), YAML.dump(settings))
      put(at("told"), JSON.generate(key: key, lock: lock_digest))
      clean(key)
    end
  end

  def made? = told.then { |made| made["key"] && made["lock"] == lock_digest && stands?(made) }

  def enter
    made = told
    used = made["key"] && hold(made["key"])
    raise Failure, "nothing is made for #{@gemfile} yet, run `bundle install`" unless used && stands?(made)
    raise Failure, "#{@lockfile} is not the one that PicoRuby was made for, run `bundle install`" unless made["lock"] == lock_digest

    own = own(made["lock"])
    environment = ENV.to_h.reject { |name, _| name.match?(OWN) || name.match?(PLACED) }.merge(
      "PATH" => [File.dirname(program(made["key"])), ENV.fetch("PATH", nil)].compact.join(File::PATH_SEPARATOR), "BUNDLE_GEMFILE" => @gemfile, "BUNDLE_LOCKFILE" => File.join(own, "Gemfile.lock"), "BUNDLE_APP_CONFIG" => File.join(own, "config"), "BUNDLE_PLUGINS" => "false"
    )
    exec(environment, program(made["key"]), *words, unsetenv_others: true, close_others: false)
  end

  private

  def at(*names) = File.join(@place, *names).tap { |file| FileUtils.mkdir_p(File.dirname(file)) }

  def put(file, text) = File.file?(file) && File.binread(file) == text.b ? file : File.binwrite(file, text)

  def output(key) = File.join(@place, "outputs", key)

  def program(key) = File.join(output(key), "bin", "ruby")

  def stands?(made) = File.executable?(program(made["key"])) && File.file?(File.join(own(made["lock"]), "Gemfile.lock"))

  def own(lock) = File.join(@place, "locks", Digest::SHA256.hexdigest(lock + File.read(__FILE__))[0, 16])

  def used(key, &) = File.open("#{output(key)}.used", File::RDWR | File::CREAT, &)

  def hold(key)
    FileUtils.mkdir_p(File.join(@place, "outputs"))
    used(key).tap do |file|
      file.flock(File::LOCK_SH)
      file.close_on_exec = false
    end
  end

  def clean(key)
    Dir.glob(output("*")).select { |place| File.directory?(place) && File.basename(place) != key }.each do |place|
      used(File.basename(place)) { |file| file.flock(File::LOCK_EX | File::LOCK_NB) && !runs?(place) && FileUtils.rm_rf([place, file.path]) }
    end
  end

  def runs?(place)
    Dir.glob("/proc/[0-9]*/exe").any? do |link|
      File.readlink(link).start_with?("#{File.realpath(place)}/")
    rescue SystemCallError
      false
    end
  end

  def told = File.file?(at("told")) ? JSON.parse(File.read(at("told"))) : {}

  def lock_digest = File.file?(@lockfile) ? Digest::SHA256.file(@lockfile).hexdigest : ""

  def key = @key ||= Digest::SHA256.hexdigest([Made.here, Made.tools, *cloned.map { |source| source.install_path.to_s }, *Dir.glob(at("given", "*.gem")).sort.map { |file| Digest::SHA256.file(file).hexdigest }].join("\n"))

  def words
    whole = "/proc/self/cmdline"
    return [$PROGRAM_NAME, *ARGV] if Bundler.autoload?(:CLI).nil? || ($PROGRAM_NAME != "-e" && !File.file?(whole))
    raise Failure, "the program given with -e cannot be read on this system" unless File.file?(whole)

    File.binread(whole).split("\0", -1)[1...-1].map { |word| word.force_encoding(Encoding.default_external) }
  end

  def fitting
    running = [RUBY_VERSION, RUBY_REVISION]
    raise Failure, "needs CRuby #{Pin::VERSION} #{Pin::REVISION}, and this is #{running.join(" ")}" unless running == [Pin::VERSION, Pin::REVISION]

    raise Failure, "the configure of CRuby cannot read a place with a blank in its name, and this is #{@place}" if @place.match?(/\s/)

    places = [File.dirname(RbConfig.ruby), *ENV.fetch("PATH", "").split(File::PATH_SEPARATOR)]
    lacking = TOOLS.reject { |tool| places.any? { |place| File.file?(File.join(place, tool)) && File.executable?(File.join(place, tool)) } }
    raise Failure, "needs #{lacking.join(", ")}, and PATH has no such tool" if lacking.any?
  end

  def locked
    lock = File.join(own(lock_digest), "Gemfile.lock")
    return if File.file?(lock)

    FileUtils.mkdir_p(File.dirname(lock))
    fresh = "#{lock}.new"
    FileUtils.cp(@lockfile, fresh)
    add(fresh) unless Bundler::LockfileParser.new(File.read(fresh)).platforms.include?(Gem::Platform::RUBY)
    put(fresh, File.read(fresh).sub(/^CHECKSUMS\r?\n(?: .*\n)*(?:\r?\n)?/, ""))
    File.rename(fresh, lock)
  end

  def add(lock)
    Bundler.with_unbundled_env do
      text, status = Open3.capture2e({ "BUNDLE_GEMFILE" => @gemfile, "BUNDLE_LOCKFILE" => lock, "BUNDLE_PLUGINS" => "false" }, RbConfig.ruby, Gem.bin_path("bundler", "bundle"), "lock", "--add-platform", "ruby")
      raise Failure, "no lock for RubyGems as source\n#{text}" unless status.success?
    end
  end

  def parsed = @parsed ||= Bundler::LockfileParser.new(File.read(File.join(own(lock_digest), "Gemfile.lock")))

  def wanted
    @wanted ||= begin
      specs = parsed.specs.group_by(&:name)
      names = Bundler.definition.requested_dependencies.map(&:name)
      names.each { |name| specs.fetch(name, []).flat_map(&:dependencies).each { |one| names << one.name unless names.include?(one.name) } }
      specs.values_at(*names).compact.flatten
    end
  end

  def apart
    places = wanted.map(&:source).uniq.grep(Bundler::Source::Path)
    built = places.flat_map { |source| source.specs.select { |spec| spec.extensions.any? }.map(&:name) }.uniq
    raise Failure, "a RubyGem from git or a directory that has an extension is not made yet: #{built.join(", ")}" if built.any?

    told = wanted.map(&:name).uniq.select { |name| Bundler.settings["build.#{name}"] }
    raise Failure, "the options of `bundle config build` are not used yet: #{told.join(", ")}" if told.any?
  end

  def cloned = @cloned ||= wanted.map(&:source).uniq.grep(Bundler::Source::Git)

  def clone(output)
    place = File.join(output, Gem.default_dir.delete_prefix("#{RbConfig::CONFIG.fetch("prefix")}/"), "bundler", "gems")
    cloned.each do |source|
      FileUtils.mkdir_p(place)
      FileUtils.cp_r(source.install_path, File.join(place, source.install_path.basename), preserve: true)
    end
  end

  def gather
    FileUtils.mkdir_p(at("given"))
    asked = wanted.select { |spec| spec.source.instance_of?(Bundler::Source::Rubygems) }.group_by { |spec| [spec.name, spec.version.to_s] }
    (Dir.children(at("given")) - asked.keys.map { |pair| "#{pair.join("-")}.gem" }).each { |file| File.delete(at("given", file)) }
    lacking = asked.keys.reject { |name, version| found("#{name}-#{version}.gem") || fetched(name, version, asked[[name, version]].first) }
    raise Failure, "no source of these RubyGems: #{lacking.map { |pair| pair.join(" ") }.join(", ")}" if lacking.any?
  end

  def found(file)
    kept = [at("rubygems"), *Gem.path.map { |path| File.join(path, "cache") }, Bundler.app_cache.to_s].map { |place| File.join(place, file) }.find { |path| File.file?(path) }
    kept && !(File.file?(at("given", file)) && FileUtils.identical?(kept, at("given", file))) && FileUtils.cp(kept, at("given", file))
    kept
  end

  def fetched(name, version, spec)
    FileUtils.mkdir_p(at("rubygems"))
    sources = spec.source.remotes.flat_map { |remote| ["--source", remote.to_s] }
    Open3.capture2e(RbConfig.ruby, File.join(File.dirname(RbConfig.ruby), "gem"), "fetch", name, "--version", version, "--platform", "ruby", *sources, chdir: at("rubygems"))
    found("#{name}-#{version}.gem")
  end

  def generate(lock)
    sources = Sources.new(at("sources"))
    Bundler.ui.info("bundler-picoruby: reading the sources of CRuby and PicoRuby")
    cruby, picoruby = sources.cruby, sources.picoruby
    Bundler.ui.info("bundler-picoruby: making what PicoRuby runs, the first time takes long, see #{at("log")}")
    fresh = at("output.new")
    done = Bundler.with_unbundled_env do
      system(RbConfig.ruby, File.join(Made::ROOT, "bin", "generate"), at("given"), cruby, picoruby, Pin::PICORUBY_REVISION, fresh, @place, out: at("log"), err: [:child, :out], lock.fileno => lock.fileno)
    end
    raise Failure, "not made, see #{at("log")}\n#{File.readlines(at("log")).last(10).join}" unless done

    clone(fresh)
    FileUtils.rm_rf(output(key))
    FileUtils.mkdir_p(File.dirname(output(key)))
    File.rename(fresh, output(key))
  rescue Sources::Failure => error
    raise Failure, error.message
  end

  def settings
    file = File.join(Bundler.app_config_path.to_s, "config")
    (File.file?(file) ? YAML.safe_load(File.read(file)) || {} : {}).reject { |name, _| name.match?(PLACED) }.merge(OURS)
  end
end
