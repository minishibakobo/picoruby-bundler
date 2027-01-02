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

Case.plain("asking what CRuby would do to build itself makes nothing anew") do |name|
  Dir.mktmpdir do |room|
    given = File.join(room, name)
    FileUtils.mkdir_p(given)
    File.write(File.join(given, "configure"), "#!/bin/sh\nprintf '%s\\n' 'LIBRUBY_A = one.a' 'one.a: one.o' '\tar r one.a one.o' 'one.o:' '\tgcc -c #{name}.c -o one.o' 'Makefile: config.status' '\ttouch remade' 'config.status:' '\ttouch again' > Makefile\nsleep 0.02\ntouch config.status\n")
    FileUtils.chmod(0o755, File.join(given, "configure"))
    zone = Zone.new(File.join(room, "work"), File.join(room, "output"))
    FileUtils.mkdir_p(zone.cruby)
    cruby = Cruby.new(given, zone, File.join(room, "log"))
    system(File.join(given, "configure"), chdir: zone.cruby)
    Case.expect([true, []], [cruby.send(:plan).join.include?("#{name}.c"), Dir.children(zone.cruby) & %w[remade again]])
  end
end

Case.plain("what holds the clock is made once, and again when what it is made from is another") do |name|
  Dir.mktmpdir do |room|
    zone = Zone.new(File.join(room, name), File.join(room, "output"))
    FileUtils.mkdir_p([zone.work, File.join(room, "tools")])
    made = lambda do |path|
      old = ENV.to_h
      ENV.update(path)
      sleep 0.02
      File.stat(zone.clock).then { |file| [file.ino, file.mtime] }
    ensure
      ENV.replace(old)
    end
    first, second = made.({}), made.({})
    File.write(File.join(room, "tools", "gcc"), "#!/bin/sh\n[ \"$1\" = -v ] && echo #{name}\nexec #{ENV.fetch("PATH").split(":").map { |place| File.join(place, "gcc") }.find { |file| File.executable?(file) }} \"$@\"\n")
    FileUtils.chmod(0o755, File.join(room, "tools", "gcc"))
    other = { "PATH" => "#{File.join(room, "tools")}:#{ENV.fetch("PATH")}" }
    third, fourth = made.(other), made.(other)
    FileUtils.rm(File.join(zone.work, "clock.so"))
    Case.expect([true, false, true, true], [first == second, second == third, third == fourth, made.(other) && File.size?(File.join(zone.work, "clock.so")).to_i.positive?])
  end
end
