require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-psych-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'PsychNative, the C extension of the psych gem with its libyaml on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '5.5.5'
  sources = CRubyExtension.unpack(spec, 'psych', version, 'd5ede8f0b49d8793e0402ddff343dbe891304a98073ddecad03c4117920ae885')
  libyaml = CRubyExtension.download(spec, 'https://github.com/yaml/libyaml/releases/download/0.2.5/yaml-0.2.5.tar.gz', 'c642ae9b75fee120b2d96c712538bd2cf283228d2337df2cf2988e3c02678ef4')

  cc.defines << %(PSYCH_NATIVE_VERSION=\\"#{version}\\")
  cc.defines << 'YAML_VERSION_MAJOR=0' << 'YAML_VERSION_MINOR=2' << 'YAML_VERSION_PATCH=5' << %(YAML_VERSION_STRING=\\"0.2.5\\")
  cc.include_paths << "#{libyaml}/include"
  cc.include_paths << "#{sources}/ext/psych"
  CRubyExtension.compile(spec, libyaml, 'src/*.c')
  CRubyExtension.compile(spec, sources, 'ext/psych/*.c')
end
