require 'open3'
require 'shellwords'
require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-fiddle-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'FiddleNative, the C extension of the fiddle gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '1.1.9'
  output = ->(*command) { Open3.capture2e(*command).then { |text, status| text.strip if status.success? } rescue nil }
  flags = output.call('pkg-config', '--cflags', 'libffi')
  libraries = output.call('pkg-config', '--libs', 'libffi')
  sdk = output.call('xcrun', '--show-sdk-path') if RUBY_PLATFORM.include?('darwin')
  if !libraries && sdk && File.file?("#{sdk}/usr/include/ffi/ffi.h")
    flags = '-DUSE_HEADER_HACKS'
    libraries = '-lffi'
  end

  if libraries
    sources = CRubyExtension.unpack(spec, 'fiddle', version, '1caf25cf1d98005b30de44dc6a5f9db7b3bc599e880a30596b9ecdc1376904e2')
    cc.include_paths << "#{sources}/ext/fiddle"
    cc.flags.concat(flags.shellsplit)
    cc.defines << %(FIDDLE_NATIVE_VERSION=\\"#{version}\\")
    cc.defines << %(RUBY_PLATFORM=\\"#{RUBY_PLATFORM}\\")
    cc.defines << 'HAVE_DLFCN_H' << 'HAVE_DLERROR' << 'HAVE_DLOPEN' << 'HAVE_DLCLOSE' << 'HAVE_DLSYM' << 'HAVE_SYS_MMAN_H'
    cc.defines << 'USE_FFI_CLOSURE_ALLOC=1' << 'HAVE_FFI_PREP_CIF_VAR'
    cc.defines << 'TYPE_SSIZE_T=TYPE_LONG' << 'TYPE_PTRDIFF_T=TYPE_LONG' << 'TYPE_INTPTR_T=TYPE_LONG' << 'SIGNEDNESS_OF_SIZE_T=+1'
    build.linker.flags_after_libraries.concat(libraries.shellsplit)
    build.linker.flags_after_libraries << '-ldl' unless RUBY_PLATFORM.include?('darwin')

    CRubyExtension.compile(spec, sources, 'ext/fiddle/*.c')
  else
    warn 'picoruby-fiddle-native: libffi is not found, so PicoRuby is built without the extension of fiddle'
  end
end
