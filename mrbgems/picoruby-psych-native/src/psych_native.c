#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

void Init_psych(void);

static mrb_value
psych_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_psych);
  return mrb_true_value();
}

void
mrb_picoruby_psych_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "PsychNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, PSYCH_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", psych_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_psych_native_gem_final(mrb_state *mrb)
{
}
