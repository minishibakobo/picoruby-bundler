require_relative "../names/gate"
require "bundler"
require "tmpdir"
require_relative "../inputs"
require_relative "../marked_picoruby"

def cruby(work, names)
  home = File.join(work, "cruby")
  bin = File.join(home, "bin")
  FileUtils.mkdir_p(bin)
  own = File.dirname(RbConfig.ruby)
  Dir.children(own).each do |file|
    text = File.binread(File.join(own, file))
    next unless text.start_with?("#!")

    File.binwrite(File.join(bin, file), text.sub(/\A#!.*/, "#!/usr/bin/env ruby"))
  end
  File.write(File.join(bin, "ruby"), "#!/bin/sh\nGEM_HOME='#{home}' GEM_PATH='#{home}' exec '#{RbConfig.ruby}' \"$@\"\n")
  FileUtils.chmod("+x", Dir.glob(File.join(bin, "*")))
  Inputs.shell({ "PATH" => "#{bin}:#{ENV.fetch("PATH")}" }, File.join(bin, "gem"), "install", *names, "--no-document", "--env-shebang", "--bindir", bin)
  bin
end

def scenario(bin, *more)
  output, status = Open3.capture2({ "PATH" => Inputs.without_ruby(ENV.fetch("PATH")) }, RbConfig.ruby, File.join(__dir__, "scenario.rb"), bin, *more)
  "#{output}exit #{status.exitstatus.inspect}\n"
end

Dir.glob("*/Gemfile", base: __dir__).sort.each do |gemfile|
  Inputs.judged("app #{File.dirname(gemfile)}") do
    names = Bundler::Definition.build(File.join(__dir__, gemfile), nil, nil).dependencies.map(&:name)
    Dir.mktmpdir do |work|
      expected = scenario(cruby(work, names), File::NULL)
      FileUtils.mkdir_p(Inputs::CACHE)
      File.write(File.join(Inputs::CACHE, "app-cruby.txt"), expected)
      raise Inputs::Failure, "CRuby itself does not run the scenario\n#{expected.lines.last(20).join}" unless expected.end_with?("exit 0\n")

      puts "CRuby ran the scenario: #{expected.lines.size} lines"
      names.each { |name| Inputs.shell(File.join(File.dirname(RbConfig.ruby), "gem"), "fetch", name, chdir: work) }
      marked = MarkedPicoRuby.new(work)
      puts marked
      bin = Inputs.generate(Dir.glob(File.join(work, "*.gem")).first, File.join(work, "output"), picoruby: marked.source)
      marked.forget
      processes = File.join(work, "processes")
      actual = scenario(bin, processes, marked.traces)
      marked.keep
      File.write(File.join(Inputs::CACHE, "app-picoruby.txt"), actual)
      environment = { "PATH" => "#{bin}:#{Inputs.without_ruby(ENV.fetch("PATH"))}" }
      marked.prove_all(environment, File.join(bin, "ruby"), File.readlines(processes, chomp: true).map { |line| line.split("\t") })
      marked.prove(environment, File.join(bin, "ruby"))
      raise Inputs::Failure, "PicoRuby and CRuby differ, see app-cruby.txt and app-picoruby.txt in test/cache" unless actual == expected
    end
  end
end
