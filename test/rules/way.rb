require "bundler"
require_relative "../../lib/bundler_picoruby"
require_relative "case"

def app(name)
  Dir.mktmpdir do |room|
    place = File.join(room, name)
    FileUtils.mkdir_p(place)
    yield BundlerPicoRuby.new(File.join(place, "Gemfile"), File.join(place, "Gemfile.lock")), File.join(place, ".bundle", "picoruby", "outputs")
  end
end

Case.plain("a place with a blank in its name is refused with that place, before anything is made") do |name|
  app("the #{name}") do |entry, outputs|
    told = begin
      entry.make
    rescue BundlerPicoRuby::Failure => error
      error.message
    end
    Case.expect([true, false], [told.to_s.include?("the #{name}"), File.exist?(outputs)])
  end
end

Case.plain("an output that a process runs on stays when another is made, and goes when nothing runs on it") do |name|
  app(name) do |entry, outputs|
    %w[old new].each { |key| FileUtils.mkdir_p(File.join(outputs, key)) }
    entry.send(:hold, "old")
    runner = Process.spawn("sleep", "60", close_others: false)
    ObjectSpace.each_object(File) { |file| file.close if !file.closed? && file.path == File.join(outputs, "old.used") }
    entry.send(:clean, "new")
    during = Dir.children(outputs).sort
    Process.kill("KILL", runner)
    Process.wait(runner)
    entry.send(:clean, "new")
    Case.expect([%w[new old old.used], %w[new]], [during, Dir.children(outputs).sort])
  end
end

Case.plain("a RubyGem of a group that is left out is not made, and what the others need is") do |name|
  Dir.mktmpdir do |room|
    File.write(File.join(room, "Gemfile"), "source \"https://rubygems.org\"\ngem \"#{name}a\"\ngroup(:late) { gem \"#{name}c\" }\n")
    File.write(File.join(room, "Gemfile.lock"), "GEM\n  remote: https://rubygems.org/\n  specs:\n    #{name}a (1)\n      #{name}b\n    #{name}b (1)\n    #{name}c (1)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  #{name}a\n  #{name}c\n")
    script = "require \"bundler\"; require ARGV[0]; entry = BundlerPicoRuby.new(Bundler.default_gemfile, Bundler.default_lockfile); entry.send(:locked); puts entry.send(:wanted).map(&:name).sort"
    asked = ->(more) { Open3.capture2e({ "BUNDLE_GEMFILE" => File.join(room, "Gemfile") }.merge(more), RbConfig.ruby, "-e", script, File.expand_path("../../lib/bundler_picoruby", __dir__)).first.split }
    Case.expect([%W[#{name}a #{name}b #{name}c], %W[#{name}a #{name}b]], [asked.({}), asked.({ "BUNDLE_WITHOUT" => "late" })])
  end
end

Case.plain("a lock that says no checksum of a RubyGem, as Bundler writes for one that was installed from a file, is one that PicoRuby starts with") do |name|
  Dir.mktmpdir do |room|
    gemfile, lockfile = %w[Gemfile Gemfile.lock].map { |file| File.join(room, file) }
    File.write(gemfile, "source \"https://rubygems.org\"\ngem \"#{name}\"\n")
    File.write(lockfile, "GEM\n  remote: https://rubygems.org/\n  specs:\n    #{name} (1)\n\nPLATFORMS\n  #{Gem::Platform.local}\n  ruby\n\nDEPENDENCIES\n  #{name}\n\nCHECKSUMS\n  #{name} (1)\n\nBUNDLED WITH\n  #{Bundler::VERSION}\n")
    asked = lambda do |more, *words|
      text, status = Open3.capture2e({ "BUNDLE_GEMFILE" => gemfile }.merge(more), RbConfig.ruby, "-rbundler", *words)
      status.success? ? text : text.lines.first.to_s
    end
    own = asked.({}, "-e", "require ARGV[0]; entry = BundlerPicoRuby.new(Bundler.default_gemfile, Bundler.default_lockfile); entry.send(:locked); print File.join(entry.send(:own, entry.send(:lock_digest)), \"Gemfile.lock\")", File.expand_path("../../lib/bundler_picoruby", __dir__))
    Case.expect("#{name} 1\n", asked.(BundlerPicoRuby::OURS.merge("BUNDLE_LOCKFILE" => own), "-e", "Bundler.definition.tap(&:ensure_equivalent_gemfile_and_lockfile).locked_gems.specs.each { |spec| puts [spec.name, spec.version].join(\" \") }"))
  end
end
