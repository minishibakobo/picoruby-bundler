require "rubygems"; Gem.setup(Gem.find_lockfile, Gem.path, strict: false)
$LOAD_PATH.unshift("$S/ride/tl")
module Gem; def self.default_dir = path.first; def self.user_dir = path.first; def self.user_home = ENV["HOME"]; end
module Bundler
  def self.require(*groups) = File.read("Gemfile").scan(/^\s*gem "([^"]+)"/).flatten.each { |n| next if %w[bootsnap debug web-console tzinfo-data kamal thruster image_processing rubocop-rails-omakase brakeman bundler-audit].include?(n); begin; Kernel.instance_method(:require).bind_call(self, n.tr("-", "/")) ; rescue LoadError => e; begin; Kernel.instance_method(:require).bind_call(self, n); rescue LoadError; $stderr.puts "SKIP #{n} #{e.message}"; end; end }
  def self.root = Dir.pwd
  def self.env = nil
end
require "concurrent/utility/engine"
module Concurrent; class << self; def on_cruby? = true; def on_mruby? = false; end; end
class Encoding::Name; def dummy? = false; def ascii_compatible? = !start_with?("UTF-16", "UTF-32"); def names = [to_s]; end
at = Module.new { def build(app) = args.last.is_a?(Hash) ? klass.new(app, *args[0..-2], **args.last, &block) : super }
require "action_dispatch"; ActionDispatch::MiddlewareStack::Middleware.prepend(at)
