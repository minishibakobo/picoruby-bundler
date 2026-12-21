require "fileutils"
require "json"
require "open3"
require "prism"
require "rbconfig"
require "shellwords"

module Bundler
  module Picoruby
    LIB = File.expand_path("../../picoruby/lib", __dir__)
    BIN = File.expand_path("../../picoruby/bin", __dir__)
    BUILD_CONFIG = File.expand_path("../../examples/build_config/host-bundler.rb", __dir__)
    PICORUBY_REPOSITORY = "https://github.com/picoruby/picoruby.git".freeze
    PICORUBY_REVISION = "d18f2934113066079acbceb96c80f48201bf6c01".freeze
    PICORUBY_SUBMODULES = %w[mrbgems/picoruby-mruby/lib/mruby mrbgems/mruby-compiler mrbgems/mruby-bin-mrbc mrbgems/picoruby-machine/lib/estalloc].freeze
    STDLIB_KEYS = %w[sitelibdir sitearchdir sitedir vendorlibdir vendorarchdir vendordir rubylibdir rubyarchdir].freeze
    FEATURES = %w[rubygems].freeze
    DEFAULT_HEAP_SIZE = "131072".freeze
    GEM_CONSTANTS = %w[DEFAULT_HOST DEFAULT_SOURCE_DATE_EPOCH GEM_DEP_FILES MARSHAL_SPEC_DIR REPOSITORY_DEFAULT_GEM_SUBDIRECTORIES REPOSITORY_SUBDIRECTORIES RUBYGEMS_DIR].freeze
    SPEC_READERS = %w[name summary description authors email homepage licenses metadata executables extensions bindir raw_require_paths full_require_paths full_gem_path gem_dir gems_dir base_dir spec_dir spec_file extension_dir extensions_dir loaded_from bin_dir].freeze
    FULL_SPEC_READERS = %w[post_install_message requirements rdoc_options extra_rdoc_files autorequire rubygems_version specification_version].freeze
    USAGE = <<~TEXT.freeze
      usage: bundle picoruby exec <script|command> [args]
             bundle picoruby build
             bundle picoruby polyfills
             bundle picoruby doctor
    TEXT

    class Manifest < Prism::Visitor
      attr_reader :constants, :load_path, :prepended

      def self.read(path)
        manifest = new
        Prism.parse_file(path).value.accept(manifest)
        manifest
      end

      def initialize
        @constants = {}
        @load_path = []
        @prepended = []
      end

      def visit_constant_write_node(node)
        @constants[node.name] = node.value.unescaped if node.value.is_a?(Prism::StringNode)
        super
      end

      def visit_call_node(node)
        if node.receiver.is_a?(Prism::GlobalVariableReadNode) && node.receiver.name == :$LOAD_PATH
          paths = node.arguments.arguments.map { |arg| arg.is_a?(Prism::StringNode) ? arg.unescaped : @constants.fetch(arg.name) }
          case node.name
          when :<< then @load_path.concat(paths)
          when :unshift
            @load_path.unshift(*paths)
            @prepended.unshift(*paths)
          end
        end
        super
      end
    end

    def self.dir
      File.join(Bundler.root.to_s, ".bundle", "picoruby")
    end

    def self.source_dir
      File.join(dir, "src")
    end

    def self.built_binary(source)
      File.join(source, "build", "host", "bin", "picoruby")
    end

    def self.binary
      built = built_binary(source_dir)
      Bundler.which(ENV["PICORUBY"] || (File.executable?(built) ? built : "picoruby"))
    end

    def self.build(source)
      unless File.directory?(File.join(source, ".git"))
        FileUtils.mkdir_p(File.dirname(source))
        return false unless system("git", "clone", "--quiet", "--filter=blob:none", "--no-checkout", PICORUBY_REPOSITORY, source)
      end
      unless system("git", "-C", source, "cat-file", "-e", "#{PICORUBY_REVISION}^{commit}", err: File::NULL)
        return false unless system("git", "-C", source, "fetch", "--quiet", "origin")
      end
      system("git", "-C", source, "checkout", "--quiet", PICORUBY_REVISION) &&
        system("git", "-C", source, "submodule", "update", "--init", "--recursive", "--depth", "1", "--", *PICORUBY_SUBMODULES) &&
        Bundler.with_unbundled_env { system(RbConfig.ruby, "-S", "rake", "-C", source, "MRUBY_CONFIG=#{BUILD_CONFIG}") }
    end

    def self.build_command
      return fail_with("picoruby: build of PicoRuby #{PICORUBY_REVISION} failed", 1) unless build(source_dir)
      puts built_binary(source_dir)
      0
    end

    def self.run(args)
      subcommand, *rest = args
      status =
        case subcommand
        when "exec" then exec_script(rest)
        when "build" then build_command
        when "polyfills" then polyfills
        when "doctor" then doctor
        when "--help" then puts(USAGE) || 0
        else
          warn USAGE
          1
        end
      exit status
    end

    def self.exec_script(args)
      cmd, *rest = args
      return fail_with("bundler: exec needs a command to run", 128) if cmd.nil?
      SharedHelpers.set_bundle_environment
      binary = self.binary
      return fail_with("picoruby: binary not found (run bundle picoruby build, set PICORUBY or put picoruby on PATH)", 127) if binary.nil?
      setup = File.join(dir, "setup.rb")
      return fail_with("picoruby: #{setup} not found (run bundle install)", 127) unless File.file?(setup)
      ENV["PICORUBY_HEAP_SIZE"] ||= DEFAULT_HEAP_SIZE
      ENV["PICORUBY"] = File.expand_path(binary)
      ENV["PATH"] = [File.join(dir, "bin"), ENV["PATH"]].join(File::PATH_SEPARATOR)
      script = resolve(cmd)
      return fail_with("bundler: command not found: #{cmd}", 127) if script.nil?
      return Kernel.exec(script, *rest) unless ruby_script?(script)
      Kernel.exec(binary, "-r", setup, script, *rest)
    end

    def self.ruby_script?(path)
      head = File.binread(path, 256).to_s
      first_line = head.lines.first.to_s
      return first_line.include?("ruby") if first_line.start_with?("#!")
      !head.include?("\0")
    end

    def self.resolve(cmd)
      return cmd if File.file?(cmd)
      spec = Bundler.definition.specs.find { |candidate| candidate.executables.include?(cmd) }
      spec ? spec.bin_file(cmd) : Bundler.which(cmd)
    end

    def self.fail_with(message, status)
      warn message
      status
    end

    def self.owners
      owners = Bundler.definition.specs.each_with_object({}) do |spec, map|
        spec.full_require_paths.each { |path| map[path] = spec.full_name }
      end
      STDLIB_KEYS.each { |key| owners[RbConfig::CONFIG.fetch(key)] ||= "ruby stdlib" }
      owners
    end

    def self.hidden_names(relative)
      feature = relative.delete_suffix(".rb")
      return %w[.rb .so .bundle].map { |ext| "#{feature}#{ext}" } unless feature.end_with?(".so")
      base = feature.delete_suffix(".so")
      %W[#{base}.so #{base}.bundle]
    end

    def self.polyfills
      manifest = Manifest.read(File.join(dir, "setup.rb"))
      others = manifest.load_path - manifest.prepended
      owners = self.owners
      manifest.prepended.each do |lib|
        puts "#{lib}:"
        Dir.glob("**/*.rb", base: lib).sort.each do |relative|
          puts "  #{relative}"
          hidden = others.product(hidden_names(relative)).map { |path, name| [path, File.join(path, name)] }.select { |_, file| File.file?(file) }
          puts "    hides nothing" if hidden.empty?
          hidden.each { |path, file| puts "    hides #{owners.fetch(path, path)}  #{file}" }
        end
      end
      0
    end

    def self.doctor
      checks = []
      binary = self.binary
      if binary.nil?
        checks << [false, "picoruby binary: not found (PICORUBY=#{ENV["PICORUBY"].inspect}, #{built_binary(source_dir)} from bundle picoruby build, PATH lookup of picoruby)"]
      else
        out, status = Open3.capture2e(binary, "-e", "puts RUBY_DESCRIPTION")
        checks << [status.success? && out.start_with?("picoruby"), "picoruby binary: #{binary} RUBY_DESCRIPTION=#{out.strip.inspect}"]
      end

      polyfills = Bundler.definition.specs.select { |spec| spec.metadata["picoruby_load_path"] }.map(&:full_name)
      checks << [!polyfills.empty?, "gems with picoruby_load_path: #{polyfills.empty? ? "none (add picoruby-polyfill to the Gemfile)" : polyfills.join(", ")}"]

      setup = File.join(dir, "setup.rb")
      lock = Bundler.default_lockfile.to_s
      generated = [setup, File.join(dir, "rbconfig.literals"), File.join(dir, "rubygems.literals"), File.join(dir, "bin", "ruby"), File.join(dir, "bin", "bundle")]
      generated.each { |file| checks << [File.file?(file), "#{file}: #{File.file?(file) ? "exists" : "missing"}"] }
      if File.file?(lock) && generated.all? { |file| File.file?(file) }
        generated.each { |file| checks << [File.mtime(file) > File.mtime(lock), "#{file} (#{File.mtime(file)}) newer than #{lock} (#{File.mtime(lock)})"] }
      else
        checks << [false, "#{lock}: missing or manifest missing, cannot compare mtime"]
      end

      if File.file?(setup)
        manifest = Manifest.read(setup)
        missing = manifest.load_path.reject { |path| File.directory?(path) }
        checks << [missing.empty?, "manifest load path: #{manifest.load_path.size} dirs, #{missing.size} missing"]
        missing.each { |path| checks << [false, "missing dir: #{path}"] }
      end

      checks.each { |ok, message| puts "#{ok ? "ok" : "NG"} #{message}" }
      checks.all?(&:first) ? 0 : 1
    end

    def self.write(dir, dependencies, specs)
      FileUtils.mkdir_p(File.join(dir, "bin"))
      File.write(File.join(dir, "rbconfig.literals"), rbconfig_literals(dir))
      File.write(File.join(dir, "rubygems.literals"), rubygems_literals(specs))
      File.write(File.join(dir, "setup.rb"), setup_source(dir, dependencies, specs))
      ruby = File.join(dir, "bin", "ruby")
      File.write(ruby, ruby_command_source(dir))
      File.chmod(0o755, ruby)
      bundle = File.join(dir, "bin", "bundle")
      File.write(bundle, bundle_command_source)
      File.chmod(0o755, bundle)
    end

    def self.bundle_command_source
      <<~SH
        #!/bin/sh
        case ${1-} in
          exec|e) shift; set -- picoruby exec "$@" ;;
        esac
        exec #{Shellwords.escape(RbConfig.ruby)} "$BUNDLE_BIN_PATH" "$@"
      SH
    end

    def self.ruby_command_source(dir)
      setup = File.join(dir, "setup.rb")
      command = File.join(BIN, "ruby.rb")
      <<~SH
        #!/bin/sh
        PICORUBY_RUBY_INCLUDES=
        PICORUBY_RUBY_FEATURES=
        PICORUBY_RUBY_VERBOSE=
        n=$#
        while [ "$n" -gt 0 ]; do
          case $1 in
            --) shift; n=$((n - 1)); break ;;
            -I) PICORUBY_RUBY_INCLUDES="$PICORUBY_RUBY_INCLUDES:$2"; shift 2; n=$((n - 2)) ;;
            -I*) PICORUBY_RUBY_INCLUDES="$PICORUBY_RUBY_INCLUDES:${1#-I}"; shift; n=$((n - 1)) ;;
            -r) PICORUBY_RUBY_FEATURES="$PICORUBY_RUBY_FEATURES:$2"; shift 2; n=$((n - 2)) ;;
            -r*) PICORUBY_RUBY_FEATURES="$PICORUBY_RUBY_FEATURES:${1#-r}"; shift; n=$((n - 1)) ;;
            -e) set -- "$@" -e "$2"; shift 2; n=$((n - 2)) ;;
            -e*) set -- "$@" -e "${1#-e}"; shift; n=$((n - 1)) ;;
            -w|-W|-W2) PICORUBY_RUBY_VERBOSE=true; shift; n=$((n - 1)) ;;
            -W1) PICORUBY_RUBY_VERBOSE=false; shift; n=$((n - 1)) ;;
            -W0) PICORUBY_RUBY_VERBOSE=nil; shift; n=$((n - 1)) ;;
            -) break ;;
            -*) echo "ruby: invalid option $1  (-h will show valid options) (RuntimeError)" >&2; exit 1 ;;
            *) break ;;
          esac
        done
        set -- "$@" --
        while [ "$n" -gt 0 ]; do
          set -- "$@" "$1"
          shift
          n=$((n - 1))
        done
        export PICORUBY_RUBY_INCLUDES PICORUBY_RUBY_FEATURES PICORUBY_RUBY_VERBOSE
        picoruby=${PICORUBY:-}
        if [ -z "$picoruby" ]; then
          picoruby=#{Shellwords.escape(built_binary(File.join(dir, "src")))}
          [ -x "$picoruby" ] || picoruby=picoruby
        fi
        exec "$picoruby" -r #{Shellwords.escape(setup)} -r #{Shellwords.escape(command)} "$@"
      SH
    end

    def self.rbconfig_literals(dir)
      command = { "bindir" => File.join(dir, "bin"), "ruby_install_name" => "ruby", "RUBY_INSTALL_NAME" => "ruby", "EXEEXT" => "" }
      literals(
        "TOPDIR" => RbConfig::TOPDIR,
        "DESTDIR" => RbConfig::DESTDIR,
        "CONFIG" => RbConfig::CONFIG.merge(command),
        "MAKEFILE_CONFIG" => RbConfig::MAKEFILE_CONFIG.merge(command)
      )
    end

    def self.rubygems_literals(specs)
      literals(
        { "VERSION" => Gem::VERSION, "dir" => Gem.dir, "path" => Gem.path, "default_dir" => Gem.default_dir, "ruby_version" => Gem.ruby_version.to_s, "constants" => GEM_CONSTANTS.to_h { |name| [name, Gem.const_get(name)] } },
        *spec_records(specs)
      )
    end

    def self.literals(*values)
      values.map { |value| JSON.parse(JSON.generate(value)).inspect }.join("\n") + "\n"
    end

    def self.spec_records(specs)
      names = specs.map(&:name)
      defaults = Bundler.rubygems.default_stubs.map(&:to_spec).reject { |spec| names.include?(spec.name) }
      specs.map { |spec| spec_record(spec, true) } + defaults.map { |spec| spec_record(spec, false) }
    end

    def self.spec_record(spec, activated)
      full = spec.to_spec
      record = SPEC_READERS.to_h { |reader| [reader, spec.public_send(reader)] }
      record = record.merge(FULL_SPEC_READERS.to_h { |reader| [reader, full.public_send(reader)] })
      record.merge(
        "date" => full.date.strftime("%Y-%m-%d"),
        "installed_by_version" => full.installed_by_version.to_s,
        "version" => spec.version.to_s,
        "platform" => spec.platform.to_s,
        "original_platform" => spec.original_platform.to_s,
        "required_ruby_version" => spec.required_ruby_version.as_list,
        "required_rubygems_version" => spec.required_rubygems_version.as_list,
        "dependencies" => spec.dependencies.map { |dep| [dep.name, dep.requirement.as_list, dep.type.to_s] },
        "activated" => activated,
        "stub" => !spec.instance_of?(Gem::Specification)
      )
    end

    def self.gem_dirs(specs)
      specs.reject { |spec| spec.name == "bundler" }.map(&:full_require_paths).reverse.flatten
    end

    def self.requires(dependencies, specs)
      extensions = specs.to_h { |spec| [spec.name, spec.extensions.empty? ? nil : extension_features(spec)] }
      dependencies.select(&:should_include?).flat_map do |dep|
        Array(dep.autorequire || dep.name).map do |file|
          [dep.name, dep.groups.map(&:to_s), (file == true ? dep.name : file), dep.autorequire.nil?, extensions[dep.name]]
        end
      end
    end

    def self.extension_features(spec)
      ext = ".#{RbConfig::CONFIG.fetch("DLEXT")}"
      built = Dir.glob("**/*#{ext}", base: spec.extension_dir).reject { |path| path.include?(".dSYM/") }
      (built + spec.files.select { |path| path.end_with?(ext) }).map { |path| path.delete_suffix(ext) }.uniq.sort
    end

    def self.picoruby_dirs(specs)
      specs.filter_map do |spec|
        path = spec.metadata["picoruby_load_path"]
        File.join(spec.full_gem_path, path) if path
      end
    end

    def self.picoruby_requires(specs)
      specs.filter_map { |spec| spec.metadata["picoruby_require"] }
    end

    def self.setup_source(dir, dependencies, specs)
      libs = [LIB] + picoruby_dirs(specs)
      load_path = gem_dirs(specs).select { |path| File.directory?(path) }.uniq + STDLIB_KEYS.map { |key| RbConfig::CONFIG.fetch(key) }
      <<~RUBY
        module PicorubyBundler
          DIR = #{dir.inspect}
          LIBS = #{libs.inspect}
          REQUIRES = [
        #{requires(dependencies, specs).map { |entry| "    #{entry.inspect}," }.join("\n")}
          ]
        end
        $LOAD_PATH.unshift(#{libs.map(&:inspect).join(", ")})
        #{load_path.map { |path| "$LOAD_PATH << #{path.inspect}" }.join("\n")}
        #{(picoruby_requires(specs) + FEATURES).map { |feature| "require #{feature.inspect}" }.join("\n")}
        ENV["RACKUP_HANDLER"] ||= "picoruby"
      RUBY
    end
  end
end
