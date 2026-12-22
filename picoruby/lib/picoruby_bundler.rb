module PicorubyBundler
  ORIGINAL_PREFIX = "BUNDLER_ORIG_"
  INTENTIONALLY_NIL = "BUNDLER_ENVIRONMENT_PRESERVER_INTENTIONALLY_NIL"

  class << self
    attr_reader :bundle

    def find_gemfile
      given = ENV["BUNDLE_GEMFILE"]
      return given if given && !given.empty?
      current = Dir.pwd
      loop do
        %w[gems.rb Gemfile].each do |name|
          path = File.join(current, name)
          return path if File.file?(path)
        end
        parent = File.dirname(current)
        return nil if parent == current
        current = parent
      end
    end

    def lockfile(gemfile)
      given = ENV["BUNDLE_LOCKFILE"]
      return given if given && !given.empty?
      File.basename(gemfile) == "gems.rb" ? gemfile.sub(/rb\z/, "locked") : "#{gemfile}.lock"
    end

    def setup
      return if @bundle
      gemfile = find_gemfile
      return unless gemfile
      path = File.expand_path(gemfile)
      dir = File.join(HOME, "bundles", path)
      bundle = read(dir, path)
      unless bundle
        _, status = Process.wait2(Process.spawn(CRUBY, SETUP_BUNDLE, HOME))
        exit status.exitstatus || 1 unless status.success?
        bundle = eval(File.read(File.join(dir, "bundle.literals")))
      end
      @bundle = bundle
      add_load_path(bundle["load_path"])
      Gem.load_literals(File.join(dir, "rubygems.literals"))
      set_environment(bundle["environment"].merge("BUNDLE_GEMFILE" => gemfile))
    end

    def add_load_path(paths)
      index = $LOAD_PATH.index(STDLIB.first) || $LOAD_PATH.size
      $LOAD_PATH[index, 0] = paths.reject { $LOAD_PATH.include?(it) }
    end

    private

    def read(dir, gemfile)
      files = %w[bundle.literals rubygems.literals].map { File.join(dir, it) }
      lock = File.expand_path(lockfile(gemfile))
      return nil unless [gemfile, lock, *files].all? { File.file?(it) }
      sources = [gemfile, lock, File.join(File.dirname(gemfile), ".bundle", "config")].select { File.file?(it) }
      written = files.map { File.mtime(it) }.min
      return nil if sources.any? { File.mtime(it) > written }
      bundle = eval(File.read(files.first))
      bundle["environment"].fetch("BUNDLE_LOCKFILE", lock) == lock ? bundle : nil
    end

    def set_environment(environment)
      environment.each do |key, value|
        case key
        when "PATH" then prepend(key, [File.join(HOME, "bin"), value], ":")
        when "RUBYLIB" then prepend(key, [value].reject(&:empty?), ":")
        when "RUBYOPT" then set(key, [value, ENV[key]].compact.join(" ")) unless ENV[key].to_s.include?(value)
        else set(key, value)
        end
      end
    end

    def prepend(key, values, separator) = set(key, (values + ENV[key].to_s.split(separator)).uniq.join(separator))

    def set(key, value)
      ENV["#{ORIGINAL_PREFIX}#{key}"] ||= ENV[key] || INTENTIONALLY_NIL
      ENV[key] = value
    end
  end
end
