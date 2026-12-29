require_relative "lib/bundler/picoruby"

registered = Bundler::Plugin.index.installed?("bundler-picoruby")
Bundler::Plugin.index.unregister_plugin("bundler-picoruby") if registered && File.expand_path(registered) != __dir__

Bundler::Plugin::API.hook(Bundler::Plugin::Events::GEM_AFTER_INSTALL_ALL) do |dependencies|
  next if RUBY_ENGINE == "mruby"
  Bundler::Picoruby.write(Bundler::Picoruby.dir, Bundler.default_gemfile.to_s, dependencies, Bundler.definition.requested_specs)
  Bundler::Picoruby.build_extensions(Bundler::Picoruby.dir, Bundler.default_gemfile.to_s)
end

class PicorubyCommand < Bundler::Plugin::API
  command "picoruby"

  def exec(_command, args)
    Bundler::Picoruby.run(args)
  end
end
