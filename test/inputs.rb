require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"
require "bundler"
require_relative "../lib/generator/pin"

module Inputs
  ROOT = File.expand_path("..", __dir__)
  CACHE = File.expand_path(ENV["CHECK_CACHE"] || File.join(Dir.tmpdir, "picoruby-bundler-#{Process.uid}"))
  GENERATOR = File.join(ROOT, "bin", "generate")
  PICORUBY = "https://github.com/picoruby/picoruby"
  Failure = Class.new(StandardError)

  module_function

  def shell(*command, log: nil, **options)
    output, status = Open3.capture2e(*command, **options)
    File.binwrite(log, output) if log
    raise Failure, "#{command.grep(String).join(" ")}: #{status}\n#{output.lines.last(20).join}" unless status.success?

    output
  end

  def picoruby_revision
    @picoruby_revision ||= ENV["PICORUBY_REVISION"] || shell("git", "ls-remote", PICORUBY, "HEAD")[/\h{40}/]
  end

  def picoruby
    directory = File.join(CACHE, "picoruby", picoruby_revision)
    placed(directory) do |partial|
      shell("git", "clone", PICORUBY, partial)
      shell("git", "-C", partial, "checkout", "--detach", picoruby_revision)
      shell("git", "-C", partial, "submodule", "update", "--init", "--recursive")
    end
  end

  def picoruby_copy(directory) = copy(picoruby, directory)

  def copy(original, directory)
    FileUtils.mkdir_p(directory)
    Dir.children(original).sort.each { |file| FileUtils.cp_r(File.join(original, file), directory) unless file == ".git" }
    directory
  end

  def cruby_source
    source = ENV["CRUBY_SOURCE"] ? File.expand_path(ENV["CRUBY_SOURCE"]) : fetched_cruby
    Pin.check(source)
    source
  rescue Pin::Mismatch => error
    raise Failure, error.message
  end

  def fetched_cruby
    placed(File.join(CACHE, "cruby", Pin::REVISION)) do |partial|
      FileUtils.mkdir_p(partial)
      archive = "#{partial}.tar.gz"
      shell("curl", "-fsSL", "-o", archive, "https://cache.ruby-lang.org/pub/ruby/#{Pin::VERSION[/\A\d+\.\d+/]}/ruby-#{Pin::VERSION}.tar.gz")
      shell("tar", "xzf", archive, "-C", partial, "--strip-components=1")
      FileUtils.rm(archive)
    end
  end

  def placed(directory)
    return directory if File.directory?(directory)

    partial = "#{directory}.partial"
    FileUtils.rm_rf(partial)
    FileUtils.mkdir_p(File.dirname(directory))
    yield partial
    File.rename(partial, directory)
    directory
  end

  def watched(environment, *command, **options)
    Open3.popen2(environment, *command, **options) do |input, output, thread|
      input.close
      [output.read, thread.pid, thread.value]
    end
  end

  def beside(name) = File.join(File.dirname(RbConfig.ruby), name)

  def apps = Dir.glob("*/Gemfile", base: File.join(__dir__, "apps")).sort.map { |file| File.dirname(file) }

  def lock(app)
    placed(File.join(CACHE, "locks", app)) do |partial|
      FileUtils.mkdir_p(partial)
      FileUtils.cp(File.join(__dir__, "apps", app, "Gemfile"), partial)
      shell({ "BUNDLE_GEMFILE" => File.join(partial, "Gemfile") }, RbConfig.ruby, beside("bundle"), "lock", chdir: partial)
    end
    File.join(CACHE, "locks", app, "Gemfile.lock")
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
    kept = File.join(CACHE, "rubygems")
    FileUtils.mkdir_p(kept)
    waiting = versions.dup
    lacking = []
    Array.new(8) do
      Thread.new do
        while (name, version = waiting.shift)
          file = "#{name}-#{version}.gem"
          system(RbConfig.ruby, beside("gem"), "fetch", name, "--version", version, "--platform", "ruby", chdir: kept, out: File::NULL, err: File::NULL) unless File.exist?(File.join(kept, file))
          File.exist?(File.join(kept, file)) ? FileUtils.cp(File.join(kept, file), directory) : lacking << "#{name} #{version}"
        end
      end
    end.each(&:join)
    raise Failure, "no source of these RubyGem packages\n#{lacking.sort.join("\n")}" if lacking.any?

    directory
  end

  def generate(rubygems, output, picoruby:, ruby: RbConfig.ruby, source: cruby_source)
    raise Failure, "no generator at #{GENERATOR.delete_prefix("#{ROOT}/")}" unless File.file?(GENERATOR)

    shell(ruby, GENERATOR, rubygems, source, picoruby, picoruby_revision, output)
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
