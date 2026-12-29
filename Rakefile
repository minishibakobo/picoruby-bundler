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

GEMFILES = %w[test/core test/core/json_2 test/stdlib/bundler_require_fixtures test/frameworks test/sinatra].map { |directory| File.join(__dir__, directory, "Gemfile") }

def install_bundle(gemfile) = sh(Bundler.unbundled_env.merge("BUNDLE_GEMFILE" => gemfile), "bundle", "install", "--quiet", unsetenv_others: true)

def run_suite(name, script = "#{name}/run.rb")
  output, status = Open3.capture2e(RbConfig.ruby, File.join(__dir__, "test", script))
  SUITE_OUTPUT.synchronize { $stdout.write(output) }
  status.success? or raise "test:#{name} failed"
end

SUITE_OUTPUT = Mutex.new

task test: ["test:static", "test:compile", "test:suites"]

namespace :test do
  task :static do
    install_bundle(File.join(__dir__, "test/static/Gemfile"))
    run_suite("static")
  end

  task(compile: :picoruby_binary) { run_suite("compile", "static/compile.rb") }

  multitask suites: ["test:build_inputs", "test:core", "test:stdlib", "test:frameworks", "test:sinatra", "test:prefix", "test:extension"]

  task bundles: :picoruby_binary do
    GEMFILES.each { |gemfile| install_bundle(gemfile) }
  end

  %w[core stdlib frameworks sinatra extension].each do |name|
    task(name => :bundles) { run_suite(name) }
  end

  task(prefix: :picoruby_binary) { run_suite("prefix") }

  task(spinel: :picoruby_binary) { run_suite("spinel") }

  task(:build_inputs) { run_suite("build_inputs") }
end
