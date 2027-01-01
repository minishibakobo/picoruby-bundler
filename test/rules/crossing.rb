require_relative "case"

Case.try("what a return from C costs does not grow with the objects that live, nor with the variables that C keeps") do |joined, name|
  joined.extension(name, <<~C)
    #include <ruby.h>
    static VALUE #{name}(VALUE self) { return rb_str_new("#{name}", #{name.size}); }
    static VALUE places_#{name}[600];
    void Init_#{name}(void) {
      char text[40];
      int i;
      for (i = 0; i < 600; i++) {
        places_#{name}[i] = rb_ary_new();
        snprintf(text, sizeof(text), "$#{name}_%d", i);
        rb_define_variable(text, &places_#{name}[i]);
      }
      rb_define_global_function("#{name}", #{name}, 0);
    }
  C
  text, status = joined.run(<<~RUBY)
    require "#{joined.output}/made/#{name}"
    def cost = [0, 1, 2].map { at = Process.clock_gettime(Process::CLOCK_MONOTONIC); 1000.times { #{name} }; Process.clock_gettime(Process::CLOCK_MONOTONIC) - at }.min
    few = cost
    kept, index = nil, 0
    while index < 1_200_000
      kept = [kept, "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a", "a"]
      index += 20
    end
    many = cost
    puts many < few * 3 ? "same" : "\#{(few * 1000).round(1)} us each, with \#{index} objects \#{(many * 1000).round(1)} us"
  RUBY
  Case.expect("same\n", text) && Case.expect(0, status)
end

Case.try("an object that only a variable of C has stays through a collection, wherever it was made") do |joined, name|
  joined.extension(name, <<~C)
    #include <ruby.h>
    static void #{name}_last(VALUE v) { rb_io_puts(1, &v, rb_stdout); }
    static VALUE #{name}_given(VALUE self, VALUE v) { rb_set_end_proc(#{name}_last, v); return Qnil; }
    static VALUE #{name}_inner(VALUE self, VALUE v) { rb_set_end_proc(#{name}_last, rb_ary_entry(v, 1)); return Qnil; }
    static VALUE #{name}_sent(VALUE self, VALUE v) { rb_set_end_proc(#{name}_last, rb_funcall(v, rb_intern("#{name}"), 0)); return Qnil; }
    static VALUE #{name}_born(VALUE self) { rb_set_end_proc(#{name}_last, rb_ary_new_from_args(1, rb_str_new("#{name}", #{name.size}))); return Qnil; }
    static void #{name}_mark(void *place) { rb_gc_mark(*(VALUE *)place); }
    static const rb_data_type_t #{name}_type = { "#{name}", { #{name}_mark, RUBY_DEFAULT_FREE } };
    static VALUE #{name}_put(VALUE self, VALUE v) {
      VALUE *place, made = TypedData_Make_Struct(rb_cObject, VALUE, &#{name}_type, place);
      *place = v;
      return made;
    }
    static VALUE #{name}_moved(VALUE self, VALUE from) {
      VALUE *place;
      TypedData_Get_Struct(from, VALUE, &#{name}_type, place);
      rb_set_end_proc(#{name}_last, *place);
      *place = Qnil;
      return Qnil;
    }
    static VALUE #{name}_late(VALUE self, VALUE list) {
      VALUE v = rb_ary_entry(list, 0);
      rb_ary_clear(list);
      rb_funcall(self, rb_intern("#{name}_churn"), 0);
      rb_set_end_proc(#{name}_last, v);
      return Qnil;
    }
    static VALUE #{name}_popped(VALUE self, VALUE list) {
      VALUE v;
      rb_ary_entry(list, -1);
      rb_funcall(self, rb_intern("#{name}_churn"), 0);
      v = rb_ary_pop(list);
      rb_set_end_proc(#{name}_last, v);
      return Qnil;
    }
    static VALUE #{name}_emptied(VALUE self, VALUE list) {
      VALUE v = rb_ary_entry(list, 0);
      rb_funcall(list, rb_intern("clear"), 0);
      rb_funcall(self, rb_intern("#{name}_churn"), 0);
      rb_set_end_proc(#{name}_last, v);
      return Qnil;
    }
    static VALUE #{name}_place;
    static VALUE #{name}_keep(VALUE self, VALUE list) { #{name}_place = rb_ary_entry(list, 0); return Qnil; }
    static VALUE #{name}_kept(VALUE self) { rb_set_end_proc(#{name}_last, #{name}_place); return Qnil; }
    static VALUE #{name}_rested(VALUE list, VALUE data, int argc, const VALUE *argv, VALUE block) {
      VALUE v = rb_ary_entry(data, 0);
      rb_ary_clear(data);
      rb_fiber_yield(0, NULL);
      rb_set_end_proc(#{name}_last, v);
      return Qnil;
    }
    static VALUE #{name}_strand(VALUE self, VALUE list) { return rb_fiber_new(#{name}_rested, list); }
    static VALUE #{name}_go(VALUE self, VALUE fiber) { return rb_fiber_resume(fiber, 0, NULL); }
    static long #{name}_freed;
    static void #{name}_drop(void *place) { #{name}_freed++; }
    static const rb_data_type_t #{name}_counted = { "#{name}", { NULL, #{name}_drop } };
    static VALUE #{name}_count(VALUE self) { return TypedData_Wrap_Struct(rb_cObject, &#{name}_counted, &#{name}_freed); }
    static VALUE #{name}_gone(VALUE self) { return LONG2NUM(#{name}_freed); }
    void Init_#{name}(void) {
      rb_gc_register_address(&#{name}_place);
      rb_define_global_function("#{name}_emptied", #{name}_emptied, 1);
      rb_define_global_function("#{name}_keep", #{name}_keep, 1);
      rb_define_global_function("#{name}_kept", #{name}_kept, 0);
      rb_define_global_function("#{name}_strand", #{name}_strand, 1);
      rb_define_global_function("#{name}_go", #{name}_go, 1);
      rb_define_global_function("#{name}_count", #{name}_count, 0);
      rb_define_global_function("#{name}_gone", #{name}_gone, 0);
      rb_define_global_function("#{name}_late", #{name}_late, 1);
      rb_define_global_function("#{name}_popped", #{name}_popped, 1);
      rb_define_global_function("#{name}_put", #{name}_put, 1);
      rb_define_global_function("#{name}_moved", #{name}_moved, 1);
      rb_define_global_function("#{name}_given", #{name}_given, 1);
      rb_define_global_function("#{name}_inner", #{name}_inner, 1);
      rb_define_global_function("#{name}_sent", #{name}_sent, 1);
      rb_define_global_function("#{name}_born", #{name}_born, 0);
    }
  C
  ways = {
    "given" => "#{name}_given([text])",
    "inner" => "#{name}_inner([0, [text]])",
    "sent" => "#{name}_sent(Maker#{name}.new)",
    "born" => "#{name}_born",
    "moved" => "#{name}_later(Array.new(50) { #{name}_put([text]) }).each { |v| #{name}_moved(v) }",
    "late" => "50.times { #{name}_late([[text]]) }",
    "apart" => "50.times { Fiber.new { #{name}_late([[text]]) }.resume }",
    "aside" => "Array.new(20) { Thread.new { #{name}_late([[text]]) } }.each(&:join)",
    "wide" => "Array.new(6000) { [text] }.each { |v| #{name}_given(v) }",
    "emptied" => "20.times { #{name}_emptied(Array.new(5000) { [text] }) }",
    "placed" => "list = Array.new(5000) { [text] }; #{name}_keep(list); list.clear; #{name}_churn; #{name}_kept",
    "waiting" => "list = Array.new(50) { #{name}_strand([[text]]).tap { |one| #{name}_go(one) } }; #{name}_churn; list.each { |one| #{name}_go(one) }",
    "unheard" => "200.times { one = #{name}_strand([[#{name}_count]]); #{name}_go(one); one = nil }; #{name}_churn; #{name}_churn; #{name}_given([#{name}_gone > 100 ? text : 'held'])",
    "popped" => "list = Array.new(5000) { 1 }; 50.times { list << [text]; #{name}_popped(list) }"
  }
  ways.map { |way, call| Thread.new {
    [way, *joined.run(<<~RUBY)]
      require "#{joined.output}/made/#{name}"
      def text = "#{name}"
      class Maker#{name}
        def #{name} = [text]
      end
      def #{name}_later(v) = (2000.times { "#{name}".upcase }; v)
      def #{name}_churn = (Thread.pass; #{name}_later(0); GC.start)
      def last = (#{call})
      def down(n) = n.zero? ? last : down(n - 1)
      down(50)
      GC.start
      others = nil; 300_000.times { others = ["other"] }
      puts "#{way}"
    RUBY
  } }.map(&:value).map { |way, text, status| Case.expect([way, [name], 0], [way, text.split.uniq - [way], status]) }.all?
end

Case.try("what a block costs does not grow with the list that C goes through") do |joined, name|
  Case.expect(["same\n", 0], joined.run(<<~RUBY))
    def #{name}(lists) = Array.new(3) { at = Process.clock_gettime(Process::CLOCK_MONOTONIC); lists.each { |list| list.each { |v| v } }; Process.clock_gettime(Process::CLOCK_MONOTONIC) - at }.min
    wide, middle, narrow = [200_000, 900, 50].map { |size| #{name}(Array.new(200_000 / size) { (1..size).to_a }) }
    puts [wide, middle].max < narrow * 4 ? "same" : "\#{(wide * 5).round(2)} and \#{(middle * 5).round(2)} us for each, in short lists \#{(narrow * 5).round(2)} us"
  RUBY
end

Case.try("a block that changes the list that C goes through is seen, wherever it changes it") do |joined, name|
  turns = ["a[i + 1] = -1 if i % 700 == 0", "a[i + 2000] = -1 if i % 900 == 0 && i < 7000", "a.pop if i % 3 == 0", "a << i if i < 3000", "a.slice!(i, 2) if i % 500 == 0", "a[i + 1], a[i + 1] = -1, i if i.even? && i < 9000", "a.sort! if i == 10", "a.replace([1, 2, 3] * 900) if i == 1500", "a.clear if i == 4000", "a.unshift(5) if i < 600", "GC.start if i % 3000 == 0; a[i + 1] = [i].size if i % 11 == 0 && i < 9000"]
  program = <<~RUBY
    #{turns.inspect}.each do |turn|
      a = (1..10_000).to_a.reverse
      found = []
      eval("a.each_with_index { |v, i| found << v; \#{turn} }")
      b = (1..10_000).to_a
      made = eval("i = -1; b.map { |v| i += 1; a = b; \#{turn}; v }")
      c = (1..10_000).to_a
      eval("i = -1; c.map! { |v| i += 1; a = c; \#{turn.gsub("a.clear", "a.size").gsub("a.pop", "a.size")}; v + 1 }")
      d = (1..10_000).to_a
      i = -1
      eval("d.reject! { |v| i += 1; a = d; \#{turn.start_with?("a[i +") ? turn : "0"}; v % 7 == 0 }")
      puts [found, made, b, c, d].map { |list| list.each_with_index.sum { |v, at| (v || 0) * (at % 97 + 1) } }.inspect
    end
  RUBY
  wanted, status = Open3.capture2e(RbConfig.ruby, "-e", program)
  Case.expect([wanted, status.exitstatus], joined.run(program))
end

Case.try("a list that C has written and Ruby has changed since keeps what Ruby gave it, while C goes through others") do |joined, name|
  program = <<~RUBY
    a = (1..5000).to_a
    b = a.map { |v| v + 1 }
    b.pop(3000)
    c = (1..3000).map { |v| [v].map { |one| one * 2 }.first }
    b.push(7)
    d = c.map { |v| b.map { |one| one }.size if v % 500 == 0 }
    b[1500] = :changed
    e = c.each_slice(7).map { |part| part.sum }
    puts [a, b, c, d.compact, e].inspect.sum, b.size, b.last(3).inspect
  RUBY
  wanted, status = Open3.capture2e(RbConfig.ruby, "-e", program)
  Case.expect([wanted, status.exitstatus], joined.run(program))
end

Case.try("a value that Ruby changes and gives back is what C sees and what C writes") do |joined, name|
  joined.extension(name, <<~C)
    #include <ruby.h>
    static VALUE #{name}(VALUE self, VALUE list, VALUE places) {
      const VALUE *values = RARRAY_CONST_PTR(list);
      VALUE made = rb_ary_new();
      long i;
      for (i = 0; i < RARRAY_LEN(places); i++) {
        rb_ary_push(made, values[NUM2LONG(rb_ary_entry(places, i))]);
        rb_yield(LONG2NUM(i));
      }
      return made;
    }
    static VALUE #{name}_put(VALUE self, VALUE list) {
      long i;
      rb_ary_store(list, 0, INT2FIX(-1));
      for (i = 0; i < 4; i++) { rb_yield(LONG2NUM(i)); rb_ary_entry(list, i * 1000); }
      return rb_ary_entry(list, 3);
    }
    void Init_#{name}(void) {
      rb_define_global_function("#{name}", #{name}, 2);
      rb_define_global_function("#{name}_put", #{name}_put, 1);
    }
  C
  program = <<~RUBY
    a = (1..5000).to_a
    seen = []
    a.each { |v| seen << v if v.between?(5, 12); case v when 2 then a[5] = 777 when 4 then a[5] = 6 when 7 then a[9] = 5; a[9] = 10 end }
    c = (1..5000).to_a
    c.map! { |v| c[0] = 99 if v == 1; v }
    d = (1..5000).to_a
    d.map! { |v| d[1] = v == 2 ? 50 : d[1]; v }
    p seen, c.first(3), d.first(3)
  RUBY
  wanted, status = Open3.capture2e(RbConfig.ruby, "-e", program)
  own = <<~RUBY
    require "#{joined.output}/made/#{name}"
    e = (1..5000).to_a
    #{name}(e, [0, 1100, 2200, 3300, 0]) { |i| e[3] = -3 if i == 0; e.push(8) if i == 1 }
    f = (1..5000).to_a
    last = #{name}_put(f) { |i| f[3] = i * 10; f.push(i) }
    GC.start
    p e[3], e.size, f[0], f[3], last, f.size
  RUBY
  Case.expect([wanted, status.exitstatus], joined.run(program)) & Case.expect(["-3\n5001\n-1\n30\n30\n5004\n", 0], joined.run(own))
end

Case.try("what a call on a list costs does not grow with the list") do |joined, name|
  Case.expect(["same\n", 0], joined.run(<<~RUBY))
    def #{name} = Array.new(3) { at = Process.clock_gettime(Process::CLOCK_MONOTONIC); yield; Process.clock_gettime(Process::CLOCK_MONOTONIC) - at }.min
    lists = [200_000, 900, 50].map { |size| (1..size).to_a }
    took = lists.map { |list| [#{name} { 20_000.times { |i| list[i % 50] } }, #{name} { 20_000.times { |i| list[i % 50] = i } }, #{name} { 20_000.times { list << 1; list.pop } }] }.transpose
    grown = took.map { |wide, middle, narrow| ([wide, middle].max / narrow).round(1) }
    puts grown.max < 4 ? "same" : "times as long to read, write and push: \#{grown.inspect}, in short lists \#{took.map { |times| (times.last * 50).round(2) }.inspect} us"
  RUBY
end

Case.try("lists that are changed in turn hold what they hold on CRuby, short ones and long ones") do |joined, name|
  program = <<~RUBY
    class #{name.capitalize} < Array; end
    seed = 77
    pick = ->(most) { seed = (seed * 1103515245 + 12345) % 2147483648; seed / 7 % most }
    lists = [3, 40, 900, 1020, 1030, 3000, 6000].flat_map { |size| [(1..size).to_a, #{name.capitalize}.new(size) { |i| i.odd? ? i.to_s : nil }] }
    told = []
    30_000.times do |turn|
      a = lists[pick.(lists.size)]
      pick.(3).succ.times do
        i = pick.(a.size + 2)
        case pick.(16)
        when 0, 1 then told << a[i]
        when 2, 3 then a[i] = turn
        when 4 then a << turn.to_s
        when 5 then told << a.pop
        when 6 then told << a.shift
        when 7 then a.unshift(turn)
        when 8 then a.insert(i, :one, false) if a.size < 7000
        when 9 then told << a.delete_at(i)
        when 10 then a.concat([1, nil]) if a.size < 7000
        when 11 then told << a.size << a.last
        when 12 then told << a.slice!(i, 3) if a.size > 20
        when 13 then told << a.each_slice(50).map(&:size).sum if turn % 20 == 0
        when 14 then told << a.class << a.frozen? << a.dup.freeze.frozen?
        when 15 then a = lists[lists.index { |one| one.equal?(a) }] = a.dup if turn % 10 == 0
        end
      end
      GC.start if turn % 5000 == 0
    end
    puts lists.map(&:size).inspect, [told, lists].inspect.sum, lists.map { |list| list.inspect.sum }.inspect
    puts((lists.last.freeze << 1 rescue $!.class))
  RUBY
  wanted, status = Open3.capture2e(RbConfig.ruby, "-e", program)
  Case.expect([wanted, status.exitstatus], joined.run(program))
end

Case.try("a large list and a content that is closed can be touched in turn, as often as wanted") do |joined, name|
  Case.expect(["#{"closed\n12497500\n" * 3}", 0], joined.run(<<~RUBY))
    3.times do
      begin
        Thread.current.pending_interrupt?
      rescue NotImplementedError => #{name}
        puts #{name}.message.include?("content") ? "closed" : #{name}.message
      end
      puts Array.new(5000) { |one| one }.dup.sum
    end
  RUBY
end

Case.try("a number that PicoRuby keeps in an object leaves nothing behind when C is asked about it") do |joined, name|
  Case.expect(["false\n", 0], joined.run(<<~RUBY))
    #{name} = -> { GC.start; File.read("/proc/self/status")[/VmRSS:\\s*(\\d+)/, 1].to_i }
    given = 1e200
    given.nan?
    before = #{name}.call
    200_000.times { given.nan? }
    p #{name}.call - before > 20_000
  RUBY
end
