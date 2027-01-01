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
