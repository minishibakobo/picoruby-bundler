require_relative "case"

Case.same("an object of C that one side froze is frozen on the other", <<~'RUBY', <<~C)
  def shut = yield.then { "open" } rescue $!.class
  made = Array.new(4) { HNAME.new }
  p made.map(&:frozen?)
  made[0].NAME_shut
  p made[0].NAME_shut.equal?(made[0])
  made[1].freeze
  made[2].NAME_later { GC.start }
  GC.start
  p made.map(&:frozen?), made.map { |one| shut { one.NAME_count = 1 } }
  p made.map { |one| shut { one.instance_variable_set(:@one, 1) } }
  p made.map { |one| [one.dup, one.clone, one.clone(freeze: false)].map(&:frozen?) }
  box = ->(one) { Object.new.tap { |made| made.instance_variable_set(:@one, one) } }
  p Ractor.make_shareable(box[box["a".dup]]).frozen?, (Ractor.make_shareable(box[made[0]]) rescue $!.class)
  child = Class.new(HNAME).new.NAME_shut
  p child.frozen?, shut { child.NAME_count = 1 }
RUBY
  #include <ruby.h>
  static const rb_data_type_t NAME_type = { "NAME", { NULL, RUBY_DEFAULT_FREE } };
  static VALUE NAME_make(VALUE klass) { long *place; return TypedData_Make_Struct(klass, long, &NAME_type, place); }
  static VALUE NAME_close(VALUE self) { return rb_obj_freeze(self); }
  static VALUE NAME_later(VALUE self) { rb_obj_freeze(self); rb_yield(self); return self; }
  static VALUE NAME_set(VALUE self, VALUE to) { long *place; rb_check_frozen(self); TypedData_Get_Struct(self, long, &NAME_type, place); *place = NUM2LONG(to); return to; }
  void Init_NAME(void)
  {
    VALUE klass = rb_define_class("HNAME", rb_cObject);
    rb_define_alloc_func(klass, NAME_make);
    rb_define_method(klass, "NAME_shut", NAME_close, 0);
    rb_define_method(klass, "NAME_later", NAME_later, 0);
    rb_define_method(klass, "NAME_count=", NAME_set, 1);
  }
C
