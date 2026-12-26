require 'open3'
require 'shellwords'
require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-ffi-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'FFINative, the C extension of the ffi gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '1.17.4'
  output = ->(*command) { Open3.capture2e(*command).then { |text, status| text.strip if status.success? } rescue nil }
  flags = output.call('pkg-config', '--cflags', 'libffi')
  libraries = output.call('pkg-config', '--libs', 'libffi')
  sdk = output.call('xcrun', '--show-sdk-path') if RUBY_PLATFORM.include?('darwin')
  if !libraries && sdk && File.file?("#{sdk}/usr/include/ffi/ffi.h")
    flags = '-DUSE_HEADER_HACKS'
    libraries = '-lffi'
  end

  if libraries
    sources = CRubyExtension.unpack(spec, 'ffi', version, 'bcd1642e06f0d16fc9e09ac6d49c3a7298b9789bcb58127302f934e437d60acf')
    cc.include_paths << "#{dir}/include"
    cc.flags.concat(flags.shellsplit)
    cc.defines << %(FFI_NATIVE_VERSION=\\"#{version}\\")
    cc.defines << 'HAVE_FFI_PREP_CIF_VAR' << 'HAVE_RAW_API' << 'HAVE_RB_GC_MARK_MOVABLE'
    cc.defines << 'USE_FFI_ALLOC' if RUBY_PLATFORM.match?(/arm64.*darwin/)
    build.linker.flags_after_libraries.concat(libraries.shellsplit)
    build.linker.flags_after_libraries << '-ldl' unless RUBY_PLATFORM.include?('darwin')

    CRubyExtension.compile(spec, sources, 'ext/ffi_c/*.c')
  else
    warn 'picoruby-ffi-native: libffi is not found, so PicoRuby is built without the extension of ffi'
  end
end
