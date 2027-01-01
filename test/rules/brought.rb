require_relative "../../lib/generator/library"
require_relative "../../lib/generator/packages"
require_relative "../../lib/generator/zone"
require_relative "case"

Case.plain("what was installed beside the CRuby at hand stays out, and the programs of its own RubyGems come along") do |name|
  Dir.mktmpdir do |room|
    home = File.join(room, "home")
    place = File.join(home, "gems", "#{name}-1")
    given = File.join(home, Packages::OWN)
    FileUtils.mkdir_p([given, File.join(place, "lib"), File.join(place, "run"), File.join(room, "none")])
    File.write(File.join(place, "run", name), "puts 1\n")
    File.write(File.join(place, "lib", "#{name}#{Library::NATIVE}"), "built for CRuby")
    File.write(File.join(given, "#{name}-1.gemspec"), <<~RUBY)
      Gem::Specification.new { |own| own.name, own.version, own.summary, own.authors, own.bindir, own.executables = #{name.dump}, "1", "one", ["one"], "run", [#{name.dump}] }
    RUBY
    zone = Zone.new(File.join(room, "work"), File.join(room, "output"))
    Packages.new(File.join(room, "none"), zone, "cc", home).write
    made = File.join(zone.output, Packages::HOME, "gems")
    Case.expect(["#{name}-1/run/#{name}"], Dir.glob("**/*", base: made).select { |file| File.file?(File.join(made, file)) }) &
      Case.expect(true, File.file?(File.join(zone.output, "bin", name)))
  end
end
