module CRubyFeatures
  LOADERS = {}
  LOADED = {}
  # The suffix of the extensions that PicoRuby loads
  EXTENSION = "mrbso"
  # The directories whose files a require by full path names as well as one by the name of the feature
  DIRECTORIES = []

  def self.register(*features, &loader) = features.each { LOADERS[it] = loader }

  def self.find(name)
    return name if LOADERS.key?(name)
    name = name_of(name)
    LOADERS.keys.find { it == name } if name
  end

  # What a full path stands for among the features of PicoRuby itself, or nil
  def self.name_of(path)
    return unless String === path && path.start_with?("/")
    directory = DIRECTORIES.find { path.start_with?(it) && path[it.size] == "/" } or return
    name = path[directory.size + 1..].sub(/\.(?:rb|so|bundle|#{EXTENSION})\z/, "").sub(%r{(?<=/)\d+\.\d+/(?=[^/]+\z)}, "")
    [name, "#{name}.so"].find { LOADERS.key?(it) || $LOADED_FEATURES.include?(it) || ![nil, :lazy].include?(extern(it)) }
  end

  def self.require(name)
    name = name_of(name) || name
    feature = LOADERS.key?(name) ? name : nil
    return yield(name) unless feature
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

  def self.file(name) = $LOAD_PATH.map { File.join(it, "#{name}.rb") }.find { File.file?(it) }
end

module Kernel
  alias __require_feature require

  def require(name) = CRubyFeatures.require(name) { __require_feature(it) }

  def require_relative(path)
    location = caller_locations(0, 1)[0]
    file = location && location.path
    raise LoadError, "cannot infer basepath" if file.nil? || file == "(eval)" || file == "(unknown)"
    file = File.realpath(file) if File.exist?(file)
    file = File.expand_path(path, File.dirname(file))
    CRubyFeatures.require(file) { __require_feature(it) }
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
