module CRubyFeatures
  LOADERS = {}
  LOADED = {}

  def self.register(*features, &loader) = features.each { LOADERS[it] = loader }

  def self.find(name)
    return name if LOADERS.key?(name)
    return unless String === name && name.start_with?("/")
    path = name.sub(%r{/\d+\.\d+/(?=[^/]+\.so\z)}, "/")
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

  module_function :require, :require_relative
end

CRubyFeatures.register("time") { CRubyFeatures.file("time")&.then { load(it) } }
