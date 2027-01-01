require_relative "lib/bundler_picoruby"

Bundler::Plugin.add_hook(Bundler::Plugin::Events::GEM_AFTER_INSTALL_ALL) do
  next unless BundlerPicoRuby.named?(Bundler.default_gemfile)

  entry = BundlerPicoRuby.new(Bundler.default_gemfile, Bundler.default_lockfile)
  entry.make
  entry.enter if BundlerPicoRuby.installing?
end

Bundler::Plugin.add_hook(Bundler::Plugin::Events::GEM_BEFORE_EVAL) do |gemfile, lockfile|
  next unless BundlerPicoRuby.asked? && BundlerPicoRuby.named?(gemfile)

  entry = BundlerPicoRuby.new(gemfile, lockfile)
  entry.enter if entry.made? || !BundlerPicoRuby.installing?
end

Bundler::Plugin.add_hook(Bundler::Plugin::Events::GEM_BEFORE_REQUIRE_ALL) do
  BundlerPicoRuby.new(Bundler.default_gemfile, Bundler.default_lockfile).enter if BundlerPicoRuby.named?(Bundler.default_gemfile)
end
