CRubyFeatures.register("msgpack/msgpack") { CRubyFeatures.load_extension(MsgpackNative, "msgpack", Gem.loaded_specs["msgpack"]&.version.to_s) }
