require "pathname"
require "picoruby_bundler"

module Bundler
  class BundlerError < StandardError
    def self.status_code(code) = define_method(:status_code) { code }
  end

  class GemRequireError < BundlerError
    attr_reader :orig_exception

    def initialize(orig_exception, msg)
      full_message = msg + "\nGem Load Error is: #{orig_exception.message}\n" \
                     "Backtrace for gem load error is:\n" \
                     "#{orig_exception.backtrace.join("\n")}\n" \
                     "Bundler Error Backtrace:\n"
      super(full_message)
      @orig_exception = orig_exception
    end

    status_code(24)
  end

  def self.root = Pathname.new(File.dirname(default_gemfile))

  def self.default_gemfile = Pathname.new(File.expand_path(PicorubyBundler.find_gemfile))

  def self.default_lockfile = Pathname.new(PicorubyBundler.lockfile(default_gemfile.to_s))

  def self.original_env = PicorubyBundler.original_env

  # The environment as it was, without what Bundler itself had put there
  def self.unbundled_env
    environment = original_env.reject { |key, _| key.start_with?("BUNDLE_", "BUNDLER_") }
    environment["RUBYOPT"] = environment["RUBYOPT"].split.reject { it.include?("bundler/setup") }.join(" ") if environment["RUBYOPT"]
    environment
  end

  def self.with_original_env(&) = with_env(original_env, &)

  def self.with_unbundled_env(&) = with_env(unbundled_env, &)

  def self.with_env(environment)
    backup = ENV.to_hash
    ENV.replace(environment)
    yield
  ensure
    ENV.replace(backup)
  end
  private_class_method :with_env

  def self.bundle_path = Pathname.new(PicorubyBundler.bundle["bundle_path"])

  def self.require(*groups)
    wanted = groups.empty? ? ["default"] : groups.map(&:to_s)
    PicorubyBundler.bundle["requires"].each do |_name, entry_groups, file, retry_with_slash|
      next if (entry_groups & wanted).empty?
      required = file
      begin
        ::Kernel.require required
      rescue LoadError => e
        raise GemRequireError.new(e, "There was an error while trying to load the gem '#{file}'.") unless retry_with_slash && e.path == required
        if required.include?("-")
          required = required.tr("-", "/")
          retry
        end
      rescue StandardError => e
        raise GemRequireError.new(e, "There was an error while trying to load the gem '#{file}'.")
      end
    end
  end
end

PicorubyBundler.setup
Bundler::ORIGINAL_ENV = Bundler.original_env
