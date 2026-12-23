#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/presym.h>
#include <mruby/proc.h>

static mrb_value
array_with_to_ary(mrb_state *mrb, mrb_value self, mrb_sym method)
{
  mrb_value other;
  mrb_get_args(mrb, "o", &other);
  if (!mrb_array_p(other) && mrb_respond_to(mrb, other, MRB_SYM(to_ary))) {
    other = mrb_funcall_argv(mrb, other, MRB_SYM(to_ary), 0, NULL);
  }
  return mrb_funcall_argv(mrb, self, method, 1, &other);
}

static mrb_value
array_plus(mrb_state *mrb, mrb_value self)
{
  return array_with_to_ary(mrb, self, MRB_SYM(__plus_array));
}

static mrb_value
array_minus(mrb_state *mrb, mrb_value self)
{
  return array_with_to_ary(mrb, self, MRB_SYM(__minus_array));
}

static mrb_value
array_grep(mrb_state *mrb, mrb_value self)
{
  mrb_value pattern, block;
  mrb_get_args(mrb, "o&", &pattern, &block);
  mrb_value found = mrb_ary_new(mrb);
  int arena = mrb_gc_arena_save(mrb);
  for (mrb_int i = 0; i < RARRAY_LEN(self); i++) {
    mrb_value element = RARRAY_PTR(self)[i];
    if (mrb_test(mrb_funcall_argv(mrb, pattern, MRB_OPSYM(eqq), 1, &element))) {
      mrb_ary_push(mrb, found, mrb_nil_p(block) ? element : mrb_yield(mrb, block, element));
    }
    mrb_gc_arena_restore(mrb, arena);
  }
  return found;
}

void
mrb_picoruby_core_gaps_gem_init(mrb_state *mrb)
{
  struct RClass *array = mrb->array_class;
  mrb_define_alias_id(mrb, array, MRB_SYM(__plus_array), MRB_OPSYM(add));
  mrb_define_method_id(mrb, array, MRB_OPSYM(add), array_plus, MRB_ARGS_REQ(1));
  mrb_define_alias_id(mrb, array, MRB_SYM(__minus_array), MRB_OPSYM(sub));
  mrb_define_method_id(mrb, array, MRB_OPSYM(sub), array_minus, MRB_ARGS_REQ(1));
  mrb_define_method_id(mrb, array, MRB_SYM(grep), array_grep, MRB_ARGS_REQ(1) | MRB_ARGS_BLOCK());
}

void
mrb_picoruby_core_gaps_gem_final(mrb_state *mrb)
{
}
