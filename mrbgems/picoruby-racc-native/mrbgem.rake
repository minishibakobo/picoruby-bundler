require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-racc-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'RaccNative, the C extension of the racc gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '1.8.1'
  sources = CRubyExtension.unpack(spec, 'racc', version, '4a7f6929691dbec8b5209a0b373bc2614882b55fc5d2e447a21aaa691303d62f')

  cc.defines << "RACC_INFO_VERSION=#{version}"
  cc.defines << %(RACC_NATIVE_VERSION=\\"#{version}\\")
  CRubyExtension.compile(spec, sources, 'ext/racc/cparse/*.c')
end
