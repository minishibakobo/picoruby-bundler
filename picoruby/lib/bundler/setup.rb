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

  def self.require(*groups)
    wanted = groups.empty? ? ["default"] : groups.map(&:to_s)
    PicorubyBundler.bundle["requires"].each do |_name, entry_groups, file, retry_with_slash, extensions|
      next if (entry_groups & wanted).empty?
      next unless __picoruby_loadable?(file, extensions)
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

  def self.__picoruby_loadable?(file, extensions)
    extensions.nil? || __picoruby_replaced?(file) || (!extensions.empty? && extensions.all? { __picoruby_replaced?(it) })
  end

  def self.__picoruby_replaced?(feature)
    PicorubyBundler.const_defined?(:EXTENSIONS) && PicorubyBundler::EXTENSIONS.include?(feature) || $LOADED_FEATURES.include?(feature) || !extern(feature).nil? || PicorubyBundler::LIBS.any? { File.file?(File.join(it, "#{feature}.rb")) || File.file?(File.join(it, "#{feature}.so.rb")) }
  end
end

PicorubyBundler.setup
