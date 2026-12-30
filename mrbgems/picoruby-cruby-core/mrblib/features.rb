module CRubyFeatures
  LOADERS = {}
  LOADED = {}
  LOADING = {}
  FILES = {}
  EXTENSION = "mrbso"
  DIRECTORIES = []

  def self.register(*features, &loader) = features.each { LOADERS[it] = loader }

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

  def self.loaded_by_name?(name)
    return false if name.start_with?("/", ".")
    ending = "/#{name.delete_suffix(".rb")}.rb"
    FILES[File.basename(ending)]&.any? { it.end_with?(ending) && $LOAD_PATH.include?(it.delete_suffix(ending)) && $LOADED_FEATURES.include?(it) }
  end

  def self.load_once(path)
    sleep 0.001 while LOADING.key?(path) && LOADING[path] != Thread.current
    return false if $LOADED_FEATURES.include?(path) || LOADING.key?(path)
    begin
      LOADING[path] = Thread.current
      yield
      (FILES[File.basename(path)] ||= []) << path
      true
    ensure
      LOADING.delete(path)
    end
  end

  def self.file(name) = $LOAD_PATH.map { File.join(it, "#{name}.rb") }.find { File.file?(it) }
end

module Kernel
  alias __require_feature require

  def __require_found(path)
    path = __require_real_path(path)
    CRubyFeatures.load_once(path) { __require_load_file(path) }
  end

  def require(name) = CRubyFeatures.require(name) { !CRubyFeatures.loaded_by_name?(it) && __require_feature(it) }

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
    return __load_file(path.to_s) unless wrap
    Module.new.module_eval(File.read(path), path.to_s, 1)
    true
  end

  module_function :require, :require_relative
end

CRubyFeatures.register("time") { CRubyFeatures.file("time")&.then { load(it) } }

CRubyFeatures.register("ripper") do
  require "prism"
  require "prism/visitor"
  require "prism/translation/ripper/shim"

  class Ripper
    Version = "0.1.0"
  end
end

CRubyFeatures.register("ripper/core", "ripper/lexer", "ripper/filter", "ripper/sexp") { require "ripper" }
