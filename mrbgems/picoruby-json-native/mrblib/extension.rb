module JsonExtension
  VERSIONS = {[3, 0] => "3_3_2", [2, 19] => "2_21_2", [2, 18] => "2_18_0"}

  def self.load(name)
    version = JSON::VERSION.split(".").first(2).map(&:to_i)
    extension = VERSIONS.find { |oldest, _| (version <=> oldest) >= 0 }&.last
    return if extension && version[0] <= 3 && JsonNative.load(name, extension)
    raise LoadError, "json #{JSON::VERSION} does not work with this PicoRuby, which has the C extensions for json 2.18 to 3.x"
  end
end

%w[parser generator].each { |name| CRubyFeatures.register("json/ext/#{name}") { JsonExtension.load(name) } }
