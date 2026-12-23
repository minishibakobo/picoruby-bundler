require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-ruby-ll-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'RubyLLNative, the C extension of the ruby-ll gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '2.2.0'
  sources = CRubyExtension.unpack(spec, 'ruby-ll', version, 'f8811ae1dfc77d6d95033a615aacb6ab8e93fb9f421fefe75107b077dc9ab588')

  cc.defines << %(RUBY_LL_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/c"
  CRubyExtension.compile(spec, sources, 'ext/c/*.c')
end
