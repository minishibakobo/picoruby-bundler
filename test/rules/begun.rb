require_relative "../../lib/generator/begun"
require_relative "case"

def source(name)
  <<~C
    extern int _setjmp(void *);
    void #{name}_sets(void) { int n = 1; }
    void #{name}_last(void) { int n = 2; }
    void #{name}_late(void) { int n = 3; }
    void #{name}_aside(void) { int n = 4; }
    void Init_#{name}_inner(void) { int n = 12; }
    void #{name}_hands(void) { Init_#{name}_inner(); }
    void Init_#{name}(void) { int n = 5; #{name}_aside(); #{name}_hands(); }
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
        do { if ((n = _setjmp(0)) == 0) { #{name}_center(); n = 9; } } while (0);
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
end

def begun(text, machine = "int unrelated(void) { return 0; }\n")
  Dir.mktmpdir do |room|
    files = [text, machine].each_with_index.map { |part, index| File.join(room, "#{index}.c").tap { |file| File.write(file, part) } }
    script = "require #{File.expand_path("../../lib/generator/begun", __dir__).dump}; units = ARGV.map { |file| [[file, Unit.new(File.read(file)).tap { |unit| unit.functions.each { |piece| unit.segment(piece) } }]] }; begun = Begun.new(*units); p begun.first, begun.later"
    Open3.capture2e(RbConfig.ruby, "-e", script, *files).first
  end
end

Case.plain("what CRuby begins is found by where it is called, whatever it is called") do |name|
  Case.expect("#{["#{name}_sets", "Init_#{name}", "Init_#{name}_two", "#{name}_last", Start::NAME]}\n#{["Init_#{name}_three", "#{name}_late"]}\n", begun(source(name)))
end

Case.plain("another form of the call is followed") do |name|
  text = source(name).sub("{void Init_#{name}_two(void); Init_#{name}_two();};", "(Init_#{name}_two)(), #{name}_aside();").sub("if (n) n = 11;", "(void)0, #{name}_aside();")
  Case.expect("#{["#{name}_sets", "Init_#{name}", "Init_#{name}_two", "#{name}_aside", "#{name}_last", Start::NAME]}\n#{["Init_#{name}_three", "#{name}_late"]}\n", begun(text))
end

Case.plain("what begins in a way without a rule stops with its name, and what only the VM of CRuby begins does not") do |name|
  more = "void Init_#{name}_more(int n) { }\n"
  bound = [source(name).sub("#{name}_last();\n", "if (1) #{name}_last();\n"), source(name).sub("(n = _setjmp(0)) == 0", "n")].map { |text| begun(text).lines.last }
  asked = [source(name) + more, source(name).sub("#{name}_last();\n", "#{name}_last(); Init_#{name}_more(1);\n").prepend(more), source(name) + more + "void #{name}_far(int n) { Init_#{name}_more(n); }\n"].map { |text| begun(text).lines.last }
  Case.expect(["#{name}_center begins #{name}_last in a way that no rule reads\n", "#{name}_around begins #{name}_center in a way that no rule reads\n"], bound) &
    Case.expect(["CRuby begins these in a way that no rule reads: Init_#{name}_more\n", "#{name}_center begins Init_#{name}_more in a way that no rule reads\n", "CRuby begins these in a way that no rule reads: Init_#{name}_more in #{name}_far\n"], asked) &
    Case.expect("", begun(source(name).sub("int n = 6;", "#{name}_far();") + more, "void #{name}_far(void) { Init_#{name}_more(1); }\n").lines.grep_v(/\A\[/).join)
end
