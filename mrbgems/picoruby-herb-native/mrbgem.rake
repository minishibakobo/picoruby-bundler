require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-herb-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'HerbNative, the C extension of the herb gem on mruby'

  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '0.11.3'
  sources = CRubyExtension.unpack(spec, 'herb', version, '9a7e18732354a44fb40e009522243fb24b882346f184c9df411a56cc44e91cd1')

  cc.include_paths << "#{build.build_root}/prism/include"
  cc.include_paths << "#{build.gems['mruby-compiler'].dir}/vendor/prism/include"
  cc.include_paths << "#{sources}/src/include"
  cc.defines << 'HERB_EXCLUDE_PRETTYPRINT'
  cc.defines << %(HERB_NATIVE_VERSION=\\"#{version}\\")
  CRubyExtension.compile(spec, sources, '{ext/herb,src}/**/*.c')
end
