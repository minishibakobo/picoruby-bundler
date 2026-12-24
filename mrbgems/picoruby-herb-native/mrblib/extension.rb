CRubyFeatures.register("herb/herb") do
  require "herb/version"
  CRubyFeatures.load_extension(HerbNative, "herb", Herb::VERSION)
end
