require_relative "../../lib/generator/core"
require_relative "case"

Case.plain("what gives a part of the VM counts as able to give none only when who asks it looks whether there is one") do |name|
  unit = Unit.new(<<~C)
    struct #{name}_part { int in; };
    const struct #{name}_part *#{name}_perhaps(unsigned long own);
    const struct #{name}_part *#{name}_later(unsigned long own);
    struct #{name}_part *#{name}_always(unsigned long own);
    struct #{name}_part *#{name}_other(unsigned long own);
    static int #{name}_one(unsigned long own) { const struct #{name}_part *part = #{name}_perhaps(own); if (!part) return 0; return part->in; }
    static int #{name}_two(unsigned long own) { const struct #{name}_part *part; part = #{name}_later(own); return own && part ? part->in : 0; }
    static int #{name}_three(unsigned long own) { struct #{name}_part *part = #{name}_always(own), *more = #{name}_other(own); if (own) return more->in; return part->in; }
  C
  unit.functions.each { |piece| unit.segment(piece) }
  Case.expect(["#{name}_perhaps", "#{name}_later"], Missed.new(unit, %W[#{name}_perhaps #{name}_later #{name}_always]).names)
end
