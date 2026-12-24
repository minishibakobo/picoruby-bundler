#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

#ifdef FFI_NATIVE_VERSION
void Init_ffi_c(void);

static mrb_value
ffi_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_ffi_c);
  return mrb_true_value();
}
#endif

void
mrb_picoruby_ffi_native_gem_init(mrb_state *mrb)
{
#ifdef FFI_NATIVE_VERSION
  struct RClass *module = mrb_define_module(mrb, "FFINative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, FFI_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", ffi_native_load, MRB_ARGS_NONE());
#endif
}

void
mrb_picoruby_ffi_native_gem_final(mrb_state *mrb)
{
}
