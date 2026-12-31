#include "window.h"
#include "ruby/ruby.h"

VALUE rb_proc_call_with_block_kw(VALUE recv, int argc, const VALUE *argv, VALUE block, int kw) { return rb_funcall_with_block_kw(recv, rb_intern("call"), argc, argv, block, kw); }
VALUE rb_proc_call_with_block(VALUE recv, int argc, const VALUE *argv, VALUE block) { return rb_proc_call_with_block_kw(recv, argc, argv, block, 0); }
VALUE rb_proc_call_kw(VALUE recv, VALUE args, int kw) { return rb_proc_call_with_block_kw(recv, (int)rb_array_len((VALUE)root_view(args, 0)), rb_array_const_ptr((VALUE)root_view(args, 0)), Qnil, kw); }
VALUE rb_proc_call(VALUE recv, VALUE args) { return rb_proc_call_kw(recv, args, 0); }
void rb_obj_call_init_kw(VALUE obj, int argc, const VALUE *argv, int kw) { rb_funcall_passing_block_kw(obj, rb_intern("initialize"), argc, argv, kw); }
void rb_obj_call_init(VALUE obj, int argc, const VALUE *argv) { rb_obj_call_init_kw(obj, argc, argv, rb_keyword_given_p()); }

VALUE rb_catch_obj(VALUE tag, rb_block_call_func_t body, VALUE data) { return rb_block_call(rb_mKernel, rb_intern("catch"), 1, &tag, body, data); }

void
rb_throw_obj(VALUE tag, VALUE value)
{
    VALUE args[2] = {tag, value};
    rb_funcallv(rb_mKernel, rb_intern("throw"), 2, args);
    rb_bug("throw came back");
}
