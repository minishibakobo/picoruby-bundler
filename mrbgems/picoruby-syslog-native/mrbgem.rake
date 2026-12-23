require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-syslog-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'SyslogNative, the C extension of the syslog gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '0.4.0'
  sources = CRubyExtension.unpack(spec, 'syslog', version, 'c4c38ae982fe72903ec41094b5e5f2dcbbc66f510d0225c9702e5e980d827472')

  cc.defines << %(SYSLOG_NATIVE_VERSION=\\"#{version}\\")
  CRubyExtension.compile(spec, sources, 'ext/syslog/syslog.c')
end
