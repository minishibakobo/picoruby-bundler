require_relative 'cruby_tables'

MRuby::Gem::Specification.new('picoruby-cruby-core') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "The methods and behavior of CRuby's core classes that mruby and the built-in gems of PicoRuby lack"

  %w[mruby-array-ext mruby-complex mruby-encoding mruby-encoding-transcode mruby-enum-ext mruby-enum-lazy mruby-enumerator mruby-errno mruby-error mruby-exit mruby-hash-ext mruby-io mruby-kernel-ext mruby-metaprog mruby-method mruby-numeric-ext mruby-object-ext mruby-objectspace mruby-proc-ext mruby-random mruby-range-ext mruby-rational mruby-regexp mruby-set mruby-string-ext mruby-struct mruby-symbol-ext].each do |name|
    spec.add_dependency name
  end
  %w[picoruby-encoding-ext picoruby-env picoruby-require picoruby-random].each { |name| spec.add_dependency name }

  tables, source = "#{build_dir}/cruby_tables.rb", CRubyTables.source
  unless File.file?(tables) && File.read(tables) == source
    FileUtils.mkdir_p(build_dir)
    File.write(tables, source)
  end
  before, after = [%w[features implicit_conversion ruby_constants conversion], %w[encoding encode raise exit marshal enumerable range enumerator numeric random env regexp]].map { |files| files.map { |name| "#{dir}/mrblib/#{name}.rb" } }
  spec.rbfiles = [*before, tables, *after]
end
