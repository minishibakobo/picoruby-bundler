require "digest"
require "etc"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "shellwords"
require_relative "picoruby/build_inputs"
require_relative "picoruby/extensions"
require_relative "picoruby/install"
require_relative "picoruby/spinel"

module Bundler
  module Picoruby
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
    EXTENSION_DIRECTORIES = "require 'json'; puts JSON.generate(Bundler.definition.specs.to_h { |spec| [spec.full_name, spec.extension_dir] })".freeze
    USAGE = <<~TEXT.freeze
      usage: bundle picoruby exec <script|command> [args]
             bundle picoruby build [--profile]
             bundle picoruby install <directory>
             bundle picoruby doctor
    TEXT

    def self.dir
      @dir ||= File.join(Bundler.root.to_s, ".bundle", "picoruby")
    end

    def self.source_dir = File.join(dir, "src")

    def self.home = File.join(dir, "ruby")

    def self.built_binary(source, kind = "release") = File.join(source, BUILDS.fetch(kind)[:directory], "host", "bin", "picoruby")

    def self.binary
      return Bundler.which(ENV["PICORUBY"]) if ENV["PICORUBY"]
      built = built_binary(source_dir)
      Bundler.which(File.executable?(built) ? built : "picoruby")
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
      return 1 unless kind == "profile" || make_home(built_binary(source_dir)).zero?
      puts built_binary(source_dir, kind)
      0
    rescue Spinel::Error => error
      fail_with("picoruby: #{error.message}", 1)
    end

    def self.spinel_problem(binary)
      inputs = Spinel.inputs(Bundler.definition)
      return "PicoRuby is not built with the RubyGem packages of the :spinel group (#{inputs["names"].join(", ")})" if inputs && binary.nil?
      return if binary.nil?
      own = File.expand_path(binary) == built_binary(source_dir)
      return if !own && (inputs.nil? || ENV["PICORUBY"])
      Spinel.problem(BuildInputs.read(build_record(source_dir)).dig("inputs", "spinel"), inputs)
    end

    def self.install(args)
      return fail_with(USAGE, 1) unless args.size == 1
      return fail_with("picoruby: build of PicoRuby #{PICORUBY_REVISION} failed", 1) unless ENV["PICORUBY"] || build(source_dir)
      status = Install.run(args.first, binary)
      puts File.realpath(args.first) if status.zero?
      status
    end

    def self.make_home(binary) = Install.run(home, binary, BuildInputs.read(build_record(source_dir)).dig("inputs", "spinel", "names").to_a)

    def self.made_of?(binary)
      made = File.join(home, "bin", "picoruby")
      File.file?(made) && FileUtils.compare_file(made, binary)
    end

    def self.command_environment
      Bundler.unbundled_env.except("GEM_HOME", "GEM_PATH").merge("BUNDLE_GEMFILE" => Bundler.default_gemfile.to_s, "PATH" => [File.join(home, "bin"), Bundler.unbundled_env["PATH"]].join(File::PATH_SEPARATOR))
    end

    def self.bundled?(environment) = system(environment, "bundle", "check", out: File::NULL, err: File::NULL, unsetenv_others: true)

    def self.extension_directories(environment)
      output, status = Open3.capture2(environment, "ruby", "-rbundler", "-e", EXTENSION_DIRECTORIES, unsetenv_others: true)
      status.success? or raise "picoruby: Bundler on PicoRuby does not tell where the RubyGem packages are"
      JSON.parse(output)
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
      return fail_with("bundler: exec needs a command to run", 128) if args.empty?
      binary = self.binary
      return fail_with("picoruby: binary not found (run bundle picoruby build, set PICORUBY or put picoruby on PATH)", 127) if binary.nil?
      problem = spinel_problem(binary)
      return fail_with("picoruby: #{problem} (run bundle picoruby build)", 1) if problem
      return 1 unless made_of?(binary) || make_home(binary).zero?
      environment = command_environment
      return 1 unless bundled?(environment) || system(environment, "bundle", "install", out: :err, unsetenv_others: true)
      args = ["ruby", *args] if File.file?(args.first) && !File.executable?(args.first)
      Kernel.exec(environment, "bundle", "exec", *args, unsetenv_others: true)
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
        checks << [problem.nil?, "RubyGem packages of the :spinel group: #{problem || names.join(", ")}"] if problem || names.any?
      end

      if checks.first.first
        made = made_of?(binary)
        checks << [made, "#{home}: #{made ? "made of this binary" : "not made of this binary, run bundle picoruby build or exec"}"]
        bundled = made && bundled?(command_environment)
        checks << [bundled, "RubyGem packages of the bundle: #{bundled ? "installed" : "not installed for PicoRuby, bundle picoruby exec installs them"}"]
        checks.concat(Extensions.report(binary, extension_directories(command_environment))) if bundled
      end
      checks.each { |ok, message| puts "#{{ true => "ok", false => "NG", nil => "??" }.fetch(ok)} #{message}" }
      checks.none? { |ok, _| ok == false } ? 0 : 1
    end

    def self.write_file(path, content, mode = 0o644)
      FileUtils.mkdir_p(File.dirname(path))
      temporary = "#{path}.#{Process.pid}"
      File.write(temporary, content)
      File.chmod(mode, temporary)
      File.rename(temporary, path)
    end

    def self.ruby_command_source(picoruby, script)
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
        exec #{Shellwords.escape(picoruby)} #{Shellwords.escape(script)} "$@"
      SH
    end
  end
end
