require "fileutils"
require "open3"
require "rbconfig"

module Inputs
  ROOT = File.expand_path("..", __dir__)
  CACHE = File.join(__dir__, "cache")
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

  def picoruby_copy(directory)
    original = picoruby
    FileUtils.mkdir_p(directory)
    Dir.children(original).sort.each { |file| FileUtils.cp_r(File.join(original, file), directory) unless file == ".git" }
    directory
  end

  def cruby_source
    return File.expand_path(ENV["CRUBY_SOURCE"]) if ENV["CRUBY_SOURCE"]

    placed(File.join(CACHE, "cruby", RUBY_VERSION)) do |partial|
      FileUtils.mkdir_p(partial)
      archive = "#{partial}.tar.gz"
      shell("curl", "-fsSL", "-o", archive, "https://cache.ruby-lang.org/pub/ruby/#{RUBY_VERSION[/\A\d+\.\d+/]}/ruby-#{RUBY_VERSION}.tar.gz")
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

  def generate(rubygem, output, picoruby:, ruby: RbConfig.ruby, source: cruby_source)
    raise Failure, "no generator at #{GENERATOR.delete_prefix("#{ROOT}/")}" unless File.file?(GENERATOR)

    shell(ruby, GENERATOR, rubygem, source, picoruby, picoruby_revision, output)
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
