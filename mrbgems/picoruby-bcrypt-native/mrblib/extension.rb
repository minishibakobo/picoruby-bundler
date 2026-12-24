CRubyFeatures.register("bcrypt_ext") { CRubyFeatures.load_extension(BcryptNative, "bcrypt", Gem.loaded_specs["bcrypt"]&.version.to_s) }
