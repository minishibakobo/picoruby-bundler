require_relative "case"
require_relative "../../lib/generator/core"

Case.same("a Hash gives its key and its value apart to a lambda of two and to a block of C that says so", <<~'RUBY')
  kept = { a: 1, b: 2 }
  take = ->(key, value) { [key, value] }
  p kept.map(&take), kept.find(&->(key, value) { value == 2 })
  p kept.map { |one| one }, kept.map { |key, value| [value, key] }, kept.map { |*all| all }, kept.map(&:first), kept.find { |key, value| value == 2 }
  held = Struct.new(:inner) { include Enumerable; def each(&) = inner.each(&) }.new(kept)
  p kept.each.map(&take), held.map(&take), held.find(&take)
  p((kept.each(&take) rescue $!.class), (kept.flat_map(&take) rescue $!.class))
RUBY

Case.same("what is no Hash gives what it yields", <<~'RUBY')
  take = ->(key, value) { [key, value] }
  p(([[1, 2]].map(&take) rescue $!.class))
  one = Class.new { include Enumerable; def each = yield([1, 2]) }.new
  two = Class.new { include Enumerable; def each = yield(1, 2) }.new
  p two.map(&take), (one.map(&take) rescue $!.class)
RUBY

WRITES = {
  "by adding a bit when it is asked" => ["long flags;", "if (flags & 2) code->flags |= NAME_known;", "!!(flags & 2)"],
  "by setting what was there and a bit" => ["long flags;", "code->flags = code->flags | ((flags & 2) ? NAME_known : 0);", "!!((flags & 2))"],
  "in a field of its own" => ["_Bool NAME_open;", "code->NAME_open = (flags & 2) != 0;", "!!((flags & 2) != 0)"]
}.freeze
READS = {
  "in a condition of its own" => "const struct NAME_code *code = block.code; if (READ) return 1; } default: return min > 1;",
  "in what it gives" => "return (READ) ? 1 : min > 1; } default: return min > 1;",
  "the other way round" => "const struct NAME_code *code = block.code; if (!(READ)) return min > 1; return 1; } default: return min > 1;"
}.freeze

WRITES.to_a.product(READS.to_a).each do |(write, (field, step, condition)), (read, way)|
  Case.plain("a mark that is set #{write} is known to who reads it #{read}") do |name|
    code = way.include?("*code = ") ? "code" : "block.code"
    asked = field.start_with?("_Bool") ? "#{code}->NAME_open" : "#{code}->flags & NAME_known"
    types = "typedef unsigned long VALUE; enum NAME_bits { NAME_known = 64, NAME_other = 128 }; struct NAME_code { #{field} }; struct NAME_block { struct NAME_code *code; int kind; }; enum NAME_kinds { NAME_plain, NAME_bound, NAME_made };"
    kept = Unit.new("#{types} VALUE NAME_near(int); void NAME_raise(void); void NAME_setup(struct NAME_block *, VALUE); int NAME_most(struct NAME_block *, int *); int NAME_kind(struct NAME_block *);
      int NAME_reads(void) { int min, max; VALUE NAME_held = NAME_near(0); struct NAME_block block; if (NAME_held == 0) { NAME_raise(); } NAME_setup(&block, NAME_held); min = NAME_most(&block, &max); switch (NAME_kind(&block)) { case NAME_plain: return 0; case NAME_bound: { VALUE own = NAME_held; if (min != max) return 0; return min > 1; } case NAME_made: { #{way.gsub("READ", asked)} } }".gsub("NAME", name))
    asks = "struct NAME_asked { VALUE own; int count; }; struct NAME_code *NAME_new(VALUE); VALUE NAME_go(VALUE (*)(VALUE), VALUE, struct NAME_code *); VALUE NAME_call(VALUE);"
    machine = Unit.new("#{types} #{asks}
      VALUE NAME_like(VALUE own, int count, VALUE data) { struct NAME_asked asked; asked.own = own; asked.count = count; return NAME_go(NAME_call, (VALUE)&asked, NAME_new(data)); }
      VALUE NAME_marks(VALUE own, int count, VALUE data, long flags) { struct NAME_asked asked; asked.own = own; asked.count = count; struct NAME_code *code = NAME_new(data); #{step} return NAME_go(NAME_call, (VALUE)&asked, code); }".gsub("NAME", name))
    marks = Marks.new([kept], [machine]) { true }
    world = World.new([kept], [machine], Dir.tmpdir, marks)
    piece = machine.functions.find { |one| one.name.end_with?("_marks") }
    world.send(:passed, piece, { "#{name}_like" => true }) { false }
    reader = Answer.plain(marks.read(kept.functions.last.name, "#{name}_held").to_s)
    Case.expect([true, true, false], [piece.text.delete(" ").include?("root_marked(2*#{condition})".delete(" ")) && piece.text.include?("return #{name}_like(own, count, data)"), reader.match?(/root_marks \( #{name}_held \) & 2\b/), reader.match?(/-> |\bcode\b/)]) || puts(piece.text[/\{.*/m], reader)
  end
end

Case.plain("a function that sets a mark that nobody reads stays away") do |name|
  types = "typedef unsigned long VALUE; struct NAME_code { long flags; }; struct NAME_asked { VALUE own; }; struct NAME_code *NAME_new(VALUE); VALUE NAME_go(VALUE, struct NAME_code *);"
  machine = Unit.new("#{types} VALUE NAME_like(VALUE own, VALUE data) { struct NAME_asked asked; asked.own = own; return NAME_go((VALUE)&asked, NAME_new(data)); }
    VALUE NAME_marks(VALUE own, VALUE data, long flags) { struct NAME_asked asked; asked.own = own; struct NAME_code *code = NAME_new(data); if (flags & 2) code->flags |= 64; return NAME_go((VALUE)&asked, code); }".gsub("NAME", name))
  world = World.new([], [machine], Dir.tmpdir, Marks.new([], [machine]) { true })
  piece = machine.functions.last
  before = piece.text
  world.send(:passed, piece, { "#{name}_like" => true }) { false }
  Case.expect(before, piece.text)
end
