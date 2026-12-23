require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-oga-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'OgaNative, the C extension of the oga gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '3.5'
  sources = CRubyExtension.unpack(spec, 'oga', version, '2b65fe1dd192c01079f93748a04a7a8011369e4c99ea1c7e73f4a037e3229353')

  cc.defines << %(OGA_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/c"
  CRubyExtension.compile(spec, sources, 'ext/c/*.c')
end
