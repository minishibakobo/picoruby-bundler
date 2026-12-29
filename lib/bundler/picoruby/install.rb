module Bundler
  module Picoruby
    module Install
      FILES = File.expand_path("../../../picoruby", __dir__)
      COMMANDS_OF_RUBY = %w[bundle bundler gem].freeze
      ROOT = File.expand_path("../../..", __dir__)
      BUILD_FILES = %w[lib/bundler/picoruby/build_gem.rb lib/bundler/picoruby/extensions.rb mrbgems/picoruby-cruby-api/headers.rb].freeze
      # What the PicoRuby that is being installed says of its C API and of the features it is asked about
      DESCRIBE = "puts CRubyApi.describe(ARGV.shift), ARGV.select { CRubyApi.provides?(it) }"

      def self.run(prefix, binary)
        prefix = File.expand_path(prefix)
        unless replaceable?(prefix)
          return Picoruby.fail_with("picoruby: #{prefix} exists and is not a directory that bundle picoruby install made", 1)
        end
        FileUtils.mkdir_p(prefix)
        prefix = File.realpath(prefix)
        config = config_of(prefix)
        copy_ruby_files(config)
        home = File.join(prefix, "lib", "picoruby")
        FileUtils.rm_rf(home)
        copy_home(home, config)
        copy_extensions(config.first.fetch("rubyarchdir"), binary)
        copy_commands(prefix, home, binary)
        puts prefix
        0
      end

      def self.replaceable?(prefix)
        !File.exist?(prefix) || File.directory?(prefix) && (Dir.empty?(prefix) || File.file?(File.join(prefix, "lib", "picoruby", "boot.rb")))
      end

      def self.config_of(prefix)
        [RbConfig::CONFIG, RbConfig::MAKEFILE_CONFIG].map do |config|
          moved = config.transform_values { it.is_a?(String) ? it.gsub(/#{Regexp.escape(RbConfig::TOPDIR)}(?=\/|\s|["']|\z)/) { prefix } : it }
          moved.merge("prefix" => prefix, "bindir" => File.join(prefix, "bin"), "ruby_install_name" => "ruby", "RUBY_INSTALL_NAME" => "ruby", "EXEEXT" => "", "DLEXT" => Extensions::DLEXT)
        end
      end

      def self.copy_ruby_files(config)
        from, to = RbConfig::CONFIG.fetch("rubylibdir"), config.first.fetch("rubylibdir")
        FileUtils.rm_rf(to)
        Dir.glob("**/*", File::FNM_DOTMATCH, base: from).each do |path|
          next if path.start_with?("#{RbConfig::CONFIG.fetch("arch")}/") || !File.file?(File.join(from, path))
          copy(File.join(from, path), File.join(to, path))
        end
        gems = File.join(config.first.fetch("rubylibprefix"), "gems", config.first.fetch("ruby_version"))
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

      def self.copy_home(home, config)
        lib = File.join(home, "lib")
        copy(File.join(FILES, "lib", "rbconfig.rb"), File.join(lib, "rbconfig.rb"))
        [File.join(FILES, "prefix"), File.join(FILES, "lib")].each do |from|
          Dir.glob("rubygems/defaults/**/*.rb", base: from).each { copy(File.join(from, it), File.join(lib, it)) }
        end
        copy(File.join(FILES, "prefix", "boot.rb"), File.join(home, "boot.rb"))
        Picoruby.write_file(File.join(home, "ruby.rb"), "require #{File.join(home, "boot.rb").inspect}\n#{File.read(File.join(FILES, "bin", "ruby.rb"))}")
        BUILD_FILES.each { copy(File.join(source_of_build, it), File.join(home, "build", it)) }
        Picoruby.write_file(File.join(home, "build.literals"), Picoruby.literals("CRUBY" => on_picoruby? ? PicorubyBundler::CRUBY : RbConfig.ruby))
        Picoruby.write_file(File.join(home, "rbconfig.literals"), Picoruby.literals(
          "TOPDIR" => config.first.fetch("prefix"), "DESTDIR" => "", "CONFIG" => config.first, "MAKEFILE_CONFIG" => config.last
        ))
      end

      def self.on_picoruby? = RUBY_DESCRIPTION.start_with?("picoruby")
      def self.source_of_build = on_picoruby? && File.directory?(File.join(PicorubyBundler::HOME, "build")) ? File.join(PicorubyBundler::HOME, "build") : ROOT

      # The extensions of the gems that come with Ruby
      def self.copy_extensions(to, binary)
        FileUtils.rm_rf(to)
        directories = on_picoruby? ? [RbConfig::CONFIG.fetch("rubyarchdir")] : build_default_extensions(binary)
        directories.each do |from|
          Dir.glob("**/*.#{Extensions::DLEXT}", base: from).each { copy(File.join(from, it), File.join(to, it), 0o755) }
        end
      end

      def self.build_default_extensions(binary)
        records = Extensions.records(Bundler.rubygems.default_stubs.map(&:to_spec))
        output, status = Open3.capture2(File.expand_path(binary), "-e", DESCRIBE, Extensions::CACHE, *records.flat_map { it["features"] })
        status.success? or raise "picoruby: #{binary} does not run"
        digest, *provided = output.lines(chomp: true)
        missing = records.reject { |record| (record["features"] - provided).empty? }
        Bundler.with_unbundled_env { Extensions.build_all(digest, missing) }.compact
      end

      def self.copy_commands(prefix, home, binary)
        bin = File.join(prefix, "bin")
        picoruby = File.join(bin, "picoruby")
        copy(binary, picoruby, 0o755)
        Picoruby.write_file(File.join(bin, "ruby"), Picoruby.ruby_command_source([File.join(home, "ruby.rb")], "picoruby=#{Shellwords.escape(picoruby)}"), 0o755)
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
