#include <mruby.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include "cruby_api.h"

void Init_herb(void);

static mrb_value
herb_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_herb);
  return mrb_true_value();
}

void
mrb_picoruby_herb_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "HerbNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, HERB_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", herb_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_herb_native_gem_final(mrb_state *mrb)
{
}
