require "rubygems/installer"
require "rubygems/package"

class Packages
  HOME = Gem.default_dir.delete_prefix("#{RbConfig::CONFIG.fetch("prefix")}/")

  def initialize(directory, output)
    @directory = directory
    @home = File.join(output, HOME)
    @bin = File.join(output, "bin")
  end

  def write
    FileUtils.mkdir_p([@bin, File.join(@home, "specifications")])
    Dir.glob("*.gem", base: @directory).sort.each { |file| unpack(File.join(@directory, file)) }
  end

  private

  def unpack(file)
    package = Gem::Package.new(file)
    spec = package.spec
    place = File.join(@home, "gems", spec.full_name)
    FileUtils.mkdir_p(place)
    package.extract_files(place)
    File.write(File.join(@home, "specifications", spec.spec_name), spec.to_ruby_for_cache)
    mark(spec) if spec.extensions.any?
    spec.executables.sort.each { |name| start(spec, name) }
  end

  def mark(spec)
    file = File.join(@home, "extensions", Gem::Platform.local.to_s, Gem.extension_api_version, spec.full_name, File.basename(spec.gem_build_complete_path))
    FileUtils.mkdir_p(File.dirname(file))
    FileUtils.touch(file)
  end

  def start(spec, name)
    path = File.join(@bin, name)
    File.write(path, Gem::Installer.for_spec(spec, install_dir: @home, bin_dir: @bin, env_shebang: true).app_script_text(name))
    FileUtils.chmod(0o755, path)
  end
end
