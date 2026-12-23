require 'digest'
require 'fileutils'
require 'open-uri'

module CRubyExtension
  API = "#{__dir__}/include"

  def self.unpack(spec, name, version, digest)
    sources = "#{spec.build_dir}/#{name}-#{version}"
    return sources if File.directory?(sources)
    FileUtils.mkdir_p(spec.build_dir)
    archive = "#{sources}.gem"
    gem_command = [RbConfig.ruby, '-S', 'gem']
    system(*gem_command, 'fetch', name, '--version', version, '--platform', 'ruby', chdir: spec.build_dir, out: File::NULL) or abort "#{spec.name}: cannot fetch #{name} #{version}"
    abort "#{spec.name}: #{archive} is not the #{name} #{version} this gem is written for" unless Digest::SHA256.file(archive).hexdigest == digest
    system(*gem_command, 'unpack', archive, chdir: spec.build_dir, out: File::NULL) or abort "#{spec.name}: cannot unpack #{archive}"
    sources
  end

  def self.download(spec, url, digest)
    archive = "#{spec.build_dir}/#{File.basename(url)}"
    sources = archive.delete_suffix('.tar.gz')
    return sources if File.directory?(sources)
    FileUtils.mkdir_p(spec.build_dir)
    File.binwrite(archive, URI.open(url, 'rb', &:read))
    abort "#{spec.name}: #{archive} is not the file this gem is written for" unless Digest::SHA256.file(archive).hexdigest == digest
    system('tar', 'xzf', archive, chdir: spec.build_dir) or abort "#{spec.name}: cannot unpack #{archive}"
    sources
  end

  def self.compile(spec, sources, pattern, flags: [], directory: sources[/\A.+(?=-)/])
    spec.cc.include_paths << API
    headers = Dir.glob("#{API}/**/*.h")
    Dir.glob("#{sources}/#{pattern}").sort.each do |source|
      object = spec.objfile(source.sub(sources, directory).sub(/\.c\z/, ''))
      Rake::FileTask.define_task(object => [source, *headers]) { spec.cc.run(object, source, [], [], flags) }
      spec.objs << object
    end
  end
end
