require_relative "../../lib/generator/core"
require_relative "../../lib/generator/through"
require_relative "../../lib/generator/settled"
require_relative "case"

def ways(name, body, more = "")
  unit = Unit.new(<<~C)
    typedef unsigned long VALUE;
    typedef unsigned long ID;
    struct #{name}_box { VALUE in; VALUE *at; };
    enum { #{name}_NONE = 4 };
    ID #{name}_word(VALUE);
    VALUE #{name}_path(VALUE);
    void #{name}_put(VALUE own, ID word, VALUE held);
    VALUE #{name}_get(VALUE own, ID word);
    VALUE #{name}_gives(VALUE own, ID word, VALUE held);
    void #{name}_long(VALUE own, ID word, long count);
    long #{name}_size(VALUE own, ID word, VALUE held);
    int #{name}_count(VALUE);
    static void #{name}_other(void) { #{more} }
    static VALUE #{name}_method(VALUE self, VALUE word, VALUE held)
    #{body}
  C
  Through.new(unit, ["#{name}_method"]).ways.map(&:to_a)
end

Case.plain("a method that only turns its values and hands them on tells what the function does") do |name|
  wanted = [["#{name}_method", "#{name}_put", %w[VALUE ID VALUE], "void", ["#{name}_path"]]]
  Case.expect(wanted, ways(name, "{ ID id = #{name}_word(word); held = #{name}_path(held); #{name}_put(self, id, held); return (VALUE)#{name}_NONE; }")) &
    Case.expect(wanted, ways(name, "{ ID id; VALUE text; id = #{name}_word(word); (*({ VALUE *at = &held; at; })) = #{name}_path(held); text = held; #{name}_put(self, id, text); return ((VALUE)#{name}_NONE); }")) &
    Case.expect(wanted, ways(name, "{\n#{name}_put(self,\n#{name}_word(word), #{name}_path(held));\nreturn #{name}_NONE;\n}"))
end

Case.plain("a method that does more or hands on less tells nothing of the function") do |name|
  [
    "{ #{name}_put(self, #{name}_word(word), held); return held; }",
    "{ #{name}_put(held, #{name}_word(word), self); return #{name}_NONE; }",
    "{ #{name}_put(#{name}_path(self), #{name}_word(word), held); return #{name}_NONE; }",
    "{ #{name}_other(); #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ if (held) #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ #{name}_put(self, #{name}_word(word), held + 1); return #{name}_NONE; }",
    "{ ((struct #{name}_box *)held)->in = held; #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ *(VALUE *)held = held; #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ *((struct #{name}_box *)&held)->at = held; #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ #{name}_gives(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ #{name}_long(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ return (VALUE)#{name}_size(self, #{name}_word(word), held); }",
    "{ #{name}_put(self, #{name}_count(word), held); return #{name}_NONE; }",
    "{ return #{name}_get(self, #{name}_word(word)); }"
  ].map { |body| Case.expect([], ways(name, body)) }.all?
end

Case.plain("what turns a value is a conversion only when the value itself decides whether it stays as it is") do |name|
  unit = Unit.new(<<~C)
    typedef unsigned long VALUE;
    int #{name}_right(VALUE);
    VALUE #{name}_other(VALUE);
    VALUE #{name}_first(VALUE own) { VALUE more; if (#{name}_right(own)) { return own; } return #{name}_other(own); }
    VALUE #{name}_kept(VALUE own) { #{name}_other(own); if (#{name}_right(own)) { own = #{name}_first(own); } return own; }
    VALUE #{name}_whole(VALUE own) { own = #{name}_kept(own); #{name}_right(own); return #{name}_first(own); }
    VALUE #{name}_copied(VALUE own) { return #{name}_other(#{name}_first(own)); }
    VALUE #{name}_wrong(VALUE own) { if (!#{name}_right(own)) return own; return #{name}_other(own); }
    VALUE #{name}_lost(VALUE own) { own = #{name}_other(own); return own; }
    VALUE #{name}_less(VALUE own) { return -own; }
    VALUE #{name}_lesser(VALUE own) { return #{name}_first(#{name}_less(own)); }
    extern int #{name}_told;
    void #{name}_fill(VALUE *);
    VALUE #{name}_mode(VALUE own) { if (#{name}_told) return own; return #{name}_other(own); }
    VALUE #{name}_none(VALUE own) { if (#{name}_right(own) == 0) return own; return #{name}_other(own); }
    VALUE #{name}_more(VALUE own) { own += 2; return own; }
    VALUE #{name}_often(VALUE own) { while (#{name}_told--) own = #{name}_other(own); return own; }
    VALUE #{name}_turned(VALUE own) { if (#{name}_right(own)) own = #{name}_other(own); return own; }
    VALUE #{name}_filled(VALUE own) { #{name}_fill(&own); return own; }
    VALUE #{name}_both(VALUE own) { if (#{name}_told) own = #{name}_first(own); else { return own; } return own; }
    VALUE #{name}_forced(VALUE own) { #{name}_right(own); if (!#{name}_right(own)) own = #{name}_other(own); return own; }
    VALUE #{name}_fitted(VALUE own) { int held = #{name}_right(own), more; if (held && (more = #{name}_told) && !#{name}_right(own)) { own = #{name}_other(own); } return own; }
    VALUE #{name}_never(VALUE own) { if (#{name}_told) { own = #{name}_other(own); } return own; }
    VALUE #{name}_taken(VALUE own) { int held = #{name}_right(own); if (held) own = #{name}_other(own); return own; }
    VALUE #{name}_half(VALUE own) { if (#{name}_told) { return #{name}_other(own); } return own; }
    VALUE #{name}_looped(VALUE own) { do { return #{name}_other(own); } while (0); return own; }
  C
  names = unit.functions.map(&:name)
  Case.expect([true] * 10 + [false] * 12, %w[first kept whole both forced none turned wrong fitted taken half looped mode more often never filled copied lost less lesser other].map { |word| Settled.new { |inner, _| unit if names.include?(inner) }.settles?("#{name}_#{word}", unit) })
end

Case.plain("a function that turns a value is looked up beside the one that calls it") do |name|
  here, there = [
    "typedef unsigned long VALUE; VALUE #{name}_far(VALUE); VALUE #{name}_lost(VALUE); static VALUE #{name}_near(VALUE own) { return own; } VALUE #{name}_one(VALUE own) { own = #{name}_far(own); return #{name}_near(own); } VALUE #{name}_two(VALUE own) { VALUE more = #{name}_lost(own); return #{name}_near(own); }",
    "typedef unsigned long VALUE; static VALUE #{name}_near(VALUE own) { return -own; } static VALUE #{name}_own(VALUE own) { return own; } VALUE #{name}_far(VALUE own) { return #{name}_own(own); } VALUE #{name}_back(VALUE own) { return #{name}_near(own); }"
  ].map { |text| Unit.new(text) }
  look = Settled.new do |inner, from|
    [from, *([here, there] - [from])].find { |unit| unit.functions.any? { |piece| piece.name == inner && piece.text.include?("{") && (unit.equal?(from) || !piece.text.include?("static")) } }
  end
  Case.expect([true, true, true, false], [["one", here], ["two", here], ["far", here], ["back", there]].map { |word, unit| look.settles?("#{name}_#{word}", unit) })
end

Case.plain("a source that the compiler cannot read stops with the name") do |name|
  ["static int #{name}(int a) { return a; }", "void #{name}_lost(void) { nowhere = 3; }", "void #{name}_lost(void) { unknown_t x = 3; }"].map do |source|
    text, = Open3.capture2e(RbConfig.ruby, "-e", <<~RUBY)
      require #{File.expand_path("../../lib/generator/unit", __dir__).dump}
      require #{File.expand_path("../../lib/generator/tree", __dir__).dump}
      Tree.of(Unit.new(#{source.dump}), ["#{name}_lost"])
    RUBY
    Case.expect("clang does not read #{name}_lost", text.lines.first.to_s.chomp)
  end.all?
end

Case.plain("a source is read as it was, also when a part of a content was taken away after that") do |name|
  unit = Unit.new(<<~C)
    typedef unsigned long VALUE;
    struct #{name}_box { VALUE first; VALUE second; };
    struct #{name}_case { VALUE only; };
    void #{name}_put(VALUE own, VALUE held);
    static VALUE #{name}_method(VALUE self, VALUE held) { VALUE one = ((struct #{name}_box *)self)->second + ((struct #{name}_case *)self)->only; #{name}_put(self, held); return one; }
    static VALUE #{name}_plain(VALUE self, VALUE held) { #{name}_put(self, held); return 4; }
  C
  unit.functions.each { |piece| unit.segment(piece) }
  unit.pieces.each { |piece| Half.narrow(piece, { "#{name}_box" => ["second"] }) if piece.kind == :tag }
  unit.pieces.each { |piece| Core.shut(piece, ["#{name}_case"]) }
  Case.expect(["#{name}_plain"], Through.new(unit, %W[#{name}_method #{name}_plain]).ways.map(&:method))
end
