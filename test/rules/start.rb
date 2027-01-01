require "securerandom"
require "tmpdir"
require_relative "../../lib/generator/start"
require_relative "case"

def source(name, more = "")
  <<~C
    extern int printf(const char *, ...);
    typedef struct { unsigned set; int dump; } #{name}_t;
    static void #{name}_load(const char *text) { }
    static void #{name}_plain(void) { printf("plain\\n"); }
    static void #{name}_told(int n) { printf("told\\n"); }
    static void #{name}_first(void) { #{name}_load("gem_prelude"); }
    static void #{name}_second(void) { #{name}_first(); }
    static #{name}_t *#{name}_begin(#{name}_t *it) { it->set = 5; it->dump = 0; return it; }
    static void #{name}_unfold(#{name}_t *it)
    {
        #{name}_told(it->dump);
        if (it->dump & 1) return;
        #{name}_plain();
        it->dump = 3;
        if (it->set & 1) { int n = it->set + 1; if (n) printf("one %d\\n", n); else printf("none\\n"); }
        if (it->set & 2)
            printf("two\\n");
        else
            printf("not two\\n");
        #{more}
        #{name}_second();
        if (it->set) printf("after\\n");
    }
  C
end

Case.plain("what CRuby does on a condition before the prelude is done in its order with the settings at start") do |name|
  Dir.mktmpdir do |room|
    Rules.build(room)
    unit = Unit.new(source(name))
    left = Start.add([["#{name}.o", unit]])
    File.write(file = File.join(room, "made.c"), "#{unit.text}\nint main(void) { #{Start::NAME}(); return 0; }\n")
    system("gcc", "-w", "-o", "#{file}.out", file, exception: true)
    Case.expect("one 6\nnot two\n", IO.popen(["#{file}.out"], &:read)) & Case.expect(["#{name}_told(it->dump);", "#{name}_plain();", "it->dump = 3;"], left)
  end
end

Case.plain("a form without a rule before the prelude stops with its name") do |name|
  Dir.mktmpdir do |room|
    text, = Open3.capture2e(RbConfig.ruby, "-e", <<~RUBY, stdin_data: source(name, "while (it->dump) it->dump--;"))
      require #{File.expand_path("../../lib/generator/start", __dir__).dump}
      Rules.build(#{room.dump})
      Start.add([["a", Unit.new($stdin.read)]])
    RUBY
    Case.expect("#{name}_unfold: no rule for WhileStmt before the prelude: while (it->dump) it->dump--;\n", text)
  end
end
