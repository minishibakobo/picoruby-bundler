require "rubygems/ext"
require "rubygems/installer"

module PicorubyBundler
  EXTENSION_CACHE = File.join(ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache"), "picoruby-bundler", "extensions")

  # Has the CRuby that made this directory build the extensions of a gem with its extconf.rb, and answers whether they are there
  def self.build(spec, arguments)
    return false unless File.executable?(CRUBY)
    require "tempfile"
    record = {
      "full_name" => File.basename(spec.full_gem_path), "name" => spec.name, "version" => spec.version.to_s, "gem_dir" => spec.full_gem_path,
      "package" => nil, "from_directory" => true, "extensions" => spec.extensions, "arguments" => arguments.join(" ")
    }
    kept = ENV.to_hash.keys.grep(/\A(?:BUNDLE|BUNDLER|GEM|RUBY)/).to_h { [it, nil] }
    Tempfile.create("picoruby-gem") do |file|
      file.write(record.inspect)
      file.flush
      script = File.join(HOME, "build/lib/bundler/picoruby/build_gem.rb")
      system(kept.merge("GEM_PATH" => Gem.path.join(File::PATH_SEPARATOR)), CRUBY, script, CRubyApi.describe(EXTENSION_CACHE), file.path, spec.extension_dir)
    end
  end
end

def Gem.platform_defaults = %w[install update].to_h { [it, "--no-document"] }

class Gem::Ext::Builder
  def build_extensions
    return if @spec.extensions.empty?
    require "fileutils"
    FileUtils.mkdir_p @spec.extension_dir
    unless PicorubyBundler.build(@spec, @build_args)
      alert_warning "The C extension of #{@spec.full_name} did not build for PicoRuby. The gem runs only as far as it does without it."
    end
    FileUtils.touch @spec.gem_build_complete_path
  end
end

class Gem::Installer
  alias __shebang_with_path shebang

  def shebang(name) = __shebang_with_path(name).sub(/\A#!#{Regexp.escape(Gem.ruby)}(?=\s|\z)/, "#!/usr/bin/env ruby")
end
