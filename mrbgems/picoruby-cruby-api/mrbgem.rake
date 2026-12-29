require 'fileutils'
require 'open3'
require 'rbconfig'
require_relative 'headers'
require_relative 'functions'

MRuby::Gem::Specification.new('picoruby-cruby-api') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "CRuby's C API on mruby, for the C extensions that gems build with their extconf.rb and PicoRuby loads at run time"

  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
  spec.add_dependency 'picoruby-require'
  spec.add_dependency 'picoruby-frame-native', gemdir: File.expand_path('../picoruby-frame-native', __dir__)

  headers, arch_headers = RbConfig::CONFIG.fetch_values('rubyhdrdir', 'rubyarchhdrdir')
  File.file?("#{headers}/ruby/ruby.h") or abort "picoruby-cruby-api: the headers of CRuby are not in #{headers}"
  changed = "#{build_dir}/headers"
  generated = "#{build_dir}/generated"
  CRubyApiHeaders.write(headers, changed)
  cc.include_paths << changed << headers << arch_headers
  rules = %w[headers.rb functions.rb methods.txt mrbgem.rake].map { "#{dir}/#{it}" }
  write = lambda do |path, text|
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
  end

  prototypes = "#{generated}/prototypes.i"
  file(prototypes => rules) do
    write.call("#{generated}/all.h", CRubyApiFunctions::HEADERS.map { "#include <#{it}>\n" }.join)
    text, error, status = Open3.capture3(*cc.command.split, '-E', '-P', '-x', 'c', *[changed, headers, arch_headers].map { "-I#{it}" }, "#{generated}/all.h")
    status.success? or abort "picoruby-cruby-api: cannot read the headers of CRuby: #{error}"
    write.call(prototypes, text)
  end

  functions, classes, missing, exports = %w[functions classes missing exports].map { "#{generated}/#{it}.c" }
  file(functions => [prototypes, *rules]) { write.call(functions, CRubyApiFunctions.source(CRubyApiFunctions.rows("#{dir}/methods.txt"), CRubyApiFunctions.prototypes(File.read(prototypes)))) }
  file(classes => [prototypes, *rules]) { write.call(classes, CRubyApiFunctions.classes_source(CRubyApiFunctions.classes(File.read(prototypes))) + CRubyApiFunctions.version_source) }

  needed = [*Dir.glob("#{dir}/include/*.h"), *rules, MRuby::Build.mruby_config_path]
  load_object, *written = objs.partition { it.end_with?("src/load#{exts.object}") }.flatten
  [functions, classes].each do |source|
    written << objfile(source.delete_suffix('.c'))
    objs << written.last
  end
  written.each do |object|
    source = [functions, classes].find { objfile(it.delete_suffix('.c')) == object } || "#{dir}/src/#{File.basename(object, exts.object)}.c"
    file(object => [source, *needed]) { cc.run(object, source) }
  end

  # The table of the functions is made from what the code above defines, by the name in the object files: the headers call
  # many functions by another one. So it goes into the object of load.c, the last one that is compiled.
  symbols = "#{generated}/symbols.list"
  file(load_object => ["#{dir}/src/load.c", prototypes, *written, *needed]) do
    declared = CRubyApiFunctions.prototypes(File.read(prototypes))
    parts = [load_object, missing, exports].map { "#{it.delete_suffix('.c').delete_suffix(exts.object)}.part#{exts.object}" }
    cc.run(parts[0], "#{dir}/src/load.c")
    defined = CRubyApiFunctions.defined([*written, parts[0]])
    write.call(missing, CRubyApiFunctions.missing_source(defined, declared))
    write.call(exports, CRubyApiFunctions.exports_source(defined, CRubyApiFunctions.missing(defined, declared), CRubyApiHeaders.digest))
    write.call(symbols, CRubyApiFunctions.symbol_list(File.read(exports), RUBY_PLATFORM.include?('darwin')))
    cc.run(parts[1], missing)
    cc.run(parts[2], exports)
    sh 'ld', '-r', '-o', load_object, *parts
  end
  # A program that has no use for this gem can be linked before that object is made
  write.call(symbols, CRubyApiFunctions.symbol_list('', RUBY_PLATFORM.include?('darwin'))) unless File.exist?(symbols)
  build.linker.flags << (RUBY_PLATFORM.include?('darwin') ? "-Wl,-exported_symbols_list,#{symbols}" : "-Wl,--dynamic-list=#{symbols}")
  build.linker.flags_after_libraries << '-ldl' unless RUBY_PLATFORM.include?('darwin')
end
