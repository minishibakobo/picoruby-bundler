require "bundler"
require "fileutils"
require "open3"
require_relative "../inputs"
require_relative "../index"
require_relative "../sandbox"

def cruby_prefix(output, app, source)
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
  lock = Bundler::LockfileParser.new(File.read(Inputs.locked(app)))
  lock.dependencies.each_key do |name|
    version = lock.specs.find { |spec| spec.name == name }.version
    Inputs.shell({ "PATH" => "#{bin}:#{ENV.fetch("PATH")}" }, File.join(bin, "gem"), "install", name, "--version", version.to_s, "--clear-sources", "--source", source, "--no-document", "--env-shebang", "--bindir", bin)
  end
  bin
end

def used(output) = Dir.glob(File.join(output, "home", "specifications", "*.gemspec")).sort.map { |file| Gem::Specification.load(file) }.map { |spec| [spec.name, spec.version.to_s] }.uniq

def by_cruby(work, app, source, config)
  cruby, place = %w[cruby app].map { |name| File.join(work, name).tap { |path| FileUtils.mkdir_p(path) } }
  person = settled(work, config)
  bin = cruby_prefix(cruby, app, source)
  text = Sandbox.open(File.join(work, "root"), [cruby, place, person, RbConfig::CONFIG.fetch("prefix")], hidden: []) { |box| scenario(bin, box, place) }
  raise Inputs::Failure, "CRuby itself does not run the scenario\n#{text.lines.last(20).join}" unless text.end_with?("exit 0\n")

  [text, used(cruby), place, cruby]
end

def settled(work, config)
  home = File.join(work, "person")
  FileUtils.rm_rf(home)
  FileUtils.mkdir_p(File.join(home, ".bundle"))
  File.write(File.join(home, ".bundle", "config"), config)
  ENV["HOME"] = home
end

def scenario(bin, box, work, *more)
  FileUtils.mkdir_p(work)
  output, status = Open3.capture2({ "TMPDIR" => work, "PATH" => Inputs.without_ruby(ENV.fetch("PATH")) }, RbConfig.ruby, File.join(__dir__, "scenario.rb"), bin, box.init.to_s, *more)
  "#{output}exit #{status.exitstatus.inspect}\n"
end
