CRubyFeatures.register("redcarpet.so") { CRubyFeatures.load_extension(RedcarpetNative, "redcarpet", Gem.loaded_specs["redcarpet"]&.version.to_s) }
