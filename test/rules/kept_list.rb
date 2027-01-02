require_relative "case"

Case.same("a number that C keeps as an object lives as long as the Array that it came from", <<~'RUBY')
  list = [-1e100, -1.0, -0.0, 0.0, 1e100, 1.0 / 0.0, 0.0 / 0.0]
  turned = ->(one) { one == 0 ? (1 / one < 0 ? -one : one) : (one.to_r if one.finite?) }
  60.times do
    list.each do |one|
      sprintf("%.20g", one)
      turned.(one)
      60.times { sprintf("%.300f", 0.1) * 4 }
    end
  end
  p list, list.map { |one| sprintf("%g", one) }
RUBY

Case.same("a short Array that C makes stays at the place that C kept when Ruby changes it", <<~'RUBY', <<~'C')
  p NAME { |list| list[3] = 1; list.map(&:to_s) }
RUBY
  #include <ruby.h>
  static VALUE NAME(VALUE self) {
    VALUE list = rb_ary_new_from_args(4, rb_str_new_cstr("a"), INT2FIX(2), INT2FIX(3), INT2FIX(4));
    const VALUE *place = RARRAY_CONST_PTR(list);
    rb_yield(list);
    RARRAY_LEN(list);
    return rb_sprintf("%"PRIsVALUE" %d %d", place[0], FIX2INT(place[1]), FIX2INT(place[2]));
  }
  void Init_NAME(void) { rb_define_global_function("NAME", NAME, 0); }
C
