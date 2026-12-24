if defined?(FFINative)
  CRubyFeatures.register("ffi") do
    require "ffi/version"
    CRubyFeatures.load_extension(FFINative, "ffi", FFI::VERSION)
    require "ffi/ffi"
  end
end
