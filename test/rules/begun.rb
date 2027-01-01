require_relative "../../lib/generator/begun"
require_relative "case"

Case.plain("what CRuby begins is found by where it is called, whatever it is called") do |name|
  unit = Unit.new(<<~C)
    void #{name}_sets(void) { int n = 1; }
    void #{name}_last(void) { int n = 2; }
    void #{name}_late(void) { int n = 3; }
    void #{name}_aside(void) { int n = 4; }
    void Init_#{name}(void) { int n = 5; #{name}_aside(); }
    void Init_#{name}_two(void) { int n = 6; }
    void Init_#{name}_three(void) { int n = 7; }
    void #{name}_center(void)
    {
        {void Init_#{name}(void); Init_#{name}();};
        {void Init_#{name}_two(void); Init_#{name}_two();};
        #{name}_last();
    }
    int #{name}_around(void)
    {
        int n = 8;
        if (n == 9) return 0;
        #{name}_sets();
        do { if (n) { #{name}_center(); n = 9; } } while (0);
        return n;
    }
    void #{name}_builtin(void)
    {
        int n = 10;
        if (n) n = 11;
        {void Init_#{name}_three(void); Init_#{name}_three();};
        #{name}_late();
    }
    void #{name}_other(int n) { if (n) { #{name}_aside(); } #{name}_builtin(); }
  C
  unit.functions.each { |piece| unit.segment(piece) }
  begun = Begun.new([["one.o", unit]])
  Case.expect(["#{name}_sets", "Init_#{name}", "Init_#{name}_two", "#{name}_last", Start::NAME], begun.first) &
    Case.expect(["Init_#{name}_three", "#{name}_late"], begun.later)
end
