module CRubyExtensions
  DLEXT = CRubyFeatures::EXTENSION
  SUFFIX = /\.(?:so|bundle|dll|#{DLEXT})\z/
  Entry = Struct.new(:libraries, :directory, :record)

  @gems = []

  class << self
    def use(gems, &builder)
      @gems = gems.map { Entry.new(*it) }
      @builder = builder
    end

    def missing = @gems.reject { File.directory?(it.directory) }.map(&:record)

    def find(feature)
      name = feature.sub(SUFFIX, "")
      @gems.each do |gem|
        inside = inside(gem, name)
        next unless inside
        path = File.join(gem.directory, "#{inside}.#{DLEXT}")
        return path if File.file?(path)
      end
      candidates = name.start_with?("/") ? [name] : $LOAD_PATH.map { File.join(it, name) }
      candidates.map { "#{it}.#{DLEXT}" }.find { File.file?(it) }
    end

    def require(feature)
      path = find(feature) || (find(feature) if build(feature.sub(SUFFIX, "")))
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

    private

    def inside(gem, name)
      return name unless name.start_with?("/")
      library = gem.libraries.find { name.start_with?(it) && name[it.size] == "/" }
      library && name[library.size + 1..]
    end

    def build(name)
      gem = @gems.find { |candidate| !File.directory?(candidate.directory) && candidate.record["features"].include?(inside(candidate, name)) }
      gem && @builder.call(gem.record)
    end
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
