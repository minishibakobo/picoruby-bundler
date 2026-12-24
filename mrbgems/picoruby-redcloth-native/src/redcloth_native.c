#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

void Init_redcloth_scan(void);

static mrb_value
redcloth_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_redcloth_scan);
  return mrb_true_value();
}

void
mrb_picoruby_redcloth_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "RedClothNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, REDCLOTH_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", redcloth_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_redcloth_native_gem_final(mrb_state *mrb)
{
}
