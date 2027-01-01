require_relative "case"

Case.same("C learns whether an object responds as Ruby does, private methods only when it asks for them", <<~'RUBY', <<~C)
  require "delegate"
  plain = Class.new { def NAME_shown = 1; private def NAME_hidden = 2; protected def NAME_half = 3 }
  inner = plain.new
  [inner, SimpleDelegator.new(inner), Class.new(BasicObject) { def NAME_shown = 1 }.new].each do |one|
    p %i[NAME_shown NAME_hidden NAME_half NAME_none].map { |name| [NAME(one, name, false), NAME(one, name, true)] }
  end
RUBY
  #include <ruby.h>
  static VALUE NAME_asks(VALUE self, VALUE one, VALUE name, VALUE whole) { return rb_obj_respond_to(one, SYM2ID(name), RTEST(whole)) ? Qtrue : Qfalse; }
  void Init_NAME(void) { rb_define_global_function("NAME", NAME_asks, 3); }
C

Case.same("C calls a method when there is one, a private one and one that is handed on as well", <<~'RUBY', <<~C)
  require "delegate"
  plain = Class.new { private def NAME_hidden = :hidden; def NAME_shown = :shown }
  inner = plain.new
  [inner, SimpleDelegator.new(inner), 1, nil].each do |one|
    p %i[NAME_shown NAME_hidden NAME_none].map { |name| NAME(one, name) }
  end
  p [[1, [plain.new]]].flatten.size, Array(SimpleDelegator.new([1, 2]))
RUBY
  #include <ruby.h>
  static VALUE NAME_calls(VALUE self, VALUE one, VALUE name) { VALUE made = rb_check_funcall(one, SYM2ID(name), 0, NULL); return RB_UNDEF_P(made) ? ID2SYM(rb_intern("nothing")) : made; }
  void Init_NAME(void) { rb_define_global_function("NAME", NAME_calls, 2); }
C
