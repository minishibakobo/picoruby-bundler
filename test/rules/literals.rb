require_relative "../../lib/generator/literals"
require_relative "case"

Case.plain("a literal that the compiler of PicoRuby makes with a call is found, and one with parts that change is not") do |name|
  home = name.capitalize
  text = <<~C
    switch (nint(tree)) {
      case PM_#{name.upcase}_NODE:
      {
        int held = new_sym(s, MRC_SYM_1(#{home}));
        genop_2(s, OP_GETMCNST, cursp(), held);
        genop_2(s, OP_STRING, cursp(), off);
        held = new_sym(s, MRC_SYM_1(#{name}));
        genop_3(s, OP_SEND, cursp(), held, argc);
        break;
      }
      case PM_OTHER_#{name.upcase}_NODE:
      {
        int held = new_sym(s, MRC_SYM_1(Other#{home}));
        genop_2(s, OP_GETMCNST, cursp(), held);
        codegen(s, cast->parts.nodes[0], VAL);
        held = new_sym(s, MRC_SYM_1(other_#{name}));
        genop_3(s, OP_SEND, cursp(), held, argc);
        break;
      }
      case PM_LAST_#{name.upcase}_NODE:
        genop_2(s, OP_LOADNIL, cursp());
        break;
    }
  C
  Case.expect([[home, name]], Literals.found([text]))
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
