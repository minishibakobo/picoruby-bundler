#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/presym.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/irep.h>
#include <mruby/proc.h>
#include "../include/core_gaps.h"

mrb_value
core_gaps_passed_keywords(mrb_state *mrb, mrb_value *arguments)
{
  mrb_int length = RARRAY_LEN(*arguments);
  mrb_value last = length > 0 ? RARRAY_PTR(*arguments)[length - 1] : mrb_nil_value();
  if (!mrb_hash_p(last) || !(mrb_hash_ptr(last)->flags & HASH_IS_KEYWORDS)) return mrb_nil_value();
  *arguments = mrb_ary_new_from_values(mrb, length - 1, RARRAY_PTR(*arguments));
  return mrb_hash_dup(mrb, last);
}

mrb_bool
core_gaps_rescue_p(mrb_state *mrb, mrb_value exception, struct RClass *matcher)
{
  struct RClass *owner = mrb_class(mrb, mrb_obj_value(matcher));
  mrb_method_search_vm(mrb, &owner, MRB_OPSYM(eqq));
  if (owner == mrb->module_class) return mrb_obj_is_kind_of(mrb, exception, matcher);
  return mrb_test(mrb_funcall_argv(mrb, mrb_obj_value(matcher), MRB_OPSYM(eqq), 1, &exception));
}

static mrb_value
module_ruby2_keywords(mrb_state *mrb, mrb_value self)
{
  const mrb_value *names;
  mrb_int count;
  mrb_get_args(mrb, "*", &names, &count);
  for (mrb_int i = 0; i < count; i++) {
    struct RClass *owner = mrb_class_ptr(self);
    mrb_method_t method = mrb_method_search_vm(mrb, &owner, mrb_obj_to_sym(mrb, names[i]));
    if (MRB_METHOD_UNDEF_P(method)) mrb_raisef(mrb, E_NAME_ERROR, "undefined method '%v' for %v", names[i], self);
    if (MRB_METHOD_CFUNC_P(method)) continue;
    mrb_irep *irep = (mrb_irep*)MRB_METHOD_PROC(method)->body.irep;
    if (!(irep->flags & MRB_IREP_NO_FREE)) irep->flags |= IREP_MARKS_KEYWORDS;
  }
  return mrb_nil_value();
}

void
mrb_picoruby_core_gaps_gem_init(mrb_state *mrb)
{
  core_gaps_global_alias_init(mrb);
  mrb_define_private_method_id(mrb, mrb->module_class, MRB_SYM(ruby2_keywords), module_ruby2_keywords, MRB_ARGS_ANY());
}

void
mrb_picoruby_core_gaps_gem_final(mrb_state *mrb)
{
}
