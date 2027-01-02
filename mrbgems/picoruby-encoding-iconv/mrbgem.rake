MRuby::Gem::Specification.new('picoruby-encoding-iconv') do |spec|
  spec.license = 'MIT'
  spec.author  = 'minishibakobo'
  spec.summary = 'The encodings of CRuby by name, and String#encode to and from them over iconv (POSIX)'

  spec.add_dependency 'picoruby-encoding-ext'
  spec.add_dependency 'mruby-encoding-transcode', gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-encoding-transcode"

  build.linker.libraries << 'iconv' if RUBY_PLATFORM.include?('darwin')
end
