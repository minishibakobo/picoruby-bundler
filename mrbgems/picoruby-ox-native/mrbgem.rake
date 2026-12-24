require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-ox-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'OxNative, the C extension of the ox gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '2.14.30'
  sources = CRubyExtension.unpack(spec, 'ox', version, 'c6f621ced5212111a84439c8c2ab3926d908d4789d8bfa74bbec2f1beac745c5')

  cc.defines << 'RUBY_TYPE=ruby' << 'RUBY_RUBY' << 'HAVE_PTHREAD_MUTEX_INIT' << 'HAVE_RB_ENC_INTERNED_STR' << 'HAVE_INDEX' << 'HAVE_SYS_UIO_H' << 'HAVE_STRUCT_TM_TM_GMTOFF'
  cc.defines << %(OX_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/ox"
  CRubyExtension.compile(spec, sources, 'ext/ox/*.c')
end
