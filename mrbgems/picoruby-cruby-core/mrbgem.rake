MRuby::Gem::Specification.new('picoruby-cruby-core') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "The methods and behavior of CRuby's core classes that mruby and the built-in gems of PicoRuby lack"

  %w[mruby-array-ext mruby-complex mruby-encoding mruby-encoding-transcode mruby-enum-ext mruby-enum-lazy mruby-enumerator mruby-errno mruby-error mruby-exit mruby-hash-ext mruby-io mruby-kernel-ext mruby-metaprog mruby-method mruby-numeric-ext mruby-object-ext mruby-objectspace mruby-proc-ext mruby-random mruby-range-ext mruby-rational mruby-regexp mruby-set mruby-string-ext mruby-stringio mruby-struct mruby-symbol-ext].each do |name|
    spec.add_dependency name
  end
  %w[picoruby-encoding-ext picoruby-env picoruby-require picoruby-random picoruby-zlib].each { |name| spec.add_dependency name }

  spec.add_dependency 'picoruby-time-native', gemdir: File.expand_path('../picoruby-time-native', __dir__)

  spec.rbfiles = %w[
    features implicit_conversion ruby_constants module conversion encoding_names encoding exceptions
    errno stringio raise backtrace exit object_space set_core marshal coverage
    enumerable range hash enumerator gc messages numeric random unicode_normalize
    env grapheme_break regexp copy zlib_inflate method_owner
  ].map { |name| "#{dir}/mrblib/#{name}.rb" }
end
