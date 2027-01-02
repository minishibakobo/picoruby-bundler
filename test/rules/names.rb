require_relative "case"
require_relative "../inputs"
require_relative "../names/cruby_names"
require_relative "../names/picoruby_source"
require_relative "../names/repository"

CRUBY = CRubyNames.new
PICORUBY = PicoRubySource.load(Inputs.picoruby, "#{Inputs.picoruby}.names-#{RUBY_VERSION}")
SYSTEM = SystemHeaders.new(CRUBY)

def found(text, system) = CScan.new(text, file: "one.c", line: 1, cruby: CRUBY, picoruby: PICORUBY, system: system).findings.map { |one| [one.line, one.rule, one.detail] }

def defined(names) = names.map { |name| "int\n#{name}(int one)\n{\n    return one;\n}\n" }.join

Case.plain("a function of the system may be defined, and one that CRuby or PicoRuby has of its own may not") do |_|
  free, *held = [SYSTEM.names.to_a & PICORUBY.functions.to_a, CRUBY.functions.to_a, PICORUBY.functions.to_a - SYSTEM.names.to_a].map { |names| names.grep(/\A[a-z]\w+\z/).sample(40) }
  Case.expect([[], *held.map(&:sort)], [free, *held].map { |names| found(defined(names), SYSTEM).select { |_, rule, _| rule == "C function defined" }.map(&:last).uniq.sort })
end

Case.plain("nothing of CRuby is taken for a function of the system, wherever its headers lie") do |name|
  Dir.mktmpdir do |room|
    FileUtils.mkdir_p(File.join(room, "other", "deep"))
    File.write(File.join(room, "one.h"), "int #{name}a(int);\nint #{CRUBY.functions.grep(/\Arb_/).first}(int);\nint #{name}d(int);\n")
    File.write(File.join(room, "other", "ruby.h"), "")
    File.write(File.join(room, "other", "deep", "two.h"), "int #{name}b(int);\n")
    File.write(File.join(room, "one.c"), defined(["#{name}a", "#{name}b", "#{name}c", CRUBY.functions.grep(/\Arb_/).first]))
    system("gcc", "-w", "-shared", "-fPIC", "-o", File.join(room, "one.so"), File.join(room, "one.c"), exception: true)
    Case.expect(["#{name}a"], SystemHeaders.new(CRUBY, places: [room], library: File.join(room, "one.so")).names.to_a)
  end & Case.expect([[], []], [SYSTEM.names.select { |one| CRUBY.function?(one) }, SYSTEM.names.grep(/\A(?:rb|ruby|mrb|mrbc)_/)])
end

Case.plain("in the source of CRuby and of PicoRuby all is found as before but the functions of the system") do |_|
  files = [Dir.glob(File.join(Inputs.cruby_source, "*.c")), Dir.glob(File.join(Inputs.picoruby, "mrbgems", "*", "{src,ports}", "**", "*.c"))].flat_map { |list| list.select { |file| File.size(file) < 200_000 }.sample(12) }
  none = Set.new
  lost = files.flat_map do |file|
    text = File.binread(file).force_encoding("UTF-8").scrub
    before, after = found(text, none), found(text, SYSTEM)
    abort("more is found in #{file}") if (after - before).any?
    before - after
  end
  Case.expect([], lost.reject { |_, rule, detail| ["C function defined", "name of C function"].include?(rule) && SYSTEM.include?(detail) })
end
