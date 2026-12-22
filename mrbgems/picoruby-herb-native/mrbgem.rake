require 'digest'
require 'fileutils'

MRuby::Gem::Specification.new('picoruby-herb-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'HerbNative, the C extension of the herb gem on mruby'

  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)

  version = '0.11.3'
  digest = '9a7e18732354a44fb40e009522243fb24b882346f184c9df411a56cc44e91cd1'
  sources = "#{build_dir}/herb-#{version}"

  unless File.directory?(sources)
    FileUtils.mkdir_p(build_dir)
    archive = "#{sources}.gem"
    gem_command = [RbConfig.ruby, '-S', 'gem']
    system(*gem_command, 'fetch', 'herb', '--version', version, '--platform', 'ruby', chdir: build_dir, out: File::NULL) || abort("picoruby-herb-native: cannot fetch herb #{version}")
    abort "picoruby-herb-native: #{archive} is not the herb #{version} this gem is written for" unless Digest::SHA256.file(archive).hexdigest == digest
    system(*gem_command, 'unpack', archive, chdir: build_dir, out: File::NULL) || abort("picoruby-herb-native: cannot unpack #{archive}")
  end

  compiler = build.gems['mruby-compiler']
  api = "#{File.expand_path('../picoruby-cruby-api', __dir__)}/include"
  cc.include_paths << api
  cc.include_paths << "#{build.build_root}/prism/include"
  cc.include_paths << "#{compiler.dir}/vendor/prism/include"
  cc.include_paths << "#{sources}/src/include"
  cc.defines << 'HERB_EXCLUDE_PRETTYPRINT'
  cc.defines << %(HERB_NATIVE_VERSION=\\"#{version}\\")

  headers = Dir.glob("#{api}/**/*.h")
  Dir.glob("#{sources}/{ext/herb,src}/**/*.c").sort.each do |source|
    object = objfile(source.sub(sources, "#{build_dir}/herb").sub(/\.c\z/, ''))
    file object => [source, *headers] do |t|
      cc.run t.name, source
    end
    objs << object
  end
end
