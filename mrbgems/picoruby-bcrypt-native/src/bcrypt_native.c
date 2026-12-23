#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

void Init_bcrypt_ext(void);

static mrb_value
bcrypt_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_bcrypt_ext);
  return mrb_true_value();
}

void
mrb_picoruby_bcrypt_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "BcryptNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, BCRYPT_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", bcrypt_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_bcrypt_native_gem_final(mrb_state *mrb)
{
}
