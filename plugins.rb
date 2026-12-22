require_relative "lib/bundler/picoruby"

Bundler::Plugin::API.hook(Bundler::Plugin::Events::GEM_AFTER_INSTALL_ALL) do |dependencies|
  Bundler::Picoruby.write(Bundler::Picoruby.dir, Bundler.default_gemfile.to_s, dependencies, Bundler.definition.requested_specs)
end

class PicorubyCommand < Bundler::Plugin::API
  command "picoruby"

  def exec(_command, args)
    Bundler::Picoruby.run(args)
  end
end
