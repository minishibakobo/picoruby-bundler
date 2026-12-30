require "digest"
require "etc"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "rubygems/ext"
require "rubygems/package"
require "rubygems/remote_fetcher"
require "shellwords"
require "tmpdir"
require_relative "../../../mrbgems/picoruby-cruby-api/headers"

module Bundler
  module Picoruby
    module Extensions
      DLEXT = "mrbso"
      LIBRARY = "picoruby-api"
      NAME = "picoruby_target"
      CACHE = File.join(ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache"), "picoruby-bundler", "extensions").freeze

      class Target
        def initialize(digest)
          @digest = digest
          @functions = File.readlines(File.join(directory, "functions"), chomp: true)
        end

        def directory = File.join(CACHE, @digest)

        def environment = @environment ||= Extensions.create(File.join(directory, "api")) { prepare(it) }.then { { "RUBYOPT" => "-r#{NAME}", "RUBYLIB" => it } }

        private

        def prepare(directory)
          config = RbConfig::MAKEFILE_CONFIG
          headers, arch_headers = RbConfig::CONFIG.fetch_values("rubyhdrdir", "rubyarchhdrdir")
          include_directory, library_directory = %w[include lib].map { File.join(directory, it) }
          FileUtils.mkdir_p([include_directory, library_directory])
          FileUtils.cp_r(File.join(arch_headers, "."), include_directory)
          CRubyApiHeaders.write(headers, include_directory)
          File.write(File.join(library_directory, "api.c"), @functions.map { "char #{it}[16];\n" }.join)
          run = ->(*command) { system(*command.flat_map { Shellwords.split(it) }, chdir: library_directory, exception: true) }
          run.call(RbConfig.expand(config.fetch("CC").dup), "-w -fno-common -c api.c -o api.o")
          run.call(RbConfig.expand(config.fetch("AR").dup), "-rcs lib#{LIBRARY}.a api.o")
          final = File.join(self.directory, "api")
          changes = {
            "DLEXT" => DLEXT, "rubyarchhdrdir" => File.join(final, "include"), "ENABLE_SHARED" => "no", "LIBRUBY" => "$(LIBRUBY_A)",
            "LIBRUBYARG_SHARED" => "", "LIBRUBYARG_STATIC" => "$(LIBRUBYARG)", "LIBRUBYARG" => "-L#{File.join(final, "lib")} -l#{LIBRARY}"
          }
          File.write(File.join(directory, "#{NAME}.rb"), <<~RUBY)
            # Written by picoruby-bundler. It has mkmf build for PicoRuby. RubyGems keeps looking for what CRuby itself loads.
            require "rbconfig"
            Gem.suffixes if defined?(Gem)
            changes = #{changes.inspect}
            RbConfig::MAKEFILE_CONFIG.merge!(changes)
            changes.each { |key, value| RbConfig::CONFIG[key] = RbConfig.expand(value.dup, RbConfig::MAKEFILE_CONFIG.dup) }
          RUBY
        end
      end

      def self.default_records
        Bundler.rubygems.default_stubs.map(&:to_spec).map { [it, features(it)] }.reject { |spec, features| spec.extensions.empty? && features.empty? }.map do |spec, features|
          { "full_name" => spec.full_name, "name" => spec.name, "version" => spec.version.to_s, "features" => features, "arguments" => "" }
        end
      end

      def self.features(spec)
        suffix = ".#{RbConfig::CONFIG.fetch("DLEXT")}"
        spec.files.select { it.end_with?(suffix) }.flat_map { |file| spec.raw_require_paths.filter_map { |path| file.delete_prefix("#{path}/").delete_suffix(suffix) if file.start_with?("#{path}/") } }.uniq.sort
      end

      FUNCTION = /\A_?((?:rb|ruby|onig|onigenc)_\w+)(?:@.*)?\z/

      def self.report(binary, specs, directory)
        output, error, status = Open3.capture3(binary, "-e", "puts CRubyApi.exports")
        return [[false, "C extensions: #{binary} does not tell which functions it has: #{error.lines.first.to_s.chomp}"]] unless status.success?
        functions = output.lines(chomp: true)
        specs.map { |spec| "#{spec.name}-#{spec.version}" }.uniq.filter_map do |name|
          files = Dir.glob(File.join(directory, "*", "*", name, "**", "*.#{DLEXT}"))
          next if files.empty?
          lacking = called_functions(files) - functions
          lacking.empty? ? [true, "the C extension of #{name} calls only functions that PicoRuby has"] : [nil, "the C extension of #{name} may call functions that PicoRuby lacks: #{lacking.join(" ")}"]
        end
      end

      def self.called_functions(files)
        arguments = RUBY_PLATFORM.include?("darwin") ? ["-u"] : ["-D", "--undefined-only"]
        output, status = Open3.capture2("nm", *arguments, *files)
        status.success? or raise "picoruby: nm failed for #{files.join(" ")}"
        output.lines.filter_map { it.split.last.to_s[FUNCTION, 1] }.uniq.sort
      end

      def self.build_all(digest, records)
        target, queue = Target.new(digest), Thread::Queue.new(records).tap(&:close)
        ENV.update(target.environment)
        Array.new([Etc.nprocessors, records.size].min) { Thread.new { [].tap { |built| while (record = queue.pop) do built << build(target, record) end } } }.flat_map(&:value)
      end

      def self.build(target, record)
        directory = File.join(target.directory, record.fetch("full_name"))
        return directory if File.directory?(directory)
        log = "#{directory}.log"
        create(directory) do |temporary|
          warn "picoruby: building the C extension of #{record.fetch("full_name")}"
          Dir.mktmpdir("picoruby-extension") { compile(record, it, temporary, log) }
        end
        directory
      rescue StandardError, ScriptError => error
        File.write(log, "#{error.message}\n", mode: "a")
        warn "picoruby: the C extension of #{record.fetch("full_name")} did not build: #{log}"
        nil
      end

      def self.compile(record, work, destination, log)
        results = []
        source, extensions = source(record, work)
        spec = Gem::Specification.new(record.fetch("name"), record.fetch("version"))
        builder = Gem::Ext::Builder.new(spec, [])
        extensions.each do |extension|
          directory = File.dirname(File.join(source, extension))
          builder.builder_for(extension).build(File.join(source, extension), destination, results, Shellwords.split(record.fetch("arguments")), nil, directory, n_jobs: Etc.nprocessors)
        end
      ensure
        File.write(log, "#{results.join("\n")}\n")
      end

      def self.source(record, work)
        directory = File.join(work, record.fetch("full_name"))
        if record["gem_dir"]
          FileUtils.cp_r(record.fetch("gem_dir"), directory)
          return [directory, record.fetch("extensions")]
        end
        package = Gem::Package.new(Gem::RemoteFetcher.fetcher.download(Gem::Specification.new(record.fetch("name"), record.fetch("version")), Gem.sources.first.uri.to_s, work))
        package.extract_files(directory)
        [directory, package.spec.extensions]
      end

      def self.create(directory)
        FileUtils.mkdir_p(File.dirname(directory))
        File.open("#{directory}.lock", File::CREAT | File::RDWR) do |lock|
          lock.flock(File::LOCK_EX)
          return directory if File.directory?(directory)
          temporary = "#{directory}.#{Process.pid}"
          FileUtils.rm_rf(temporary)
          FileUtils.mkdir_p(temporary)
          begin
            yield temporary
            File.rename(temporary, directory)
          ensure
            FileUtils.rm_rf(temporary)
          end
        end
        directory
      end
    end
  end
end
