#include <string.h>
#include <mruby.h>
#include <mruby/class.h>
#include <mruby/internal.h>
#include <mruby/proc.h>
#include <mruby/string.h>
#include "core_gaps.h"

static mrb_bool
enumerating_frame_p(mrb_state *mrb, const mrb_callinfo *ci)
{
  if (!ci->proc || MRB_PROC_CFUNC_P(ci->proc)) return TRUE;
  struct RClass *owner = MRB_PROC_TARGET_CLASS(ci->proc);
  if (!owner) return FALSE;
  const char *name = mrb_class_name(mrb, owner);
  return name && (strcmp(name, "Enumerable") == 0 || strcmp(name, "Enumerator") == 0 || strncmp(name, "Enumerator::", 12) == 0);
}

static mrb_value
publish_match(mrb_state *mrb, mrb_value self)
{
  mrb_value match = mrb_get_arg1(mrb);
  mrb_callinfo *current = mrb->c->ci, *target = current;
  while (target > mrb->c->cibase && enumerating_frame_p(mrb, target)) target--;
  mrb_bool disabled = mrb->gc.disabled;
  mrb->gc.disabled = TRUE;
  mrb->c->ci = target;
  mrb_vm_svar_set(mrb, MRB_SVAR_BACKREF, match);
  mrb->c->ci = current;
  mrb->gc.disabled = disabled;
  return match;
}

void
core_gaps_match_scope_init(mrb_state *mrb)
{
  mrb_define_private_method(mrb, mrb_class_get(mrb, "Enumerator"), "__publish_match", publish_match, MRB_ARGS_REQ(1));
}
