CRubyFeatures.register("racc/cparse") do
  require "racc/info"
  CRubyFeatures.load_extension(RaccNative, "racc", Racc::VERSION)
end
