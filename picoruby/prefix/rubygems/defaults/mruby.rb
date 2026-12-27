require "rubygems/ext"
require "rubygems/installer"

module PicorubyBundler
  def self.missing_extensions(spec)
    spec.extensions.reject do |extension|
      features = extension.end_with?("extconf.rb") ? features_of(File.join(spec.full_gem_path, extension)) : []
      features.any? { CRubyFeatures.find(it) || CRubyFeatures.find("#{it}.so") }
    end
  end

  def self.features_of(extconf)
    File.read(extconf).scan(/create_(?:rust_)?makefile[\s(]+["']([^"']+)["']/).flatten
  rescue SystemCallError
    []
  end
end

def Gem.platform_defaults = %w[install update].to_h { [it, "--no-document"] }

class Gem::Ext::Builder
  def build_extensions
    return if @spec.extensions.empty?
    require "fileutils"
    unless PicorubyBundler.missing_extensions(@spec).empty?
      alert_warning "The C extension of #{@spec.full_name} is not built into PicoRuby, which compiles none here. The gem runs only as far as it does without it."
    end
    FileUtils.mkdir_p @spec.extension_dir
    FileUtils.touch @spec.gem_build_complete_path
  end
end

class Gem::Installer
  alias __shebang_with_path shebang

  def shebang(name) = __shebang_with_path(name).sub(/\A#!#{Regexp.escape(Gem.ruby)}(?=\s|\z)/, "#!/usr/bin/env ruby")
end

class Gem::BasicSpecification
  alias __full_require_paths_of_gem full_require_paths

  def full_require_paths
    return __full_require_paths_of_gem unless name == "prism"
    [File.join(PicorubyBundler::HOME, "prism-#{Prism::VERSION}", "lib")]
  end
end
