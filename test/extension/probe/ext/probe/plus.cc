#include <ruby.h>
#include <ruby/encoding.h>
#include <string>

static VALUE plus(VALUE self, VALUE texts) {
  std::string joined;
  for (long i = 0; i < RARRAY_LEN(texts); i++) {
    VALUE text = RARRAY_AREF(texts, i);
    joined.append(RSTRING_PTR(text), RSTRING_LEN(text));
  }
  VALUE result = rb_str_new(joined.data(), joined.size());
  RB_ENCODING_SET(result, rb_utf8_encindex());
  RARRAY_ASET(texts, 0, result);
  return rb_ary_new_from_args(3, texts, LONG2NUM(RARRAY_CONST_PTR(texts)[0] == result), INT2FIX(RB_BUILTIN_TYPE(result) == T_STRING));
}

extern "C" void Init_plus(VALUE probe) {
  rb_define_singleton_method(probe, "plus", plus, 1);
}
