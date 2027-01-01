require_relative "../../lib/generator/core"
require_relative "case"

Case.plain("a method that reads what C keeps beside an object tells which, and only for the object itself and a name that is settled") do |name|
  unit = Unit.new(<<~C)
    typedef unsigned long VALUE;
    typedef unsigned long ID;
    enum { #{name}_FIXED = 7 };
    static ID #{name}_word;
    VALUE #{name}_look(VALUE own, ID word);
    VALUE #{name}_other(VALUE own, ID word);
    static VALUE #{name}_plain(VALUE self) { return #{name}_look(self, #{name}_word); }
    static VALUE #{name}_listed(int argc, VALUE *argv, VALUE self) { VALUE held = #{name}_look(self, #{name}_FIXED); return held ? held : #{name}_look(self, (#{name}_word)); }
    static VALUE #{name}_given(VALUE self, VALUE word) { ID id = word; return #{name}_look(self, id) + #{name}_look(word, #{name}_word) + #{name}_other(self, #{name}_word); }
  C
  unit.functions.each { |piece| unit.segment(piece) }
  reads = Attribute.new(unit, unit.functions.map(&:name), ["#{name}_look"]).reads
  Case.expect({ "#{name}_plain" => [["#{name}_look", "#{name}_word"]], "#{name}_listed" => [["#{name}_look", "#{name}_FIXED"], ["#{name}_look", "#{name}_word"]] }, reads)
end
