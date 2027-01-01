require "digest"
require "json"
require "rubygems/installer"
require "rubygems/package"
require_relative "crew"
require_relative "made"
require_relative "room"

class Packages
  HOME = Gem.default_dir.delete_prefix("#{RbConfig::CONFIG.fetch("prefix")}/")

  OWN = Gem.default_specifications_dir.delete_prefix("#{Gem.default_dir}/")

  WASTE = "**/{gem_make.out,*.log,Makefile,*.o,*.a,*.time}"

  def initialize(directory, zone, compiler, given = Gem.default_dir)
    @given = given
    @directory = directory
    @compiler = compiler
    @zone = zone
    @home = File.join(zone.output, HOME)
    @bin = File.join(zone.output, "bin")
  end

  def unpack_all
    FileUtils.mkdir_p(File.join(@zone.published, "specifications"))
    @own = held
    @specs = Dir.glob("*.gem", base: @directory).sort.to_h { |file| [unpack(File.join(@directory, file)), Digest::SHA256.file(File.join(@directory, file)).hexdigest] }
    self
  end

  def write
    unpack_all unless @specs
    FileUtils.mkdir_p([@bin, File.dirname(@home)])
    made = Crew.map(@specs.keys.select { |spec| spec.extensions.any? }) { |spec| built(spec) }
    FileUtils.cp_r(@zone.published, @home)
    [*@own, *@specs.keys].each { |spec| spec.executables.sort.each { |name| start(spec, name) } }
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
    place = File.join(@zone.published, OWN)
    FileUtils.mkdir_p([place, File.join(@zone.published, "gems")])
    Dir.glob(File.join(@given, OWN, "*.gemspec")).sort.map do |file|
      FileUtils.cp(file, place)
      spec = Gem::Specification.load(file)
      spec.executables.sort.each { |name| carry(spec, File.join(spec.bindir, name)) }
      spec
    end
  end

  def carry(spec, file)
    to = File.join(@zone.published, "gems", spec.full_name, file)
    FileUtils.mkdir_p(File.dirname(to))
    FileUtils.cp(File.join(@given, "gems", spec.full_name, file), to)
  end

  def built(spec)
    home, told = @zone.built(spec.full_name), "#{@zone.built(spec.full_name)}.json"
    key = Digest::SHA256.hexdigest([Made.here, Pin::REVISION, Made.tools, *needed(spec).map { |one| @specs[one] }.compact.sort].join("\n"))
    kept = File.file?(told) ? JSON.parse(File.read(told)) : {}
    return [home, kept["files"]] if kept["key"] == key && File.directory?(home)

    FileUtils.rm_f(told)
    build(spec, key).tap { |_, files| File.write(told, JSON.generate(key: key, files: files)) }
  end

  def needed(spec, found = [])
    return found if spec.nil? || found.include?(spec)

    spec.runtime_dependencies.reduce(found << spec) { |list, one| @specs.keys.select { |other| one.matches_spec?(other) }.reduce(list) { |more, other| needed(other, more) } }
  end

  def build(spec, key)
    home = @zone.built(spec.full_name)
    FileUtils.rm_rf(home)
    Room.hold(key) do |room|
      FileUtils.mkdir_p([File.join(room, "gems"), File.join(room, "specifications")])
      FileUtils.cp_r(File.join(@zone.published, "gems", spec.full_name), File.join(room, "gems"))
      FileUtils.cp(File.join(@zone.published, "specifications", spec.spec_name), File.join(room, "specifications"))
      before = list(room)
      @zone.rubygem(room, @compiler)
      own = Gem::Specification.load(File.join(room, "specifications", spec.spec_name))
      own.base_dir = room
      Gem::Ext::Builder.new(own).build_extensions
      FileUtils.mkdir_p(File.dirname(home))
      FileUtils.cp_r(room, home, preserve: true)
      made = list(home) - before - Dir.glob(WASTE, base: home)
      Room.leave(room, made.map { |file| File.join(home, file) })
      [home, made]
    end
  end

  def list(home) = Dir.glob("**/*", base: home).select { |file| File.file?(File.join(home, file)) }.sort

  def bring(home, file)
    path = File.join(@home, file.sub(%r{\Aextensions/#{Regexp.escape(Gem::Platform.local.to_s)}/}) { "extensions/#{Gem::Platform.new(RbConfig::CONFIG.fetch("arch") + Library::OTHER)}/" })
    FileUtils.mkdir_p(File.dirname(path))
    FileUtils.cp(File.join(home, file), path, preserve: true)
  end

  def start(spec, name)
    path = File.join(@bin, name)
    File.write(path, Gem::Installer.for_spec(spec, install_dir: @home, bin_dir: @bin, env_shebang: true).app_script_text(name))
    FileUtils.chmod(0o755, path)
  end
end
