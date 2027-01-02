require "rubygems/package"
require_relative "case"

def packed(room, name, files)
  source = File.join(room, "source")
  files.each do |file, text|
    FileUtils.mkdir_p(File.dirname(path = File.join(source, file)))
    File.write(path, text)
  end
  FileUtils.mkdir_p([File.join(room, "given"), File.join(room, "none", Packages::OWN)])
  spec = Gem::Specification.new { |own| own.name, own.version, own.summary, own.authors, own.files, own.extensions = name, "1", "one", ["one"], files.keys, files.keys.grep(/extconf/) }
  Dir.chdir(source) { Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) { Gem::Package.build(spec, true, false, File.join(room, "given", "#{name}-1.gem")) } }
end

def put(room, place)
  script = <<~RUBY
    require #{File.join(__dir__, "case").dump}
    zone = Zone.new(*%w[work output].map { |part| File.join(ARGV[0], ARGV[1], part) })
    zone.enter
    Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) { Packages.new(File.join(ARGV[0], "given"), zone, "gcc", File.join(ARGV[0], "none")).write }
  RUBY
  told, status = Open3.capture2e(RbConfig.ruby, "-e", script, room, place)
  output = File.join(room, place, "output")
  [told.lines.grep_v(/\Aended$/).join, status.exitstatus, Dir.glob("**/*", base: output).select { |file| File.file?(File.join(output, file)) }.to_h { |file| [file, File.binread(File.join(output, file))] }]
end

def on_cruby(room, name)
  home = File.join(room, "cruby")
  system(RbConfig.ruby, "-S", "gem", "install", "--local", "--no-document", "--install-dir", home, File.join(room, "given", "#{name}-1.gem"), out: File::NULL, err: File::NULL, exception: true)
  Dir.glob("**/*", base: home).select { |file| File.file?(File.join(home, file)) }
end

def extconf(name, steps = "")
  <<~RUBY
    require "mkmf"
    #{steps}
    $INSTALLFILES = %w[log o a time out].map { |kind| File.write("data.\#{kind}", "data \#{kind}"); ["data.\#{kind}", "$(sitearchdir)"] } << ["Makefile", "$(sitearchdir)"]
    create_makefile("#{name}/#{name}")
  RUBY
end

Case.plain("what a RubyGem installs is there whatever its name, and what its build leaves is not and is told") do |name|
  Dir.mktmpdir do |room|
    packed(room, name, "lib/#{name}.rb" => "", "ext/#{name}/#{name}.c" => "void Init_#{name}(void) { }\n", "ext/#{name}/extconf.rb" => extconf(name, <<~RUBY))
      File.write("rest.log", Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond))
      File.write("rest.txt", Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond))
      File.write("../../lib/made.log", "made")
    RUBY
    (told, status, first), (again, _, second) = %w[one another].map { |place| put(room, place) }
    kept, wanted = first.keys, on_cruby(room, name)
    wanted, kept = [wanted, kept].map { |files| files.filter_map { |file| file[%r{(?:\A|/)(?:gems/#{name}-1/lib|extensions/[^/]+/[^/]+/#{name}-1)/(.+)}, 1] }.tally }
    Case.expect([0, wanted], [status, kept]) & Case.expect([2, 2, 1], ["#{name}/data.log", "#{name}/data.a", "made.log"].map { |file| kept[file] }) &
      Case.expect([true, true], %w[rest.log rest.txt].map { |file| told.include?("#{name}-1") && told.include?("ext/#{name}/#{file}") && first.keys.grep(/#{file}/).empty? }) &
      Case.expect([first.keys, [], told], [second.keys, first.keys.reject { |file| first[file] == second[file] }, again])
  end
end

Case.plain("a RubyGem that builds where its files lie keeps what it installs, and the rest is told") do |name|
  Dir.mktmpdir do |room|
    packed(room, name, "lib/#{name}.rb" => "", "#{name}.c" => "void Init_#{name}(void) { }\n", "extconf.rb" => extconf(name, "File.write(\"lib/rest.log\", \"rest\")"))
    told, status, made = put(room, "one")
    Case.expect([0, 2, 2, 0, true], [status, made.keys.grep(%r{#{name}/data\.log}).size, made.keys.grep(%r{#{name}/#{name}\.so}).size, made.keys.grep(/rest\.log/).size, told.include?("lib/rest.log")])
  end
end
