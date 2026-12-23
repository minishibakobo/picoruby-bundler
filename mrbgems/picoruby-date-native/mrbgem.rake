require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-date-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'DateNative, the C extension of the date gem on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '3.7.1'
  sources = CRubyExtension.unpack(spec, 'date', version, '43ee12d968755d823e88b146f226e4d82895988d213aeb3bba7b2583b5e9ded7')

  cc.defines << %(DATE_NATIVE_VERSION=\\"#{version}\\")
  cc.defines << 'NDEBUG' << 'HAVE_RB_CATEGORY_WARN' << 'HAVE_RB_INT_POSITIVE_POW' << 'HAVE_RUBY_SCAN_DIGITS'
  cc.defines << 'HAVE_SYS_TIME_H' << 'HAVE_FLOAT_H' << 'HAVE_GMTIME_R' << 'HAVE_CLOCK_GETTIME' << 'HAVE_STRUCT_TM_TM_GMTOFF'
  cc.include_paths << "#{sources}/ext/date"
  CRubyExtension.compile(spec, sources, 'ext/date/*.c')
end
