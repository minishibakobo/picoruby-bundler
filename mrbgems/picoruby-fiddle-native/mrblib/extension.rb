if defined?(FiddleNative)
  CRubyFeatures.register("fiddle/ffi_backend") do
    require "fiddle/version"
    CRubyFeatures.load_extension(FiddleNative, "fiddle", Fiddle::VERSION)
    Fiddle.const_set(:FFI, Module.new)
    Fiddle::FFI.define_singleton_method(:errno) { Thread.current[:__FIDDLE_LAST_ERROR__] }
    Fiddle::FFI.define_singleton_method(:errno=) { |error| Thread.current[:__FIDDLE_LAST_ERROR__] = error }
  end
end
