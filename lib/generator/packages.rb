require "rubygems/installer"
require "rubygems/package"

class Packages
  HOME = Gem.default_dir.delete_prefix("#{RbConfig::CONFIG.fetch("prefix")}/")

  def initialize(directory, output, compiler)
    @directory = directory
    @compiler = compiler
    @home = File.join(output, HOME)
    @bin = File.join(output, "bin")
  end

  def write
    FileUtils.mkdir_p([@bin, File.join(@home, "specifications")])
    specs = Dir.glob("*.gem", base: @directory).sort.map { |file| unpack(File.join(@directory, file)) }
    specs.select { |spec| spec.extensions.any? }.each { |spec| build(spec) }
  end

  private

  def unpack(file)
    package = Gem::Package.new(file)
    spec = package.spec
    place = File.join(@home, "gems", spec.full_name)
    FileUtils.mkdir_p(place)
    package.extract_files(place)
    File.write(File.join(@home, "specifications", spec.spec_name), spec.to_ruby_for_cache)
    spec.executables.sort.each { |name| start(spec, name) }
    spec
  end

  def build(spec)
    spec = Gem::Specification.load(File.join(@home, "specifications", spec.spec_name))
    spec.base_dir = @home
    held = ENV.to_h
    ENV.update("MAKE" => "make CC=#{@compiler}", "GEM_HOME" => @home, "GEM_PATH" => @home, "SOURCE_DATE_EPOCH" => "0")
    Gem::Ext::Builder.new(spec).build_extensions
    [spec.extension_dir, spec.full_gem_path].each do |place|
      Dir.glob("**/*#{Library::NATIVE}", base: place).sort.each { |file| Library.lead(File.join(place, file)) }
      Dir.glob("**/{gem_make.out,mkmf.log,Makefile,*.o}", base: place).sort.each { |file| FileUtils.rm(File.join(place, file)) }
    end
  ensure
    ENV.replace(held)
  end

  def start(spec, name)
    path = File.join(@bin, name)
    File.write(path, Gem::Installer.for_spec(spec, install_dir: @home, bin_dir: @bin, env_shebang: true).app_script_text(name))
    FileUtils.chmod(0o755, path)
  end
end
