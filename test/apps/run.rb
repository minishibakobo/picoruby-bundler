require_relative "../names/gate"
require "bundler"
require "tmpdir"
require_relative "../inputs"
require_relative "../marked_picoruby"
require_relative "../sandbox"
require_relative "apart"

def cruby_prefix(output, app)
  home = File.join(output, "home")
  bin = File.join(output, "bin")
  FileUtils.mkdir_p(bin)
  own = File.dirname(RbConfig.ruby)
  Dir.children(own).each do |file|
    text = File.binread(File.join(own, file))
    next unless text.start_with?("#!")

    File.binwrite(File.join(bin, file), text.sub(/\A#!.*/, "#!/usr/bin/env ruby"))
  end
  File.write(File.join(bin, "ruby"), "#!/bin/sh\nGEM_HOME='#{home}' GEM_PATH='#{home}' exec '#{RbConfig.ruby}' \"$@\"\n")
  FileUtils.chmod("+x", Dir.glob(File.join(bin, "*")))
  lock = Bundler::LockfileParser.new(File.read(Inputs.lock(app)))
  lock.dependencies.each_key do |name|
    version = lock.specs.find { |spec| spec.name == name }.version
    Inputs.shell({ "PATH" => "#{bin}:#{ENV.fetch("PATH")}" }, File.join(bin, "gem"), "install", name, "--version", version.to_s, "--no-document", "--env-shebang", "--bindir", bin)
  end
  bin
end

def used(output) = Dir.glob(File.join(output, "home", "specifications", "*.gemspec")).sort.map { |file| Gem::Specification.load(file) }.map { |spec| [spec.name, spec.version.to_s] }.uniq

def scenario(bin, box, work, *more, environment: {})
  FileUtils.mkdir_p(work)
  output, status = Open3.capture2({ "TMPDIR" => work, "PATH" => Inputs.without_ruby(ENV.fetch("PATH")) }.merge(environment), RbConfig.ruby, File.join(__dir__, "scenario.rb"), bin, box.init.to_s, *more)
  "#{output}exit #{status.exitstatus.inspect}\n"
end

Inputs.apps.each do |app|
  Inputs.judged("app #{app}") do
    Dir.mktmpdir do |work|
      FileUtils.rm_rf(File.join(Inputs::CACHE, "locks", app))
      cruby, place = %w[cruby app].map { |name| File.join(work, name).tap { |path| FileUtils.mkdir_p(path) } }
      bin = cruby_prefix(cruby, app)
      expected = Sandbox.open(File.join(work, "root"), [cruby, place, RbConfig::CONFIG.fetch("prefix")], hidden: []) { |box| scenario(bin, box, place) }
      File.write(File.join(Inputs::CACHE, "app-cruby.txt"), expected)
      raise Inputs::Failure, "CRuby itself does not run the scenario\n#{expected.lines.last(20).join}" unless expected.end_with?("exit 0\n")

      versions = used(cruby)
      File.write(File.join(Inputs::CACHE, "locks", app, "used"), versions.map { |pair| "#{pair.join(" ")}\n" }.join)
      whole = Inputs.closure(versions)
      rubygems = Inputs.fetch(whole, File.join(work, "rubygems"))
      puts "CRuby ran the scenario: #{expected.lines.size} lines, #{versions.size} RubyGem packages, #{whole.size} with what their sources need"
      FileUtils.rm_rf(cruby)

      marked = MarkedPicoRuby.new(work)
      puts marked
      output = File.join(work, "output")
      Inputs.generate(rubygems, output, picoruby: marked.source)
      processes = File.join(work, "processes")
      marked.on(output, place) do
        actual = scenario(marked.bin, marked.box, place, marked.traces, processes, environment: marked.environment.except("PATH"))
        marked.keep
        File.write(File.join(Inputs::CACHE, "app-picoruby.txt"), actual)
        marked.prove_all(File.readlines(processes, chomp: true).map { |line| line.split("\t") })
        marked.prove
        raise Inputs::Failure, "PicoRuby and CRuby differ, see app-cruby.txt and app-picoruby.txt in #{Inputs::CACHE}\n#{Apart.told(expected, actual)}" unless actual == expected
      end
    end
  end
end
