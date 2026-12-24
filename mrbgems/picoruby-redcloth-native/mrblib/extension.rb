CRubyFeatures.register("redcloth_scan", "redcloth_scan.so") { CRubyFeatures.load_extension(RedClothNative, "RedCloth", Gem.loaded_specs["RedCloth"]&.version.to_s) }
