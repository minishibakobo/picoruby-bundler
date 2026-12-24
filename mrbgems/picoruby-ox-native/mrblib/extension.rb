CRubyFeatures.register("ox/ox") { CRubyFeatures.load_extension(OxNative, "ox", Gem.loaded_specs["ox"]&.version.to_s) }
