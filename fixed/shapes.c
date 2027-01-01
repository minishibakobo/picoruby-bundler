#include "ruby/ruby.h"

void empty(void) { RUBY_ASSERT(0); }
void flagged(VALUE any_kept, VALUE any_flag) { FL_SET_RAW(any_kept, any_flag); }
void hidden(VALUE any_kept) { rb_obj_hide(any_kept); }
void put(VALUE any_self, VALUE rest_flag) { FL_SET_RAW(any_self, rest_flag); }
