module CRubyFeatures
  LOADERS = {}
  LOADED = {}

  def self.register(*features, &loader) = features.each { LOADERS[it] = loader }

  def self.find(name)
    return name if LOADERS.key?(name)
    return unless String === name && name.start_with?("/")
    path = name.sub(/\.bundle\z/, ".so").sub(%r{/\d+\.\d+/(?=[^/]+\.so\z)}, "/")
    LOADERS.keys.find { path.end_with?("/lib/#{it}") }
  end

  def self.require(name)
    feature = find(name)
    return yield unless feature
    return false if LOADED[feature]
    LOADED[feature] = true
    begin
      LOADERS[feature].call
    rescue Exception
      LOADED.delete(feature)
      raise
    end
    true
  end

  def self.load_extension(extension, name, version)
    built = extension::VERSION
    unless version == built || series(version) == series(built)
      raise LoadError, "#{name} #{version} needs a PicoRuby built with its extension, and this one has the extension of #{name} #{built}#{" for #{series(built)}.x" if series(built)}"
    end
    extension.load
  end

  def self.series(version) = version.start_with?("0.") ? nil : version[/\A\d+\.\d+/]

  def self.file(name) = $LOAD_PATH.map { File.join(it, "#{name}.rb") }.find { File.file?(it) }
end

module Kernel
  alias __require_feature require

  def require(name) = CRubyFeatures.require(name) { __require_feature(name) }

  def require_relative(path)
    location = caller_locations(0, 1)[0]
    file = location && location.path
    raise LoadError, "cannot infer basepath" if file.nil? || file == "(eval)" || file == "(unknown)"
    file = File.realpath(file) if File.exist?(file)
    file = File.expand_path(path, File.dirname(file))
    CRubyFeatures.require(file) { __require_feature(file) }
  end

  alias __load_file load

  def load(path, wrap = false)
    path = CRubyCoreConvert.string(path.respond_to?(:to_path) ? path.to_path : path)
    return __load_file(path) unless wrap
    file = path.start_with?("/", "./", "../") ? path : $LOAD_PATH.map { File.join(it, path) }.find { File.file?(it) } || path
    raise LoadError, "cannot load such file -- #{path}" unless File.file?(file)
    (Module === wrap ? wrap : Module.new).module_eval(File.read(file), file, 1)
    true
  end

  module_function :require, :require_relative, :load
end

CRubyFeatures.register("time") { CRubyFeatures.file("time")&.then { load(it) } }

def $LOAD_PATH.resolve_feature_path(feature)
  path = __send__(:__require_find, feature)
  return [:rb, path] if path
  [:so, feature] if CRubyFeatures.find(feature) || CRubyFeatures.find("#{feature}.so")
end
