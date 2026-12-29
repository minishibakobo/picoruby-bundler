require "digest"
require "etc"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "rubygems/package"
require "shellwords"
require_relative "picoruby/build_inputs"
require_relative "picoruby/extensions"
require_relative "picoruby/spinel"

module Bundler
  module Picoruby
    LIB = File.expand_path("../../picoruby/lib", __dir__)
    BIN = File.expand_path("../../picoruby/bin", __dir__)
    COMMANDS = File.expand_path("picoruby", __dir__)
    BUILD_CONFIG = File.expand_path("../../examples/build_config/host-bundler.rb", __dir__)
    BUILDS = {
      "release" => { config: BUILD_CONFIG, directory: "build" },
      "profile" => { config: File.expand_path("../../examples/build_config/host-bundler-profile.rb", __dir__), directory: "build-profile" },
      "clean" => { config: BUILD_CONFIG, directory: "build-clean" }
    }.freeze
    BUILD_FILES = Dir[File.expand_path("../../{examples/build_config/*.rb,mrbgems/**/*}", __dir__)].select { |path| File.file?(path) && !path.end_with?(".md") }.push(File.expand_path(__FILE__)).sort.freeze
    BUILD_RULES = BUILD_FILES.map { |path| path.delete_prefix("#{File.expand_path("../..", __dir__)}/") }.grep(%r{\Aexamples/|\Alib/|\.gembox\z|\Amrbgems/[^/]+/[^/]+\.(rake|rb)\z}).freeze
    PICORUBY_REPOSITORY = "https://github.com/picoruby/picoruby.git".freeze
    PICORUBY_REVISION = "09dbb9d040f47916896aae265a44b62241381e14".freeze
    PICORUBY_SUBMODULES = %w[mrbgems/picoruby-mruby/lib/mruby mrbgems/mruby-compiler mrbgems/mruby-bin-mrbc mrbgems/picoruby-machine/lib/estalloc].freeze
    STDLIB_KEYS = %w[sitelibdir sitearchdir sitedir vendorlibdir vendorarchdir vendordir rubylibdir rubyarchdir].freeze
    PREFIX_KEYS = { "PATH" => File::PATH_SEPARATOR, "RUBYLIB" => File::PATH_SEPARATOR, "RUBYOPT" => " " }.freeze
    BUNDLE_KEYS = %w[BUNDLE_BIN_PATH BUNDLE_GEMFILE BUNDLE_LOCKFILE BUNDLER_VERSION BUNDLER_SETUP GEM_HOME GEM_PATH].freeze
    DEFAULT_HEAP_SIZE = "131072".freeze
    GEM_CONSTANTS = %w[DEFAULT_HOST DEFAULT_SOURCE_DATE_EPOCH GEM_DEP_FILES MARSHAL_SPEC_DIR REPOSITORY_DEFAULT_GEM_SUBDIRECTORIES REPOSITORY_SUBDIRECTORIES RUBYGEMS_DIR].freeze
    SPEC_READERS = %w[name content_address summary description authors email homepage licenses metadata executables extensions bindir raw_require_paths full_require_paths full_gem_path gem_dir gems_dir base_dir spec_dir spec_file extension_dir extensions_dir loaded_from bin_dir].freeze
    FULL_SPEC_READERS = %w[post_install_message requirements rdoc_options extra_rdoc_files autorequire rubygems_version specification_version].freeze
    HOME_FILES = %w[boot.rb boot.literals rbconfig.literals rubygems.literals bin/ruby bin/bundle].freeze
    BUNDLE_FILES = %w[bundle.literals rubygems.literals].freeze
    USAGE = <<~TEXT.freeze
      usage: bundle picoruby exec <script|command> [args]
             bundle picoruby build [--profile]
             bundle picoruby install <directory>
             bundle picoruby doctor
    TEXT

    def self.dir
      @dir ||= File.join(Bundler.root.to_s, ".bundle", "picoruby")
    end

    def self.dir=(dir)
      @dir = dir
    end

    def self.bundle_dir(dir, gemfile) = File.join(dir, "bundles", gemfile)

    def self.bundle_literals(dir, gemfile) = eval(File.read(File.join(bundle_dir(dir, gemfile), "bundle.literals")))

    def self.source_dir = File.join(dir, "src")

    def self.built_binary(source, kind = "release") = File.join(source, BUILDS.fetch(kind)[:directory], "host", "bin", "picoruby")

    def self.binary
      built = built_binary(source_dir)
      Bundler.which(ENV["PICORUBY"] || (File.executable?(built) ? built : "picoruby"))
    end

    def self.build(source, kind = "release", spinel: nil)
      config, directory = BUILDS.fetch(kind).values_at(:config, :directory)
      build, binary = File.join(source, directory), built_binary(source, kind)
      record = build_record(source, kind)
      return true if File.directory?(File.join(source, ".git")) && build_inputs(source, spinel).built?(record, binary)
      return false unless check_out(source)
      inputs = build_inputs(source, spinel)
      environment = build_environment(source, directory).merge(spinel_environment(spinel))
      discard_stale_objects(build, record, inputs)
      return false unless Bundler.with_unbundled_env { system(environment, RbConfig.ruby, "-S", "rake", "-m", "-j", Etc.nprocessors.to_s, "-C", source, "MRUBY_CONFIG=#{config}") }
      inputs.write(record, binary)
      true
    end

    def self.spinel_environment(spinel)
      return {} if spinel.nil?
      { "SPINEL" => Spinel.compiler, "PICORUBY_BUNDLER_SPINEL" => Spinel.write(File.join(dir, "spinel"), spinel, Bundler.default_gemfile.to_s) }
    end

    def self.check_out(source)
      unless File.directory?(File.join(source, ".git"))
        FileUtils.mkdir_p(File.dirname(source))
        return false unless system("git", "clone", "--quiet", "--filter=blob:none", "--no-checkout", PICORUBY_REPOSITORY, source)
      end
      unless system("git", "-C", source, "cat-file", "-e", "#{PICORUBY_REVISION}^{commit}", err: File::NULL)
        return false unless system("git", "-C", source, "fetch", "--quiet", "origin")
      end
      system("git", "-C", source, "checkout", "--quiet", PICORUBY_REVISION) &&
        system("git", "-C", source, "submodule", "update", "--init", "--recursive", "--depth", "1", "--", *PICORUBY_SUBMODULES)
    end

    def self.build_record(source, kind = "release") = File.join(source, BUILDS.fetch(kind)[:directory], "build_inputs.json")

    def self.build_inputs(source, spinel = nil)
      root = File.expand_path("../..", __dir__)
      Bundler.with_unbundled_env { BuildInputs.of(source, PICORUBY_REVISION, BUILD_FILES.to_h { |path| [path.delete_prefix("#{root}/"), path] }, spinel) }
    end

    def self.build_environment(source, directory)
      real = File.realpath(source)
      environment = { "MRUBY_BUILD_DIR" => File.join(real, directory) }
      return environment if Bundler.which("ccache").nil? || ENV["CC"].to_s.include?("ccache")
      environment.merge("CC" => "ccache #{ENV["CC"] || "gcc"}", "CCACHE_BASEDIR" => real, "CCACHE_NOHASHDIR" => "1", "CCACHE_COMPILERCHECK" => "content")
    end

    def self.discard_stale_objects(build, record, inputs)
      changed = inputs.changed_files(record)
      if changed.nil? || changed.intersect?(BUILD_RULES)
        FileUtils.rm_rf(build)
      else
        FileUtils.touch(changed.map { |path| File.expand_path("../../#{path}", __dir__) })
        BuildInputs.forget_binary(record)
      end
    end

    def self.build_command(args)
      kind = args == ["--profile"] ? "profile" : "release"
      return fail_with(USAGE, 1) unless args.empty? || kind == "profile"
      return fail_with("picoruby: build of PicoRuby #{PICORUBY_REVISION} failed", 1) unless build(source_dir, kind, spinel: Spinel.inputs(Bundler.definition))
      puts built_binary(source_dir, kind)
      0
    rescue Spinel::Error => error
      fail_with("picoruby: #{error.message}", 1)
    end

    def self.spinel_problem(binary)
      inputs = Spinel.inputs(Bundler.definition)
      return "PicoRuby is not built with the gems of the :spinel group (#{inputs["names"].join(", ")})" if inputs && binary.nil?
      return if binary.nil?
      own = File.expand_path(binary) == built_binary(source_dir)
      return if !own && (inputs.nil? || ENV["PICORUBY"])
      Spinel.problem(BuildInputs.read(build_record(source_dir)).dig("inputs", "spinel"), inputs)
    end

    def self.install(args)
      return fail_with(USAGE, 1) unless args.size == 1
      return fail_with("picoruby: build of PicoRuby #{PICORUBY_REVISION} failed", 1) unless ENV["PICORUBY"] || build(source_dir)
      require_relative "picoruby/install"
      Install.run(args.first, binary)
    end

    def self.run(args)
      subcommand, *rest = args
      status =
        case subcommand
        when "exec" then exec_script(rest)
        when "build" then build_command(rest)
        when "install" then install(rest)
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
      ruby = File.join(dir, "bin", "ruby")
      return fail_with("picoruby: #{ruby} not found (run bundle install)", 127) unless File.file?(ruby)
      problem = spinel_problem(binary)
      return fail_with("picoruby: #{problem} (run bundle picoruby build)", 1) if problem
      ENV["PICORUBY"] = File.expand_path(binary)
      ENV["PATH"] = [File.join(dir, "bin"), ENV["PATH"]].join(File::PATH_SEPARATOR)
      script = resolve(cmd)
      return fail_with("bundler: command not found: #{cmd}", 127) if script.nil?
      return Kernel.exec(script, *rest) unless ruby_script?(script)
      Kernel.exec(ruby, script, *rest)
    end

    def self.ruby_script?(path)
      head = File.binread(path, 256).to_s
      first_line = head.lines.first.to_s
      return first_line.include?("ruby") if first_line.start_with?("#!")
      !head.include?("\0")
    end

    def self.resolve(cmd)
      return cmd if File.file?(cmd)
      spec = Bundler.definition.specs.find { it.executables.include?(cmd) }
      spec ? spec.bin_file(cmd) : Bundler.which(cmd)
    end

    def self.fail_with(message, status)
      warn message
      status
    end

    def self.doctor
      checks = []
      binary = self.binary
      if binary.nil?
        checks << [false, "picoruby binary: not found (PICORUBY=#{ENV["PICORUBY"].inspect}, #{built_binary(source_dir)} from bundle picoruby build, PATH lookup of picoruby)"]
      else
        out, status = Open3.capture2e(binary, "-e", "puts RUBY_DESCRIPTION")
        checks << [status.success? && out.start_with?("picoruby"), "picoruby binary: #{binary} RUBY_DESCRIPTION=#{out.strip.inspect}"]
        names = Spinel.names(Bundler.definition.dependencies)
        problem = spinel_problem(binary)
        checks << [problem.nil?, "gems of the :spinel group: #{problem || names.join(", ")}"] if problem || names.any?
      end

      lock = Bundler.default_lockfile.to_s
      gemfile = Bundler.default_gemfile.to_s
      generated = HOME_FILES.map { File.join(dir, it) } + BUNDLE_FILES.map { File.join(bundle_dir(dir, gemfile), it) }
      generated.each { checks << [File.file?(it), "#{it}: #{File.file?(it) ? "exists" : "missing"}"] }
      if File.file?(lock) && generated.all? { File.file?(it) }
        generated.each { checks << [File.mtime(it) > File.mtime(lock), "#{it} (#{File.mtime(it)}) newer than #{lock} (#{File.mtime(lock)})"] }
        load_path = eval(File.read(File.join(dir, "boot.literals"))).fetch("LIBS") + bundle_literals(dir, gemfile).fetch("load_path") + stdlib_dirs
        missing = load_path.reject { File.directory?(it) }
        checks << [missing.empty?, "load path: #{load_path.size} dirs, #{missing.size} missing"]
        missing.each { checks << [false, "missing dir: #{it}"] }
      else
        checks << [false, "#{lock}: missing or a generated file missing, cannot compare mtime"]
      end

      checks.concat(extension_checks(binary)) if checks.first.first
      checks.each { |ok, message| puts "#{{ true => "ok", false => "NG", nil => "??" }.fetch(ok)} #{message}" }
      checks.none? { |ok, _| ok == false } ? 0 : 1
    end

    def self.extension_checks(binary)
      Extensions.report(binary, Extensions.records(Bundler.definition.specs.reject { Spinel.names(Bundler.definition.dependencies).include?(it.name) }))
    rescue GemNotFound => error
      [[false, "gems of the bundle: #{error.message.lines.first.chomp}"]]
    end

    def self.write(dir, gemfile, dependencies, specs)
      write_home(dir)
      write_bundle(dir, gemfile, dependencies, specs)
    end

    def self.write_home(dir)
      write_file(File.join(dir, "rbconfig.literals"), rbconfig_literals(dir))
      write_file(File.join(dir, "rubygems.literals"), rubygems_literals([]))
      write_file(File.join(dir, "bin", "ruby"), ruby_command_source(["-r", File.join(dir, "boot.rb"), File.join(BIN, "ruby.rb")], binary_lookup_source(dir)), 0o755)
      write_file(File.join(dir, "bin", "bundle"), bundle_command_source(dir), 0o755)
      write_file(File.join(dir, "boot.literals"), literals(
        "HOME" => dir,
        "CRUBY" => RbConfig.ruby,
        "SETUP_BUNDLE" => File.join(COMMANDS, "setup_bundle.rb"),
        "ASK_RUBYGEMS" => File.join(COMMANDS, "ask_rubygems.rb"),
        "BUILD_EXTENSIONS" => File.join(COMMANDS, "build_extensions.rb"),
        "EXTENSION_CACHE" => Extensions::CACHE,
        "EXTENSIONS" => Extensions.records(Bundler.rubygems.default_stubs.map(&:to_spec)),
        "BUNDLE_COMMAND" => File.join(BIN, "bundle.rb"),
        "LIBS" => [LIB],
        "STDLIB" => stdlib_dirs
      ))
      write_file(File.join(dir, "boot.rb"), boot_source(dir))
    end

    def self.write_bundle(dir, gemfile, dependencies, specs)
      bundle = bundle_dir(dir, gemfile)
      compiled = Spinel.names(dependencies)
      loaded = specs.reject { compiled.include?(it.name) }
      write_file(File.join(bundle, "rubygems.literals"), rubygems_literals(specs))
      write_file(File.join(bundle, "bundle.literals"), literals(
        "load_path" => gem_dirs(loaded).select { File.directory?(it) }.uniq,
        "extensions" => Extensions.records(loaded),
        "requires" => requires(dependencies),
        "environment" => bundle_environment(gemfile),
        "bundle_path" => Bundler.bundle_path.to_s
      ))
    end

    def self.write_file(path, content, mode = 0o644)
      FileUtils.mkdir_p(File.dirname(path))
      temporary = "#{path}.#{Process.pid}"
      File.write(temporary, content)
      File.chmod(mode, temporary)
      File.rename(temporary, path)
    end

    def self.bundle_environment(gemfile)
      backup = ENV.to_hash
      ENV["BUNDLE_GEMFILE"] = gemfile
      PREFIX_KEYS.each_key { ENV.delete(it) }
      SharedHelpers.set_bundle_environment
      ENV.to_hash.slice(*BUNDLE_KEYS, *PREFIX_KEYS.keys).reject { |key, value| value == ENV["#{EnvironmentPreserver::BUNDLER_PREFIX}#{key}"] }
    ensure
      ENV.replace(backup)
    end

    def self.bundle_command_source(dir)
      ruby = Shellwords.escape(RbConfig.ruby)
      <<~SH
        #!/bin/sh
        case ${1-} in
          exec|e) shift; PICORUBY_BUNDLER_HOME=#{Shellwords.escape(dir)} exec #{ruby} #{Shellwords.escape(File.join(COMMANDS, "bundle.rb"))} picoruby exec "$@" ;;
        esac
        exec #{ruby} "${BUNDLE_BIN_PATH:-#{Gem.bin_path("bundler", "bundle")}}" "$@"
      SH
    end

    def self.binary_lookup_source(dir)
      <<~SH.chomp
        picoruby=${PICORUBY:-}
        if [ -z "$picoruby" ]; then
          picoruby=#{Shellwords.escape(built_binary(File.join(dir, "src")))}
          [ -x "$picoruby" ] || picoruby=picoruby
        fi
      SH
    end

    def self.ruby_command_source(arguments, lookup)
      <<~SH
        #!/bin/sh
        PICORUBY_RUBY_INCLUDES=
        PICORUBY_RUBY_FEATURES=
        PICORUBY_RUBY_VERBOSE=
        PICORUBY_RUBY_SEARCH=
        unset PICORUBY_RUBY_SCRIPT
        n=$#
        while [ "$n" -gt 0 ]; do
          case $1 in
            --) shift; n=$((n - 1)); break ;;
            -I) PICORUBY_RUBY_INCLUDES="$PICORUBY_RUBY_INCLUDES:$2"; shift 2; n=$((n - 2)) ;;
            -I*) PICORUBY_RUBY_INCLUDES="$PICORUBY_RUBY_INCLUDES:${1#-I}"; shift; n=$((n - 1)) ;;
            -r) PICORUBY_RUBY_FEATURES="$PICORUBY_RUBY_FEATURES:$2"; shift 2; n=$((n - 2)) ;;
            -r*) PICORUBY_RUBY_FEATURES="$PICORUBY_RUBY_FEATURES:${1#-r}"; shift; n=$((n - 1)) ;;
            -e) PICORUBY_RUBY_SCRIPT="${PICORUBY_RUBY_SCRIPT:-}$2\n"; shift 2; n=$((n - 2)) ;;
            -e*) PICORUBY_RUBY_SCRIPT="${PICORUBY_RUBY_SCRIPT:-}${1#-e}\n"; shift; n=$((n - 1)) ;;
            -w|-W|-W2) PICORUBY_RUBY_VERBOSE=true; shift; n=$((n - 1)) ;;
            -W1) PICORUBY_RUBY_VERBOSE=false; shift; n=$((n - 1)) ;;
            -W0) PICORUBY_RUBY_VERBOSE=nil; shift; n=$((n - 1)) ;;
            -S) PICORUBY_RUBY_SEARCH=true; shift; n=$((n - 1)) ;;
            -v|--version) PICORUBY_RUBY_SCRIPT='puts RUBY_DESCRIPTION'; shift; n=$((n - 1)) ;;
            -) break ;;
            -*) echo "ruby: invalid option $1  (-h will show valid options) (RuntimeError)" >&2; exit 1 ;;
            *) break ;;
          esac
        done
        [ -z "${PICORUBY_RUBY_SCRIPT+x}" ] || export PICORUBY_RUBY_SCRIPT
        export PICORUBY_RUBY_INCLUDES PICORUBY_RUBY_FEATURES PICORUBY_RUBY_VERBOSE PICORUBY_RUBY_SEARCH
        export PICORUBY_HEAP_SIZE="${PICORUBY_HEAP_SIZE:-#{DEFAULT_HEAP_SIZE}}"
        #{lookup}
        exec "$picoruby" #{Shellwords.join(arguments)} "$@"
      SH
    end

    def self.rbconfig_literals(dir)
      command = { "bindir" => File.join(dir, "bin"), "DLEXT" => Extensions::DLEXT, "ruby_install_name" => "ruby", "RUBY_INSTALL_NAME" => "ruby", "EXEEXT" => "" }
      literals(
        "TOPDIR" => RbConfig::TOPDIR,
        "DESTDIR" => RbConfig::DESTDIR,
        "CONFIG" => RbConfig::CONFIG.merge(command),
        "MAKEFILE_CONFIG" => RbConfig::MAKEFILE_CONFIG.merge(command)
      )
    end

    def self.rubygems_literals(specs)
      literals(
        { "VERSION" => Gem::VERSION, "dir" => Gem.dir, "path" => Gem.path, "default_dir" => Gem.default_dir, "ruby_version" => Gem.ruby_version.to_s, "constants" => GEM_CONSTANTS.to_h { [it, Gem.const_get(it)] }, "win_patterns" => Gem::WIN_PATTERNS.map(&:source) },
        *spec_records(specs)
      )
    end

    def self.literals(*values) = values.map { JSON.parse(JSON.generate(it)).inspect }.join("\n") + "\n"

    def self.spec_records(specs)
      names = specs.map(&:name)
      defaults = Bundler.rubygems.default_stubs.map(&:to_spec).reject { names.include?(it.name) }
      specs.map { spec_record(it, true) } + defaults.map { spec_record(it, false) }
    end

    def self.spec_record(spec, activated)
      full = spec.to_spec
      record = SPEC_READERS.to_h { [it, spec.public_send(it)] }
      record = record.merge(FULL_SPEC_READERS.to_h { [it, full.public_send(it)] })
      record.merge(
        "date" => full.date.strftime("%Y-%m-%d"),
        "installed_by_version" => full.installed_by_version.to_s,
        "version" => spec.version.to_s,
        "platform" => spec.platform.to_s,
        "original_platform" => spec.original_platform.to_s,
        "required_ruby_version" => spec.required_ruby_version.as_list,
        "required_rubygems_version" => spec.required_rubygems_version.as_list,
        "dependencies" => spec.dependencies.map { [it.name, it.requirement.as_list, it.type.to_s] },
        "activated" => activated,
        "stub" => !spec.instance_of?(Gem::Specification)
      )
    end

    def self.gem_dirs(specs) = specs.reject { it.name == "bundler" }.map(&:full_require_paths).reverse.flatten

    def self.requires(dependencies)
      dependencies.select(&:should_include?).flat_map do |dep|
        Array(dep.autorequire || dep.name).map do |file|
          [dep.name, dep.groups.map(&:to_s), (file == true ? dep.name : file), dep.autorequire.nil?]
        end
      end
    end

    def self.build_extensions(dir, gemfile)
      binary = self.binary or return
      environment = { "PICORUBY" => File.expand_path(binary), "BUNDLE_GEMFILE" => gemfile }
      Bundler.with_unbundled_env { system(environment, File.join(dir, "bin", "ruby"), "-e", 'PicorubyBundler.setup; PicorubyBundler.build_missing_extensions') }
    end

    def self.stdlib_dirs = STDLIB_KEYS.map { RbConfig::CONFIG.fetch(it) }

    def self.boot_source(dir)
      <<~RUBY
        module PicorubyBundler
          eval(File.read(#{File.join(dir, "boot.literals").inspect})).each { |name, value| const_set(name, value) }
        end
        $LOAD_PATH.unshift(*PicorubyBundler::LIBS)
        $LOAD_PATH.concat(PicorubyBundler::STDLIB)
        require "picoruby_bundler"
        PicorubyBundler.use_extensions
        require "rubygems"
        # Gems ask for the engine to learn whether they can use the extensions made for CRuby, and here they can
        Object.__send__(:remove_const, :RUBY_ENGINE)
        RUBY_ENGINE = "ruby"
      RUBY
    end
  end
end
