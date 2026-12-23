require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-bcrypt-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'BcryptNative, the C extension of the bcrypt gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '3.1.22'
  sources = CRubyExtension.unpack(spec, 'bcrypt', version, '1f0072e88c2d705d94aff7f2c5cb02eb3f1ec4b8368671e19112527489f29032')

  cc.defines << '__SKIP_GNU'
  cc.defines << %(BCRYPT_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/mri"
  CRubyExtension.compile(spec, sources, 'ext/mri/{bcrypt_ext,crypt_blowfish,crypt_gensalt,wrapper}.c')
end
