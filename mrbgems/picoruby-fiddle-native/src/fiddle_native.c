#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

#ifdef FIDDLE_NATIVE_VERSION
void Init_fiddle(void);

static mrb_value
fiddle_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_fiddle);
  return mrb_true_value();
}
#endif

void
mrb_picoruby_fiddle_native_gem_init(mrb_state *mrb)
{
#ifdef FIDDLE_NATIVE_VERSION
  struct RClass *module = mrb_define_module(mrb, "FiddleNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, FIDDLE_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", fiddle_native_load, MRB_ARGS_NONE());
#endif
}

void
mrb_picoruby_fiddle_native_gem_final(mrb_state *mrb)
{
}
