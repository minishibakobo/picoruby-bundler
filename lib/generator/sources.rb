require "fileutils"
require "open3"
require_relative "pin"

class Sources
  Failure = Class.new(StandardError)
  CRUBY = "https://cache.ruby-lang.org/pub/ruby/#{Pin::VERSION[/\A\d+\.\d+/]}/ruby-#{Pin::VERSION}.tar.gz"

  def self.shell(*command, log: nil, **options)
    output, status = Open3.capture2e(*command, **options)
    File.binwrite(log, output) if log
    raise Failure, "#{command.grep(String).join(" ")}: #{status}\n#{output.lines.last(20).join}" unless status.success?

    output
  end

  def self.placed(directory)
    return directory if File.directory?(directory)

    partial = "#{directory}.partial"
    FileUtils.rm_rf(partial)
    FileUtils.mkdir_p(File.dirname(directory))
    yield partial
    File.rename(partial, directory)
    directory
  end

  def initialize(place, revision = Pin::PICORUBY_REVISION) = (@place, @revision = place, revision)

  def cruby
    source = ENV["CRUBY_SOURCE"] ? File.expand_path(ENV["CRUBY_SOURCE"]) : fetched
    Pin.check(source)
    source
  rescue Pin::Mismatch => error
    raise Failure, error.message
  end

  def picoruby
    if (given = ENV["PICORUBY_SOURCE"])
      told = Sources.shell("git", "-C", given, "rev-parse", "HEAD").strip
      raise Failure, "picoruby.pin has #{@revision}, the source of PicoRuby in #{given} is #{told}" unless told == @revision
    
      return File.expand_path(given)
    end

    Sources.placed(File.join(@place, "picoruby", @revision)) do |partial|
      Sources.shell("git", "clone", Pin::PICORUBY, partial)
      Sources.shell("git", "-C", partial, "checkout", "--detach", @revision)
      Sources.shell("git", "-C", partial, "submodule", "update", "--init", "--recursive")
    end
  end

  private

  def fetched
    Sources.placed(File.join(@place, "cruby", Pin::REVISION)) do |partial|
      FileUtils.mkdir_p(partial)
      archive = "#{partial}.tar.gz"
      Sources.shell("curl", "-fsSL", "-o", archive, CRUBY)
      Sources.shell("tar", "xzf", archive, "-C", partial, "--strip-components=1")
      FileUtils.rm(archive)
    end
  end
end
