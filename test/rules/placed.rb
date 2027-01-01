require_relative "../../lib/generator/cruby"
require_relative "../../lib/generator/zone"
require_relative "case"

Case.plain("the tools of CRuby get its source at a place of the generator, wherever it was given") do |name|
  Dir.mktmpdir do |room|
    given = File.join(room, "the #{name}")
    FileUtils.mkdir_p(given)
    File.write(File.join(given, "configure"), "#!/bin/sh\ncat $0.ac > told\nprintf '%s\\n' 'LIBRUBY_A = one.a' 'one.a:' > Makefile\n")
    File.write(File.join(given, "configure.ac"), name)
    FileUtils.chmod(0o755, File.join(given, "configure"))
    zone = Zone.new(File.join(room, "work"), File.join(room, "output"))
    begin
      Cruby.new(given, zone, File.join(room, "log")).prepare
    rescue SystemExit
      nil
    end
    Case.expect(name, File.read(File.join(zone.cruby, "told")))
  end
end
