require 'etc'
require 'fileutils'
require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-nokogiri-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'NokogiriNative, the C extension of the nokogiri gem with its libxml2, libxslt and gumbo on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '1.19.7'
  libraries = [
    ['libxml2', '2.13.9', 'libxml2.la', %w[--without-python --without-readline --with-c14n --with-debug --with-threads --with-http --without-zlib --without-lzma]],
    ['libxslt', '1.1.43', 'all', %w[--without-python --without-crypto --with-debug]]
  ]
  sources = CRubyExtension.unpack(spec, 'nokogiri', version, 'abe94507c54cb18f872777b16bdca4aad32b1abdc4c52fe843f1c80fbdf992b8')

  run = lambda do |*command, chdir:|
    log = "#{build_dir}/libraries.log"
    system(*command, chdir: chdir, out: [log, 'a'], err: [log, 'a']) || abort("picoruby-nokogiri-native: #{command.first(3).join(' ')} failed in #{chdir}, see #{log}")
  end

  patches = libraries.to_h { |name, *| [name, Dir.glob("#{sources}/patches/#{name}/*.patch").sort] }
  libraries.each do |name, library_version, target, options|
    source = "#{build_dir}/#{name}-#{library_version}"
    built = "#{source}/built"
    next if File.file?(built)
    FileUtils.rm_rf(source)
    run.call('tar', 'xf', "#{sources}/ports/archives/#{name}-#{library_version}.tar.xz", chdir: build_dir)
    patches[name].each { |patch| run.call('patch', '-p1', '-i', patch, chdir: source) }
    options += ["--with-libxml-src=#{build_dir}/libxml2-2.13.9"] if name == 'libxslt'
    run.call('./configure', '--disable-dependency-tracking', '--enable-static', '--disable-shared', '--with-pic', *options, 'CFLAGS=-O2', chdir: source)
    directories = name == 'libxslt' ? %w[libxslt libexslt] : ['.']
    directories.each { |directory| run.call('make', "-j#{Etc.nprocessors}", target, chdir: "#{source}/#{directory}") }
    FileUtils.touch(built)
  end

  cc.include_paths << "#{sources}/ext/nokogiri"
  cc.include_paths << "#{sources}/gumbo-parser/src"
  cc.include_paths << "#{build_dir}/libxml2-2.13.9/include"
  cc.include_paths << "#{build_dir}/libxslt-1.1.43"
  cc.defines << %(NOKOGIRI_NATIVE_VERSION=\\"#{version}\\")
  cc.defines << 'NOKOGIRI_PACKAGED_LIBRARIES'
  cc.defines << 'LIBXML_STATIC' << 'LIBXSLT_STATIC' << 'LIBEXSLT_STATIC'
  cc.defines << 'HAVE_XMLCTXTSETOPTIONS' << 'HAVE_XMLSWITCHENCODINGNAME' << 'HAVE_XMLADDIDSAFE'
  patches.each { |name, files| cc.defines << %(NOKOGIRI_#{name.upcase}_PATCHES="\\"#{files.map { |file| File.basename(file) }.join(' ')}\\"") }

  build.linker.flags_after_libraries << "#{build_dir}/libxslt-1.1.43/libexslt/.libs/libexslt.a"
  build.linker.flags_after_libraries << "#{build_dir}/libxslt-1.1.43/libxslt/.libs/libxslt.a"
  build.linker.flags_after_libraries << "#{build_dir}/libxml2-2.13.9/.libs/libxml2.a"
  build.linker.flags_after_libraries << '-lm'
  build.linker.flags_after_libraries << '-liconv' if RUBY_PLATFORM.include?('darwin')

  CRubyExtension.compile(spec, sources, '{ext/nokogiri,gumbo-parser/src}/*.c')
end
