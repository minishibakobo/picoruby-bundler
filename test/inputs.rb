require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"
require "bundler"
require_relative "../lib/generator/sources"

module Inputs
  ROOT = File.expand_path("..", __dir__)
  CACHE = File.expand_path(ENV["CHECK_CACHE"] || File.join(Dir.tmpdir, "picoruby-bundler-#{Process.uid}"))
  PUBLISHED, KEPT = %w[published rubygems].map { |name| File.join(CACHE, name) }
  GENERATOR = File.join(ROOT, "bin", "generate")
  Failure = Sources::Failure

  module_function

  def shell(...) = Sources.shell(...)

  def picoruby_revision = ENV["PICORUBY_REVISION"] || Pin::PICORUBY_REVISION

  def sources = Sources.new(CACHE, picoruby_revision)

  def picoruby = sources.picoruby

  def picoruby_copy(directory) = copy(picoruby, directory)

  def copy(original, directory)
    FileUtils.mkdir_p(directory)
    Dir.children(original).sort.each { |file| FileUtils.cp_r(File.join(original, file), directory) unless file == ".git" }
    directory
  end

  def cruby_source = sources.cruby

  def placed(...) = Sources.placed(...)

  def watched(environment, *command, **options)
    Open3.popen2(environment, *command, **options) do |input, output, thread|
      input.close
      [output.read, thread.pid, thread.value]
    end
  end

  def beside(name) = File.join(File.dirname(RbConfig.ruby), name)

  def apps = Dir.glob("*/Gemfile", base: File.join(__dir__, "apps")).sort.map { |file| File.dirname(file) }

  def lock(app)
    file = File.join(CACHE, "locks", app, "Gemfile.lock")
    File.exist?(file) ? file : locked(app)
  end

  def locked(app)
    place = File.join(CACHE, "locks", app)
    Dir.mktmpdir do |work|
      FileUtils.cp(File.join(__dir__, "apps", app, "Gemfile"), work)
      shell({ "BUNDLE_GEMFILE" => File.join(work, "Gemfile") }, RbConfig.ruby, beside("bundle"), "lock", chdir: work)
      FileUtils.mkdir_p(place)
      FileUtils.cp(File.join(work, "Gemfile.lock"), place)
    end
    File.join(place, "Gemfile.lock")
  end

  def rubygem_names
    locked = apps.flat_map { |app| Bundler::LockfileParser.new(File.read(lock(app))).specs.map(&:name) }
    used = Dir.glob(File.join(CACHE, "locks", "*", "used")).sort.flat_map { |file| File.readlines(file).map { |line| line.split.first } }
    (locked + used).uniq
  end

  def closure(versions)
    Dir.mktmpdir do |work|
      gemfile = File.join(work, "Gemfile")
      File.write(gemfile, "source \"https://rubygems.org\"\n#{versions.map { |name, version| "gem #{name.dump}, #{version.dump}\n" }.join}")
      shell({ "BUNDLE_GEMFILE" => gemfile, "BUNDLE_FORCE_RUBY_PLATFORM" => "true" }, RbConfig.ruby, beside("bundle"), "lock", chdir: work)
      Bundler::LockfileParser.new(File.read("#{gemfile}.lock")).specs.map { |spec| [spec.name, spec.version.to_s] }.uniq
    end
  end

  def fetch(versions, directory)
    FileUtils.mkdir_p(directory)
    FileUtils.mkdir_p(KEPT)
    waiting = versions.dup
    lacking = []
    Array.new(8) do
      Thread.new do
        while (name, version = waiting.shift)
          file = "#{name}-#{version}.gem"
          system(RbConfig.ruby, beside("gem"), "fetch", name, "--version", version, "--platform", "ruby", chdir: KEPT, out: File::NULL, err: File::NULL) unless File.exist?(File.join(KEPT, file))
          File.exist?(File.join(KEPT, file)) ? FileUtils.cp(File.join(KEPT, file), directory) : lacking << "#{name} #{version}"
        end
      end
    end.each(&:join)
    raise Failure, "no source of these RubyGem packages, test/gather.rb fetches them\n#{lacking.sort.join("\n")}" if lacking.any?

    directory
  end

  def generate(rubygems, output, picoruby:, ruby: RbConfig.ruby, source: cruby_source, around: [])
    raise Failure, "no generator at #{GENERATOR.delete_prefix("#{ROOT}/")}" unless File.file?(GENERATOR)

    shell(*around, ruby, GENERATOR, rubygems, source, picoruby, picoruby_revision, output)
    raise Failure, "the generator made no bin/ruby" unless File.executable?(File.join(output, "bin", "ruby"))

    File.join(output, "bin")
  end

  def without_ruby(path) = path.split(File::PATH_SEPARATOR).reject { |directory| File.exist?(File.join(directory, "ruby")) }.join(File::PATH_SEPARATOR)

  def judged(name)
    reason = yield
    puts "#{name}: passed"
    puts reason if reason
  rescue Failure => error
    puts "#{name}: FAILED", error.message
    exit(1)
  end
end
