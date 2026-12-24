CRubyFeatures.register("nokogiri/nokogiri") do
  require "nokogiri/version/constant"
  CRubyFeatures.load_extension(NokogiriNative, "nokogiri", Nokogiri::VERSION)
end
