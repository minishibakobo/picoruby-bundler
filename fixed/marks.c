#include "ruby/ruby.h"

VALUE mark_nil(void) { return Qnil; }
VALUE mark_true(void) { return Qtrue; }
VALUE mark_false(void) { return Qfalse; }
VALUE mark_undef(void) { return Qundef; }
VALUE mark_one(void) { return INT2FIX(1); }
VALUE mark_many(void) { return INT2FIX(1000); }
VALUE mark_kind(void) { return ~(VALUE)0 << RUBY_FL_USHIFT; }
VALUE mark_word(void) { return sizeof(VALUE); }
