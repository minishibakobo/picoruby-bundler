require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-redcarpet-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'RedcarpetNative, the C extension of the redcarpet gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '3.6.1'
  sources = CRubyExtension.unpack(spec, 'redcarpet', version, 'd444910e6aa55480c6bcdc0cdb057626e8a32c054c29e793fa642ba2f155f445')

  cc.defines << %(REDCARPET_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/redcarpet"
  CRubyExtension.compile(spec, sources, 'ext/redcarpet/*.c')
end
