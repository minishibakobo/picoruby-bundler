module Bundler
  module Picoruby
    module Install
      FILES = File.expand_path("../../../picoruby", __dir__)
      COMMANDS_OF_RUBY = %w[bundle bundler gem].freeze
      ROOT = File.expand_path("../../..", __dir__)
      BUILD_FILES = %w[lib/bundler/picoruby/build_gem.rb lib/bundler/picoruby/extensions.rb mrbgems/picoruby-cruby-api/headers.rb].freeze
      DISTRIBUTOR_FILE = "rubygems/defaults/operating_system.rb"
      DESCRIBE = "puts CRubyApi.describe(ARGV.shift), ARGV.select { CRubyApi.provides?(it) }"

      def self.run(prefix, binary, compiled = [])
        prefix = File.expand_path(prefix)
        unless replaceable?(prefix)
          return Picoruby.fail_with("picoruby: #{prefix} exists and is not a directory that bundle picoruby install made", 1)
        end
        FileUtils.mkdir_p(prefix)
        prefix = File.realpath(prefix)
        copy_ruby_files(prefix)
        home = File.join(prefix, "lib", "picoruby")
        FileUtils.rm_rf(home)
        copy_home(home, prefix, compiled)
        copy_extensions(moved("rubyarchdir", prefix), binary)
        copy_commands(prefix, home, binary)
        0
      end

      def self.replaceable?(prefix)
        !File.exist?(prefix) || File.directory?(prefix) && (Dir.empty?(prefix) || File.file?(File.join(prefix, "lib", "picoruby", "boot.rb")))
      end

      def self.moved(key, prefix) = RbConfig::CONFIG.fetch(key).sub(/\A#{Regexp.escape(RbConfig::TOPDIR)}(?=\/)/) { prefix }

      def self.copy_ruby_files(prefix)
        from, to = RbConfig::CONFIG.fetch("rubylibdir"), moved("rubylibdir", prefix)
        FileUtils.rm_rf(to)
        ruby_files(from).each { copy(File.join(from, it), File.join(to, it)) }
        copy(File.join(RbConfig::CONFIG.fetch("rubyarchdir"), "rbconfig.rb"), File.join(moved("rubyarchdir", prefix), "rbconfig.rb"))
        Dir.glob("rubygems/**/*.rb", base: FILES).each { copy(File.join(FILES, it), File.join(to, it)) } unless on_picoruby?
        copy_default_gems(File.join(moved("rubylibprefix", prefix), "gems", RbConfig::CONFIG.fetch("ruby_version")))
      end

      def self.ruby_files(directory)
        Dir.glob("**/*", File::FNM_DOTMATCH, base: directory).select do |path|
          path != DISTRIBUTOR_FILE && !path.start_with?("#{RbConfig::CONFIG.fetch("arch")}/") && File.file?(File.join(directory, path))
        end
      end

      def self.copy_default_gems(gems)
        defaults = File.join(gems, "specifications", "default")
        FileUtils.rm_rf(defaults)
        Dir.glob(File.join(Gem.default_dir, "specifications", "default", "*.gemspec")).each do |specification|
          copy(specification, File.join(defaults, File.basename(specification)))
          default = Gem::Specification.load(specification)
          default.executables.each do |name|
            path = File.join("gems", default.full_name, default.bindir, name)
            copy(File.join(Gem.default_dir, path), File.join(gems, path)) if File.file?(File.join(Gem.default_dir, path))
          end
        end
      end

      def self.copy_home(home, prefix, compiled)
        copy(File.join(FILES, "boot.rb"), File.join(home, "boot.rb"))
        Picoruby.write_file(File.join(home, "ruby.rb"), "require #{File.join(home, "boot.rb").inspect}\n#{File.read(File.join(FILES, "ruby.rb"))}")
        BUILD_FILES.each { copy(File.join(source_of_build, it), File.join(home, "build", it)) }
        values = { "CRUBY" => on_picoruby? ? PicorubyBundler::CRUBY : RbConfig.ruby, "VERSION" => RUBY_VERSION, "RBCONFIG" => File.join(moved("rubyarchdir", prefix), "rbconfig.rb"), "COMPILED" => compiled }
        Picoruby.write_file(File.join(home, "build.literals"), "#{values.inspect}\n")
      end

      def self.on_picoruby? = RUBY_DESCRIPTION.start_with?("picoruby")
      def self.source_of_build = on_picoruby? && File.directory?(File.join(PicorubyBundler::HOME, "build")) ? File.join(PicorubyBundler::HOME, "build") : ROOT

      def self.copy_extensions(to, binary)
        directories = on_picoruby? ? [RbConfig::CONFIG.fetch("rubyarchdir")] : build_default_extensions(binary)
        directories.each do |from|
          Dir.glob("**/*.#{Extensions::DLEXT}", base: from).each { copy(File.join(from, it), File.join(to, it), 0o755) }
        end
      end

      def self.build_default_extensions(binary)
        records = Extensions.default_records
        output, status = Open3.capture2(File.expand_path(binary), "-e", DESCRIBE, Extensions::CACHE, *records.flat_map { it["features"] })
        status.success? or raise "picoruby: #{binary} does not run"
        digest, *provided = output.lines(chomp: true)
        missing = records.select { |record| record["features"].empty? || (record["features"] - provided).any? }
        Bundler.with_unbundled_env { Extensions.build_all(digest, missing) }.compact
      end

      def self.copy_commands(prefix, home, binary)
        bin = File.join(prefix, "bin")
        picoruby = File.join(bin, "picoruby")
        copy(binary, picoruby, 0o755)
        Picoruby.write_file(File.join(bin, "ruby"), Picoruby.ruby_command_source(picoruby, File.join(home, "ruby.rb")), 0o755)
        COMMANDS_OF_RUBY.each do |name|
          Picoruby.write_file(File.join(bin, name), command_source(name), 0o755)
        end
      end

      def self.command_source(name)
        return %(#!/usr/bin/env ruby\nrequire "rubygems"\nrequire "rubygems/gem_runner"\nGem::GemRunner.new.run(ARGV.clone)\n) if name == "gem"
        %(#!/usr/bin/env ruby\nrequire "rubygems"\nload Gem.activate_bin_path("bundler", #{name.inspect}, ">= 0.a")\n)
      end

      def self.copy(from, to, mode = 0o644) = Picoruby.write_file(to, File.binread(from), mode)
    end
  end
end
