require_relative "case"

SEED = Random.new_seed % 100_000
RANDOM = Random.new(SEED)
LENGTHS = [0, 1, 7, 15, 23, 24, 27, 28, 40, 64, 300, 640, 5000] + Array.new(12) { RANDOM.rand(900) }

Case.same("C reads and writes a text at the place that it kept, as long as the String lives (seed #{SEED})", <<~RUBY, <<~'C')
  wrong = []
  #{LENGTHS}.each do |length|
    text = Array.new(length) { |at| (97 + at * at % 26).chr }.join
    { made: text, copied: text + "", given: text + "", frozen: (text + "").freeze, part: text + "tail", bytes: (text + "").b }.each_with_index do |(way, from), index|
      NAME_keep(from, index, length)
      seen = [NAME_look]
      Array.new(300) { |count| ("y" * (count % 90)) + "z" }
      seen << NAME_look
      GC.start
      NAME_copy.upcase
      seen << NAME_look
      good = seen.all? { |kept, same, now| kept == text.b && same && now == text.b }
      if %i[made given bytes].include?(way)
        NAME_write
        seen << NAME_held.b
        NAME_held.hash
        good &&= seen.last == "#" * length && NAME_look == ["#" * length, true, "#" * length]
      end
      wrong << [way, length] unless good
    end
  end
  puts wrong.size, wrong.group_by(&:first).map { |way, list| "\#{way} \#{list.map(&:last).sort.join(" ")}" }
RUBY
  #include <ruby.h>
  static VALUE held;
  static char *place;
  static long size;
  static VALUE NAME_keep(VALUE self, VALUE from, VALUE way, VALUE length) {
    switch (FIX2INT(way)) {
      case 0: held = rb_str_new(RSTRING_PTR(from), RSTRING_LEN(from)); break;
      case 1: held = rb_str_dup(from); break;
      case 4: held = rb_str_substr(from, 0, NUM2LONG(length)); break;
      default: held = from; break;
    }
    place = FIX2INT(way) == 2 ? StringValuePtr(held) : RSTRING_PTR(held);
    size = RSTRING_LEN(held);
    return Qnil;
  }
  static VALUE NAME_look(VALUE self) { VALUE seen = rb_str_new(place, size); return rb_ary_new3(3, seen, place == RSTRING_PTR(held) ? Qtrue : Qfalse, rb_str_new(RSTRING_PTR(held), RSTRING_LEN(held))); }
  static VALUE NAME_write(VALUE self) { memset(place, '#', size); return Qnil; }
  static VALUE NAME_copy(VALUE self) { return rb_str_dup(held); }
  static VALUE NAME_held(VALUE self) { return held; }
  void Init_NAME(void) {
    rb_gc_register_address(&held);
    rb_define_global_function("NAME_keep", NAME_keep, 3);
    rb_define_global_function("NAME_look", NAME_look, 0);
    rb_define_global_function("NAME_write", NAME_write, 0);
    rb_define_global_function("NAME_copy", NAME_copy, 0);
    rb_define_global_function("NAME_held", NAME_held, 0);
  }
C

Case.same("a text that C makes keeps what C says of it while Ruby runs, short and long (seed #{SEED})", <<~RUBY, <<~'C')
  Held = Struct.new(:text)
  #{LENGTHS}.each do |length|
    puts NAME("b" * length, Held.new("s" * length), "e" * length)
  end
RUBY
  #include <ruby.h>
  static VALUE NAME(VALUE self, VALUE before, VALUE said, VALUE after) { return rb_sprintf("%s|%"PRIsVALUE"|%s|%"PRIsVALUE, StringValueCStr(before), said, StringValueCStr(after), said); }
  void Init_NAME(void) { rb_define_global_function("NAME", NAME, 3); }
C

Case.same("a text that C begins empty has the least room that it has on CRuby", <<~'RUBY')
  at = Time.at(0).utc
  ["", "%Y", "%Y-%m-%d %H:%M:%S %z", "%50Y", "aaaaa", "%F" * 30].each { |form| puts at.strftime(form) }
  text = +""
  40.times { |one| (text << "a") && one % 7 == 0 && text.prepend("b") }
  puts text, "%s" % "", "ab".center(30), "".ljust(3).size, [""].pack("a20").size
RUBY

Case.same("a text that shares its bytes keeps their place while C walks over it", <<~'RUBY')
  text = "ab\ncd"
  [text, text.dup, String.new(text), "x#{text}"[1, 5], String.new(text * 9), ("x" + text * 9)[1, 45]].each do |one|
    lines = []
    one.each_line { |line| lines << line }
    p lines
    p one.sub("b") { $~[0].upcase }
  end
RUBY

Case.same("a text keeps its instance variables and its encoding, whatever the encoding is", <<~'RUBY')
  Encoding.list.each do |kind|
    text = (+"ab").force_encoding(kind)
    text.instance_variable_set(:@one, 1)
    text << "".dup.force_encoding(kind)
    other = text.dup
    p [kind, text, other, Marshal.load(Marshal.dump(text))].map { |one| one.is_a?(String) ? [one.encoding, one.instance_variables] : one }
    text.remove_instance_variable(:@one)
    text.instance_variable_set(:@one, 2)
    p text.instance_variable_get(:@one)
  end
RUBY

Case.same("the last match stays whole when a later search ends with an error", <<~'RUBY')
  form = Regexp.new('B{10}|(a|aa)+\1Z', timeout: 0.01)
  ["B" * 10, "B" * 20].each do |head|
    (head + "a" * 5000).scan(form)
  rescue Regexp::TimeoutError
    p $~.class, $&
  end
RUBY

Case.same("a text keeps its encoding when C gives it the instance variables of another", <<~'RUBY', <<~'C')
  from = +"x"
  from.instance_variable_set(:@one, 1)
  Encoding.list.each { |kind| p NAME((+"ab").force_encoding(kind), from).then { |text| [text.encoding, text.instance_variables] } }
RUBY
  #include <ruby.h>
  static VALUE NAME(VALUE self, VALUE to, VALUE from) { rb_copy_generic_ivar(to, from); return to; }
  void Init_NAME(void) { rb_define_global_function("NAME", NAME, 2); }
C
