require "rubygems/installer"
require "rubygems/package"
require_relative "crew"

class Packages
  HOME = Gem.default_dir.delete_prefix("#{RbConfig::CONFIG.fetch("prefix")}/")

  WASTE = "**/{gem_make.out,mkmf.log,Makefile,*.o,*.a,*.time}"

  def initialize(directory, zone, compiler)
    @directory = directory
    @compiler = compiler
    @zone = zone
    @home = File.join(zone.output, HOME)
    @bin = File.join(zone.output, "bin")
  end

  def write
    FileUtils.mkdir_p([@bin, File.join(@zone.published, "specifications"), File.dirname(@home)])
    own = held
    specs = Dir.glob("*.gem", base: @directory).sort.map { |file| unpack(File.join(@directory, file)) }
    made = Crew.map(specs.select { |spec| spec.extensions.any? }) { |spec| build(spec) }
    FileUtils.cp_r(@zone.published, @home)
    [*own, *specs].each { |spec| spec.executables.sort.each { |name| start(spec, name) } }
    made.each { |place, files| files.each { |file| bring(place, file) } }
  end

  private

  def unpack(file)
    package = Gem::Package.new(file)
    spec = package.spec
    place = File.join(@zone.published, "gems", spec.full_name)
    FileUtils.mkdir_p(place)
    package.extract_files(place)
    File.write(File.join(@zone.published, "specifications", spec.spec_name), spec.to_ruby_for_cache)
    spec
  end

  def held
    place = File.join(@zone.published, Gem.default_specifications_dir.delete_prefix("#{Gem.default_dir}/"))
    FileUtils.mkdir_p([place, File.join(@zone.published, "gems")])
    Dir.glob(File.join(Gem.default_specifications_dir, "*.gemspec")).sort.map do |file|
      FileUtils.cp(file, place)
      spec = Gem::Specification.load(file)
      FileUtils.cp_r(spec.full_gem_path, File.join(@zone.published, "gems")) if File.directory?(spec.full_gem_path)
      spec
    end
  end

  def build(spec)
    home = @zone.built(spec.full_name)
    FileUtils.rm_rf(home)
    FileUtils.mkdir_p([File.join(home, "gems"), File.join(home, "specifications")])
    FileUtils.cp_r(File.join(@zone.published, "gems", spec.full_name), File.join(home, "gems"))
    FileUtils.cp(File.join(@zone.published, "specifications", spec.spec_name), File.join(home, "specifications"))
    before = list(home)
    @zone.rubygem(spec.full_name, @compiler)
    own = Gem::Specification.load(File.join(home, "specifications", spec.spec_name))
    own.base_dir = home
    Gem::Ext::Builder.new(own).build_extensions
    [home, list(home) - before - Dir.glob(WASTE, base: home)]
  end

  def list(home) = Dir.glob("**/*", base: home).select { |file| File.file?(File.join(home, file)) }.sort

  def bring(home, file)
    path = File.join(@home, file.sub(%r{\Aextensions/#{Regexp.escape(Gem::Platform.local.to_s)}/}) { "extensions/#{Gem::Platform.new(RbConfig::CONFIG.fetch("arch") + Library::OTHER)}/" })
    FileUtils.mkdir_p(File.dirname(path))
    FileUtils.cp(File.join(home, file), path)
  end

  def start(spec, name)
    path = File.join(@bin, name)
    File.write(path, Gem::Installer.for_spec(spec, install_dir: @home, bin_dir: @bin, env_shebang: true).app_script_text(name))
    FileUtils.chmod(0o755, path)
  end
end
