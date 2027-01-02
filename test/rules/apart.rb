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

Case.plain("a function that marks a block is made from its like when who reads the mark is known, and stays away when nobody reads it") do |name|
  kept = Unit.new(<<~C)
    typedef unsigned long VALUE;
    struct #{name}_code { long flags; };
    struct #{name}_block { struct #{name}_code *code; int kind; };
    static int #{name}_reads(void) { int min, max; VALUE #{name}_held = #{name}_near(0); struct #{name}_block block; if (#{name}_held == 0) { #{name}_raise(); } #{name}_setup(&block, #{name}_held); min = #{name}_most(&block, &max); switch (#{name}_kind(&block)) { case one: return 0; case two: { VALUE own = #{name}_held; if (min != max) return 0; return min > 1; } case three: { const struct #{name}_code *code = block.code; if (code->flags & #{name}_known) return 1; } default: return min > 1; } }
  C
  records = %w[known other].to_h do |bit|
    [bit, "typedef unsigned long VALUE; struct #{name}_asked { VALUE own; int count; }; VALUE #{name}_#{bit}_marks(VALUE own, int count, VALUE data, long flags) { struct #{name}_asked asked; asked.own = own; asked.count = count; struct #{name}_code *code = #{name}_new(data); if (flags & 2) code->flags |= #{name}_#{bit}; return #{name}_go(#{name}_call, (VALUE)&asked, code); }"]
  end
  like = "typedef unsigned long VALUE; struct #{name}_asked { VALUE own; int count; }; VALUE #{name}_like(VALUE own, int count, VALUE data) { struct #{name}_asked asked; asked.own = own; asked.count = count; return #{name}_go(#{name}_call, (VALUE)&asked, #{name}_new(data)); }"
  told = records.to_h do |bit, text|
    machine = Unit.new("#{like}\n#{text}")
    world = World.new([kept], [machine], Dir.tmpdir)
    piece = machine.functions.find { |one| one.name.end_with?("_marks") }
    world.send(:passed, piece, { "#{name}_like" => true }) { false }
    [bit, piece.text.include?("root_marked(!!( flags & 2 )); return #{name}_like(own, count, data)")]
  end
  Case.expect({ "known" => true, "other" => false }, told)
end
