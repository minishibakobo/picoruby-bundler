require_relative "case"

Case.same("a block of C refuses no call for the values that it says to take", <<~RUBY)
  p 2.times.map { 5 }, 2.times.map { |a, b| [a, b] }
  p({ a: 1 }.each.map { |k, v| [k, v] })
  p({ a: 1 }.to_proc.lambda?, { a: 1 }.to_proc.call(:a))
  begin
    2.times.map(&-> { 1 })
  rescue ArgumentError => error
    p error.message
  end
  begin
    { a: 1 }.to_proc.call
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("a lambda of two values takes a key and its value as on CRuby when a method in C goes through them", <<~RUBY)
  begin
    p({ a: 1 }.map(&->(k, v) { [k, v] }))
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("a lambda of two values that a block of C is given to takes what it takes on CRuby", <<~RUBY)
  take = ->(a, b) { [a, b] }
  [-> { [[1, 2]].each(&take) }, -> { [[1, 2]].map(&take) }, -> { { a: 1 }.each(&take) }, -> { { a: 1 }.any?(&take) }, -> { [[1, 2]].each_entry.map(&take) }].each do |call|
    p call.call
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("a block that C made tells how many values it takes", <<~RUBY)
  p({ a: 1 }.to_proc.arity, { a: 1 }.to_proc.parameters.size, :upcase.to_proc.arity)
  begin
    { a: 1 }.to_proc.call(1, 2)
  rescue ArgumentError => error
    p error.message
  end
RUBY

Case.same("a method that is made a block tells how many values it takes", "p 1.method(:+).to_proc.arity")

Case.same("a block of C that is told a number of values takes another number too", <<~RUBY)
  p [[1, 2]].map { |a, b| [b, a] }, { a: 1 }.map { |a, b| [b, a] }, [1].map { |a, b| [a, b] }, { a: 1 }.map { |a| a }
RUBY

Case.same("a method of C tells how many values it takes", <<~'RUBY', <<~C)
  one = K_NAME.new
  p %i[none one two nine loose whole].map { |name| [one.method(name).arity, K_NAME.instance_method(name).arity] }
  p one.none, one.one(1), one.nine(*1..9), (one.none(1) rescue $!.message), (one.two(1) rescue $!.message), (one.nine(1) rescue $!.message), one.loose(1, 2), one.whole(3)
  p one.none(**{}), one.one(a: 1), one.two(1, b: 2), (one.none(a: 1) rescue $!.message), (one.one(1, a: 1) rescue $!.message), one.loose(1, a: 2), one.one(**{ c: 3 }), (one.two(**{}) rescue $!.message)
RUBY
  #include <ruby.h>
  static VALUE NAME_none(VALUE self) { return INT2FIX(0); }
  static VALUE NAME_one(VALUE self, VALUE a) { return a; }
  static VALUE NAME_two(VALUE self, VALUE a, VALUE b) { return b; }
  static VALUE NAME_nine(VALUE self, VALUE a, VALUE b, VALUE c, VALUE d, VALUE e, VALUE f, VALUE g, VALUE h, VALUE i) { return i; }
  static VALUE NAME_any(int argc, VALUE *argv, VALUE self) { return INT2FIX(argc); }
  static VALUE NAME_list(VALUE self, VALUE list) { return list; }
  void Init_NAME(void) {
    VALUE klass = rb_define_class("K_NAME", rb_cObject);
    rb_define_method(klass, "none", NAME_none, 0);
    rb_define_method(klass, "one", NAME_one, 1);
    rb_define_method(klass, "two", NAME_two, 2);
    rb_define_method(klass, "nine", NAME_nine, 9);
    rb_define_method(klass, "loose", NAME_any, -1);
    rb_define_method(klass, "whole", NAME_list, -2);
  }
C
