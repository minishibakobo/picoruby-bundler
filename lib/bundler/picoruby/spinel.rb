require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"

module Bundler
  module Picoruby
    module Spinel
      GROUP = :spinel
      TOOL_REPOSITORY = "https://github.com/minishibakobo/spinel-mrbgem.git"
      TOOL_REVISION = "2be510bacc2a5b3b3ca7185a6108e060cf1d7eff"
      TOOLS = File.join(ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache"), "picoruby-bundler", "spinel-mrbgem").freeze
      SCRIPT = File.expand_path("build_spinel.rb", __dir__)
      LIST = "gems.json"

      class Error < StandardError; end

      def self.names(dependencies) = dependencies.select { it.groups.include?(GROUP) && it.should_include? }.map(&:name).uniq.sort

      def self.inputs(definition)
        names = names(definition.dependencies)
        return if names.empty?
        specs = definition.specs.to_a
        gems = closure(names, specs.to_h { [it.name, it] }).to_h { [it.name, it.default_gem? ? it.version.to_s : contents(it)] }
        { "names" => names, "gems" => gems, "tool" => tool_version, "compiler" => compiler_version }
      end

      def self.closure(names, specs, found = {})
        names.each do |name|
          spec = specs[name]
          next if spec.nil? || found.key?(name)
          found[name] = spec
          closure(spec.runtime_dependencies.map(&:name), specs, found)
        end
        found.values.sort_by(&:name)
      end

      def self.contents(spec)
        files = Dir.glob("{lib,ext,sig}/**/*.{rb,rbs,c,cc,cpp,h,S}", base: spec.full_gem_path).sort
        digest = ::Digest::SHA256.hexdigest(files.map { "#{it}\n#{::Digest::SHA256.file(File.join(spec.full_gem_path, it)).hexdigest}" }.join("\n"))
        "#{spec.version} #{digest}"
      end

      def self.tool_version
        own = ENV["SPINEL_MRBGEM"] or return TOOL_REVISION
        ::Digest::SHA256.hexdigest(Dir.glob(File.join(own, "lib/**/*.rb")).sort.map { File.read(it) }.join)
      end

      def self.compiler = Bundler.which(ENV["SPINEL"] || "spinel")

      def self.compiler_version = compiler.then { it && ::Digest::SHA256.file(it).hexdigest }

      def self.tool
        return ENV["SPINEL_MRBGEM"] if ENV["SPINEL_MRBGEM"]
        directory = File.join(TOOLS, TOOL_REVISION)
        return directory if File.directory?(directory)
        temporary = "#{directory}.#{Process.pid}"
        FileUtils.mkdir_p(TOOLS)
        git = ->(*arguments) { system("git", "-C", temporary, *arguments) }
        fetched = system("git", "init", "--quiet", temporary) && git.call("fetch", "--quiet", "--depth", "1", TOOL_REPOSITORY, TOOL_REVISION) && git.call("checkout", "--quiet", "FETCH_HEAD")
        raise Error, "spinel-mrbgem #{TOOL_REVISION} could not be fetched from #{TOOL_REPOSITORY}" unless fetched
        File.rename(temporary, directory)
        directory
      ensure
        FileUtils.rm_rf(temporary) if temporary
      end

      def self.write(directory, inputs, gemfile)
        raise Error, "the RubyGem packages of the :spinel group (#{inputs["names"].join(", ")}) need spinel: set SPINEL to its path or put it on PATH" unless compiler
        FileUtils.rm_rf(directory)
        FileUtils.mkdir_p(directory)
        environment = { "BUNDLE_GEMFILE" => gemfile, "SPINEL" => compiler }
        gems = inputs["names"].map { |name| generate(environment, name, directory) }
        File.join(directory, LIST).tap { File.write(it, JSON.generate(gems)) }
      end

      def self.generate(environment, name, directory)
        warn "picoruby: compiling #{name} with spinel"
        output, errors, status = Open3.capture3(environment, RbConfig.ruby, SCRIPT, tool, name, directory)
        raise Error, "#{name} of the :spinel group cannot be compiled with spinel. Take it out of the group to run it on the VM.\n#{errors.strip}" unless status.success?
        JSON.parse(output.lines.last)
      end

      def self.problem(recorded, inputs)
        return if recorded == inputs
        return "PicoRuby was built without the RubyGem packages of the :spinel group (#{inputs["names"].join(", ")})" if recorded.nil?
        return "PicoRuby was built with RubyGem packages of a :spinel group that the Gemfile no longer has (#{recorded["names"].join(", ")})" if inputs.nil?
        changed = (recorded["gems"].to_a - inputs["gems"].to_a | inputs["gems"].to_a - recorded["gems"].to_a).map(&:first).uniq.sort
        changed.concat(recorded["names"] - inputs["names"] | inputs["names"] - recorded["names"]).uniq!
        changed << "spinel-mrbgem" if recorded["tool"] != inputs["tool"]
        changed << "spinel" if inputs["compiler"] && recorded["compiler"] != inputs["compiler"]
        "the :spinel group has changed since PicoRuby was built: #{changed.join(", ")}" unless changed.empty?
      end
    end
  end
end
