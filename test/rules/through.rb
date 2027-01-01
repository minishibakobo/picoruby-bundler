require_relative "../../lib/generator/unit"
require_relative "../../lib/generator/through"
require_relative "case"

def ways(name, body, more = "")
  unit = Unit.new(<<~C)
    typedef unsigned long VALUE;
    typedef unsigned long ID;
    enum { #{name}_NONE = 4 };
    ID #{name}_word(VALUE);
    VALUE #{name}_path(VALUE);
    void #{name}_put(VALUE own, ID word, VALUE held);
    VALUE #{name}_get(VALUE own, ID word);
    static void #{name}_other(void) { #{more} }
    static VALUE #{name}_method(VALUE self, VALUE word, VALUE held)
    #{body}
  C
  Through.new(unit, ["#{name}_method"]).ways.map(&:to_a)
end

Case.plain("a method that only turns its values and hands them on tells what the function does") do |name|
  wanted = [["#{name}_method", "#{name}_put", %w[VALUE ID VALUE], "void"]]
  Case.expect(wanted, ways(name, "{ ID id = #{name}_word(word); held = #{name}_path(held); #{name}_put(self, id, held); return (VALUE)#{name}_NONE; }")) &
    Case.expect(wanted, ways(name, "{ ID id; VALUE text; id = #{name}_word(word); (*({ VALUE *at = &held; at; })) = #{name}_path(held); text = held; #{name}_put(self, id, text); return ((VALUE)#{name}_NONE); }")) &
    Case.expect(wanted, ways(name, "{\n#{name}_put(self,\n#{name}_word(word), held);\nreturn #{name}_NONE;\n}"))
end

Case.plain("a method that does more or hands on less tells nothing of the function") do |name|
  [
    "{ #{name}_put(self, #{name}_word(word), held); return held; }",
    "{ #{name}_put(held, #{name}_word(word), self); return #{name}_NONE; }",
    "{ #{name}_put(#{name}_path(self), #{name}_word(word), held); return #{name}_NONE; }",
    "{ #{name}_other(); #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ if (held) #{name}_put(self, #{name}_word(word), held); return #{name}_NONE; }",
    "{ #{name}_put(self, #{name}_word(word), held + 1); return #{name}_NONE; }",
    "{ return #{name}_get(self, #{name}_word(word)); }"
  ].map { |body| Case.expect([], ways(name, body)) }.all?
end

Case.plain("a source that the compiler cannot read stops with the name") do |name|
  text, = Open3.capture2e(RbConfig.ruby, "-e", <<~RUBY)
    require #{File.expand_path("../../lib/generator/unit", __dir__).dump}
    require #{File.expand_path("../../lib/generator/tree", __dir__).dump}
    Tree.of(Unit.new("static int #{name}(int a) { return a; }"), ["#{name}_lost"])
  RUBY
  Case.expect("clang does not read #{name}_lost", text.lines.first.to_s.chomp)
end
