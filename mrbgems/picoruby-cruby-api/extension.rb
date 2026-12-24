require 'digest'
require 'fileutils'
require 'open-uri'

module CRubyExtension
  API = "#{__dir__}/include"
  DOWNLOADS = File.join(ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache"), "picoruby-bundler")

  def self.unpack(spec, name, version, digest)
    sources = "#{spec.build_dir}/#{name}-#{version}"
    return sources if File.directory?(sources)
    gem_command = [RbConfig.ruby, '-S', 'gem']
    archive = fetch(spec, "#{name}-#{version}.gem", digest) do
      system(*gem_command, 'fetch', name, '--version', version, '--platform', 'ruby', chdir: DOWNLOADS, out: File::NULL) or abort "#{spec.name}: cannot fetch #{name} #{version}"
    end
    system(*gem_command, 'unpack', archive, chdir: spec.build_dir, out: File::NULL) or abort "#{spec.name}: cannot unpack #{archive}"
    sources
  end

  def self.download(spec, url, digest)
    sources = "#{spec.build_dir}/#{File.basename(url, '.tar.gz')}"
    return sources if File.directory?(sources)
    archive = fetch(spec, File.basename(url), digest) { |path| File.binwrite(path, URI.open(url, 'rb', &:read)) }
    system('tar', 'xzf', archive, chdir: spec.build_dir) or abort "#{spec.name}: cannot unpack #{archive}"
    sources
  end

  def self.fetch(spec, file, digest)
    FileUtils.mkdir_p([DOWNLOADS, spec.build_dir])
    archive = "#{DOWNLOADS}/#{file}"
    yield archive unless File.file?(archive)
    return archive if Digest::SHA256.file(archive).hexdigest == digest
    FileUtils.rm_f(archive)
    abort "#{spec.name}: #{archive} is not the file this gem is written for"
  end

  def self.compile(spec, sources, pattern, flags: [], directory: sources[/\A.+(?=-)/])
    spec.cc.include_paths << API
    headers = Dir.glob("#{API}/**/*.h")
    Dir.glob("#{sources}/#{pattern}").sort.each do |source|
      object = spec.objfile(source.sub(sources, directory).sub(/\.c\z/, ''))
      Rake::FileTask.define_task(object => [source, *headers, MRuby::Build.mruby_config_path]) { spec.cc.run(object, source, [], [], flags) }
      spec.objs << object
    end
  end
end
