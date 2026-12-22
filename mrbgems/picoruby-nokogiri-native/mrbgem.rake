require 'digest'
require 'etc'
require 'fileutils'

MRuby::Gem::Specification.new('picoruby-nokogiri-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'NokogiriNative, the C extension of the nokogiri gem with its libxml2, libxslt and gumbo on mruby'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '1.19.7'
  digest = 'abe94507c54cb18f872777b16bdca4aad32b1abdc4c52fe843f1c80fbdf992b8'
  libraries = [
    ['libxml2', '2.13.9', 'libxml2.la', %w[--without-python --without-readline --with-c14n --with-debug --with-threads --with-http --without-zlib --without-lzma]],
    ['libxslt', '1.1.43', 'all', %w[--without-python --without-crypto --with-debug]]
  ]
  sources = "#{build_dir}/nokogiri-#{version}"

  run = lambda do |*command, chdir:|
    log = "#{build_dir}/libraries.log"
    system(*command, chdir: chdir, out: [log, 'a'], err: [log, 'a']) || abort("picoruby-nokogiri-native: #{command.first(3).join(' ')} failed in #{chdir}, see #{log}")
  end

  unless File.directory?(sources)
    FileUtils.mkdir_p(build_dir)
    archive = "#{sources}.gem"
    gem_command = [RbConfig.ruby, '-S', 'gem']
    run.call(*gem_command, 'fetch', 'nokogiri', '--version', version, '--platform', 'ruby', chdir: build_dir)
    abort "picoruby-nokogiri-native: #{archive} is not the nokogiri #{version} this gem is written for" unless Digest::SHA256.file(archive).hexdigest == digest
    run.call(*gem_command, 'unpack', archive, chdir: build_dir)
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

  api = "#{File.expand_path('../picoruby-cruby-api', __dir__)}/include"
  cc.include_paths << api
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

  headers = Dir.glob("#{api}/**/*.h")
  Dir.glob("#{sources}/{ext/nokogiri,gumbo-parser/src}/*.c").sort.each do |source|
    object = objfile(source.sub(sources, "#{build_dir}/nokogiri").sub(/\.c\z/, ''))
    file object => [source, *headers] do |t|
      cc.run t.name, source
    end
    objs << object
  end
end
