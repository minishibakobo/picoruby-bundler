require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-redcloth-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'RedClothNative, the C extension of the RedCloth gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '4.4.0'
  sources = CRubyExtension.unpack(spec, 'RedCloth', version, '7d193873546f7a44113749c14976d5b141a2e6aac2466d20aad5746744f4ea17')

  cc.defines << %(REDCLOTH_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/redcloth_scan"
  CRubyExtension.compile(spec, sources, 'ext/redcloth_scan/*.c')
end
