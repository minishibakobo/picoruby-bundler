require_relative "lib/bundler/picoruby"

registered = Bundler::Plugin.index.installed?("bundler-picoruby")
Bundler::Plugin.index.unregister_plugin("bundler-picoruby") if registered && File.expand_path(registered) != __dir__

class PicorubyCommand < Bundler::Plugin::API
  command "picoruby"

  def exec(_command, args)
    Bundler::Picoruby.run(args)
  end
end
