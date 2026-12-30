require "bundler"
require "digest"
require "fileutils"
require "open3"
require_relative "lib/bundler/picoruby"

PICORUBY_SOURCE = File.join(__dir__, "test/cache/picoruby", Bundler::Picoruby::PICORUBY_REVISION)
PICORUBY_BINARY = Bundler::Picoruby.built_binary(PICORUBY_SOURCE)

task :picoruby do
  Bundler::Picoruby.build(PICORUBY_SOURCE) or abort("picoruby: build of PicoRuby #{Bundler::Picoruby::PICORUBY_REVISION} failed")
end

task "picoruby:profile" do
  Bundler::Picoruby.build(PICORUBY_SOURCE, "profile") or abort("picoruby: the profile build failed")
  puts Bundler::Picoruby.built_binary(PICORUBY_SOURCE, "profile")
end

task "picoruby:verify" => :picoruby do
  record = File.join(File.dirname(Bundler::Picoruby.build_record(PICORUBY_SOURCE, "clean")), "verified.sha256")
  inputs = Digest::SHA256.hexdigest(File.read(Bundler::Picoruby.build_record(PICORUBY_SOURCE)))
  if File.file?(record) && File.read(record) == inputs
    puts "PASS verify: the binary is that of a clean build, compared before with the same inputs"
    next
  end
  FileUtils.rm_rf(File.dirname(record))
  ENV["LC_ALL"] = "C"
  Bundler::Picoruby.build(PICORUBY_SOURCE, "clean") or abort("picoruby: the clean build failed")
  same = FileUtils.compare_file(PICORUBY_BINARY, Bundler::Picoruby.built_binary(PICORUBY_SOURCE, "clean"))
  same or abort("picoruby: #{PICORUBY_BINARY} differs from a clean build")
  File.write(record, inputs)
  puts "PASS verify: the binary is that of a clean build"
end

task "picoruby:clean" do
  Dir.glob(File.join(__dir__, "test/cache/picoruby/*")).each do |dir|
    FileUtils.rm_rf(dir) unless dir == PICORUBY_SOURCE
  end
end

task :picoruby_binary do
  next if ENV["PICORUBY"]
  Rake::Task[:picoruby].invoke
  ENV["PICORUBY"] = PICORUBY_BINARY
end

PICORUBY_HOME = File.join(__dir__, "test/generated/ruby")
SUITE_OUTPUT = Mutex.new

def run_suite(name, script = "#{name}/run.rb")
  output, status = Open3.capture2e(RbConfig.ruby, File.join(__dir__, "test", script))
  SUITE_OUTPUT.synchronize { $stdout.write(output) }
  status.success? or raise "test:#{name} failed"
end

task picoruby_home: :picoruby_binary do
  made = File.join(PICORUBY_HOME, "bin/picoruby")
  next if File.file?(made) && FileUtils.compare_file(made, ENV["PICORUBY"])
  FileUtils.rm_rf(PICORUBY_HOME)
  Bundler::Picoruby.install([PICORUBY_HOME]).zero? or abort("picoruby: cannot make #{PICORUBY_HOME}")
end

task test: ["test:static", "test:compile", "test:build_inputs", "test:core", "test:apps", "test:exec", "test:prefix"]

namespace :test do
  task :static do
    sh(Bundler.unbundled_env.merge("BUNDLE_GEMFILE" => File.join(__dir__, "test/static/Gemfile")), "bundle", "install", "--quiet", unsetenv_others: true, verbose: false)
    run_suite("static")
  end

  task(compile: :picoruby_binary) { run_suite("compile", "static/compile.rb") }

  task(:build_inputs) { run_suite("build_inputs") }

  %w[core apps].each { |name| task(name => :picoruby_home) { run_suite(name) } }

  %w[exec prefix spinel].each { |name| task(name => :picoruby_binary) { run_suite(name) } }
end
