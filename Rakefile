require "bundler"
require "fileutils"
require_relative "lib/bundler/picoruby"

PICORUBY_SOURCE = File.join(__dir__, "test/cache/picoruby", Bundler::Picoruby::PICORUBY_REVISION)
PICORUBY_BINARY = Bundler::Picoruby.built_binary(PICORUBY_SOURCE)

file PICORUBY_BINARY => [Bundler::Picoruby::BUILD_CONFIG, *FileList[File.join(__dir__, "mrbgems/**/*")].select { |path| File.file?(path) }] do
  Bundler::Picoruby.build(PICORUBY_SOURCE) or abort("picoruby: build of PicoRuby #{Bundler::Picoruby::PICORUBY_REVISION} failed")
  FileUtils.touch(PICORUBY_BINARY)
end

task picoruby: PICORUBY_BINARY

task "picoruby:profile" do
  Bundler::Picoruby.build(PICORUBY_SOURCE, "profile") or abort("picoruby: the profile build failed")
  puts Bundler::Picoruby.built_binary(PICORUBY_SOURCE, "profile")
end

task "picoruby:verify" => :picoruby do
  FileUtils.rm_rf(File.join(PICORUBY_SOURCE, "build-clean"))
  ENV["LC_ALL"] = "C"
  Bundler::Picoruby.build(PICORUBY_SOURCE, "clean") or abort("picoruby: the clean build failed")
  same = FileUtils.compare_file(PICORUBY_BINARY, Bundler::Picoruby.built_binary(PICORUBY_SOURCE, "clean"))
  same or abort("picoruby: #{PICORUBY_BINARY} differs from a clean build")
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

task test: ["test:core", "test:stdlib", "test:frameworks", "test:sinatra", "test:prefix"]

namespace :test do
  task core: :picoruby_binary do
    sh({ "BUNDLE_GEMFILE" => File.join(__dir__, "test/core/Gemfile") }, "bundle", "install", "--quiet")
    ruby File.join(__dir__, "test/core/run.rb")
  end

  task stdlib: :picoruby_binary do
    sh({ "BUNDLE_GEMFILE" => File.join(__dir__, "test/stdlib/bundler_require_fixtures/Gemfile") }, "bundle", "install", "--quiet")
    ruby File.join(__dir__, "test/stdlib/run.rb")
  end

  task frameworks: :picoruby_binary do
    sh({ "BUNDLE_GEMFILE" => File.join(__dir__, "test/frameworks/Gemfile") }, "bundle", "install", "--quiet")
    ruby File.join(__dir__, "test/frameworks/run.rb")
  end

  task prefix: :picoruby_binary do
    ruby File.join(__dir__, "test/prefix/run.rb")
  end

  task sinatra: :picoruby_binary do
    sh({ "BUNDLE_GEMFILE" => File.join(__dir__, "test/sinatra/Gemfile") }, "bundle", "install", "--quiet")
    ruby File.join(__dir__, "test/sinatra/run.rb")
  end
end
