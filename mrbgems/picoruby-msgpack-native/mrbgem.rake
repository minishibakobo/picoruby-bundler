require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-msgpack-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'MsgpackNative, the C extension of the msgpack gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '1.8.8'
  sources = CRubyExtension.unpack(spec, 'msgpack', version, 'c7eab4ba08d2b272bf1d8bf1c2f9342b90d8e7a230efd2bf66389052f123320e')

  cc.defines << 'HAVE_RB_ENC_INTERNED_STR' << 'HAVE_RB_HASH_NEW_CAPA' << 'HAVE_RB_PROC_CALL_WITH_BLOCK' << 'HAVE_RB_GC_MARK_LOCATIONS' << 'HASH_ASET_DEDUPE=0' << 'STR_UMINUS_DEDUPE_FROZEN=0'
  cc.defines << %(MSGPACK_NATIVE_VERSION=\\"#{version}\\")
  cc.include_paths << "#{sources}/ext/msgpack"
  CRubyExtension.compile(spec, sources, 'ext/msgpack/*.c')
end
