MRuby::Gem::Specification.new('picoruby-encoding-iconv') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'String#encode and String#force_encoding for the encodings that iconv of the C library knows, such as Shift_JIS, ISO-2022-JP and UTF-16'

  %w[mruby-encoding mruby-encoding-transcode mruby-string-ext picoruby-encoding-ext].each { |name| spec.add_dependency name }
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
  spec.add_dependency 'picoruby-core-gaps', gemdir: File.expand_path('../picoruby-core-gaps', __dir__)

  build.linker.libraries << 'iconv' if RUBY_PLATFORM.include?('darwin')
  spec.rbfiles = %w[tables japanese transcoder encode converter integer].map { |name| "#{dir}/mrblib/#{name}.rb" }
end
