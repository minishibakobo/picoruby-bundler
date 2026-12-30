require "bundler"
require "fileutils"
require "open3"
require "rbconfig"
require_relative "parallel"

ENV["LC_ALL"] = "C.UTF-8" unless Encoding.default_external == Encoding::UTF_8
HOME_OF_PICORUBY = ENV.fetch("PICORUBY_HOME") { File.expand_path("generated/ruby", __dir__) }
ENGINES = { "CRuby" => File.dirname(RbConfig.ruby), "PicoRuby" => File.join(HOME_OF_PICORUBY, "bin") }.freeze

def install_bundles(directories)
  ENGINES.each_value do |bin|
    environment = Bundler.unbundled_env.merge("PATH" => "#{bin}:#{ENV["PATH"]}")
    directories.each do |directory|
      FileUtils.rm_f(File.join(directory, "Gemfile.lock")) if bin == ENGINES["CRuby"]
      system(environment, "bundle", "install", "--quiet", chdir: directory, unsetenv_others: true) or abort("bundle install failed in #{directory} with #{bin}")
    end
  end
end

def differences(expected, actual)
  pairs = expected.lines.zip(actual.lines).to_a
  pairs.each_with_index.filter_map { |(left, right), index| "line #{index + 1}: CRuby #{left.inspect} PicoRuby #{right.inspect}" if left != right }.first(20) + (actual.lines.size > expected.lines.size ? ["PicoRuby printed more lines"] : [])
end

def compare(names)
  passed = names.any?
  Parallel.each_in_order(names, ->(name) { [name, yield("CRuby", name), yield("PicoRuby", name)] }) do |name, (expected, status), (actual, _)|
    problems = differences(expected, actual)
    problems.unshift("#{name} does not pass on CRuby\n#{expected}") unless status.success?
    passed &&= problems.empty?
    puts problems.empty? ? "PASS #{name}: #{expected.lines.size} lines" : "FAIL #{name}", problems
  end
  exit passed
end
