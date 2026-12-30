module CRubyExtensions
  DLEXT = CRubyFeatures::EXTENSION
  SUFFIX = /\.(?:so|bundle|dll|#{DLEXT})\z/

  def self.find(feature)
    name = feature.sub(SUFFIX, "")
    candidates = name.start_with?("/") ? [name] : $LOAD_PATH.map { File.join(it, name) }
    candidates.map { "#{it}.#{DLEXT}" }.find { File.file?(it) }
  end

  def self.require(feature)
    path = find(feature)
    return nil unless path
    return false if $LOADED_FEATURES.include?(path)
    $LOADED_FEATURES << path
    begin
      CRubyApi.load(path, "Init_#{File.basename(path)[/\A[^.]+/]}")
    rescue Exception
      $LOADED_FEATURES.delete(path)
      raise
    end
    true
  end
end

module Kernel
  def __require_file(name)
    path = __require_find(name)
    return __require_found(path) if path
    loaded = CRubyExtensions.require(name)
    raise __require_load_error(name) if loaded.nil?
    loaded
  end
end
