require_relative "../../lib/generator/opcodes"
require_relative "case"

def compiler(name, more = "", sent = "#{name}_put_3(s, OP_SEND_#{name}, s->sp, sym, n);")
  home = name.capitalize
  <<~C
    struct scope { int sp; };
    enum { PM_#{name}_NODE, PM_OTHER_#{name}_NODE, PM_LAST_#{name}_NODE, OP_OPEN_#{name}, OP_GET_#{name}, OP_TEXT_#{name}, OP_SEND_#{name}, OP_NIL_#{name}, A_SYM_1__#{home}, A_SYM_1__#{name}, A_SYM_1__Other#{home}, A_SYM_1__other_#{name} };
    extern int new_sym(struct scope *, int), text_of(int);
    extern void put(struct scope *, int);
    void #{name}_put_1(struct scope *s, int op, int a) { put(s, op); put(s, a); }
    void #{name}_put_2(struct scope *s, int op, int a, int b) { #{name}_put_1(s, op, a); put(s, b); }
    void #{name}_put_3(struct scope *s, int op, int a, int b, int c) { #{name}_put_2(s, op, a, b); put(s, c); }
    void aside(struct scope *s, int a) { #{name}_put_1(s, OP_NIL_#{name}, a); }
    void codegen(struct scope *s, int node, int val)
    {
      switch (node) {
        case PM_#{name}_NODE:
        {
          if (val) {
            int sym = new_sym(s, A_SYM_1__#{home}), n = 1, c = '{';
            #{name}_put_1(s, OP_OPEN_#{name}, s->sp);
            #{name}_put_2(s, OP_GET_#{name}, s->sp, sym);
            #{name}_put_2(s, OP_TEXT_#{name}, s->sp, text_of(node));
            if (val > 1) {
              #{name}_put_2(s, OP_TEXT_#{name}, s->sp, text_of(val));
              n++;
            }
            #{more}
            sym = new_sym(s, A_SYM_1__#{name});
            #{sent}
          }
          break;
        }
        case PM_OTHER_#{name}_NODE:
        {
          int sym = new_sym(s, A_SYM_1__Other#{home});
          #{name}_put_2(s, OP_GET_#{name}, s->sp, sym);
          codegen(s, val, 1);
          #{name}_put_3(s, OP_SEND_#{name}, s->sp, new_sym(s, A_SYM_1__other_#{name}), 1);
          break;
        }
        case PM_LAST_#{name}_NODE:
          #{name}_put_1(s, OP_NIL_#{name}, s->sp);
          break;
      }
    }
  C
end

def machine(name, more = "")
  <<~C
    struct context { int *ci, *cibase; };
    enum { OP_NIL_#{name}, OP_ENDS_#{name}, OP_GIVES_#{name}, OP_STOPS_#{name}, OP_BREAKS_#{name}, OP_ADDS_#{name}, OP_LAST_#{name} };
    int run(struct context *c, const int *pc)
    {
      int value = 0;
      for (;;) {
        switch (*pc++) {
          case OP_NIL_#{name}: value = 0; goto next;
          case OP_ADDS_#{name}: value++; if (value > 9) goto raise; goto next;
          case OP_BREAKS_#{name}: if (value) goto give; goto raise;
          case OP_ENDS_#{name}: value = 1; goto give;
          case OP_GIVES_#{name}:
          #{more}
          give:
            if (c->ci == c->cibase) return value;
            goto next;
          raise:
            if (c->ci == c->cibase) return -1;
            goto next;
          case OP_STOPS_#{name}: if (!value) return 0; return value;
          case OP_LAST_#{name}: value = 2; goto next;
        }
        next: ;
      }
    }
  C
end

def steps(made, run)
  Dir.mktmpdir do |room|
    files = [made, run].each_with_index.map { |text, index| File.join(room, "#{index}.c").tap { |file| File.write(file, text) } }
    script = "require #{File.expand_path("../../lib/generator/opcodes", __dir__).dump}; steps = Opcodes.new([Syntax.file(ARGV[0], [])], Syntax.file(ARGV[1], [])); p steps.literals, steps.ends"
    Open3.capture2e(RbConfig.ruby, "-e", script, *files).first
  end
end

Case.plain("how the compiler of PicoRuby makes a literal with a call is read, and one with parts that change is none") do |name|
  wanted = [[["OP_OPEN_#{name}", 0, nil, false], ["OP_GET_#{name}", 1, name.capitalize, false], ["OP_TEXT_#{name}", 0, nil, false], ["OP_TEXT_#{name}", 0, nil, true], ["OP_SEND_#{name}", 1, name, false]]]
  Case.expect("#{wanted}\n#{%w[ENDS GIVES STOPS].map { |op| "OP_#{op}_#{name}" }}\n", steps(compiler(name), machine(name)))
end

Case.plain("another order and another instruction of the compiler and of the VM are followed") do |name|
  Case.expect([true, true], steps(compiler(name, "#{name}_put_2(s, OP_NIL_#{name}, s->sp, 7);"), machine(name, "if (0) value = 2;").sub("OP_LAST_#{name}: value = 2; goto next", "OP_LAST_#{name}: value = 2; goto give")).then { |text| [text.include?("[\"OP_NIL_#{name}\", 0, nil, false], [\"OP_SEND_#{name}\""), text.include?("\"OP_LAST_#{name}\"]")] })
end

Case.plain("a literal that is made in a way without a rule stops with its name") do |name|
  ways = ["aside(s, 1);", "while (n++ < val) #{name}_put_1(s, OP_NIL_#{name}, n);", "if (n) #{name}_put_1(s, OP_NIL_#{name}, 1); else #{name}_put_1(s, OP_NIL_#{name}, 2);"].map { |way| compiler(name, way) } << compiler(name, "", "")
  told = ways.map { |text| steps(text, machine(name)) }
  Case.expect([true] * 4, told.map { |text| text.start_with?("PM_#{name}_NODE: no rule reads") }) &
    Case.expect("the VM of PicoRuby shows no instruction that ends a program\n", steps(compiler(name), "int run(void) { return 1; }\n").lines.last)
end

Case.same("a regular expression that is written out is one frozen object at its place, and a call is not", <<~'RUBY')
  def one = /x(\d+)y/
  def made(text) = Regexp.compile(text)
  def own = ::String.new("a")
  p one.equal?(one), one.frozen?, made("a").equal?(made("a")), made("a").frozen?, own.equal?(own)
  p %w[a b].map { |text| made(text).source }
  p [/x/, /x/i].map { |one| "abc" =~ one; "X"[/x/i] if one.casefold? }.then { |list| [list[0], list[1]&.downcase] }
  p [/x/i, /x/].map { |one| one.match?("X") }
  p ["x1y", "xy"].map { |text| text =~ one; $1 }
  2.times { begin; eval("def bad = ::Regexp.compile('(')"); bad; rescue RegexpError; puts $!.class; end }
  many = Array.new(3000) { |i| eval("-> { /#{i}q/ }") }
first = many.map(&:call)
300.times { |i| eval("/#{i}z/") }
GC.start
p many.each_with_index.all? { |one, i| one.call.equal?(first[i]) && one.call.source == "#{i}q" }
6000.times { |i| raise i.to_s unless eval("/#{i}w/").source == "#{i}w" }
def cost = Array.new(3) { at = Process.clock_gettime(Process::CLOCK_MONOTONIC); 2000.times { yield }; Process.clock_gettime(Process::CLOCK_MONOTONIC) - at }.min
  long, short = cost { /\A(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(\.\d+)?(Z|[+-]\d\d:\d\d)?\z/ix }, cost { /a/ }
  puts long < short * 3 ? "same" : [long, short].inspect
RUBY
