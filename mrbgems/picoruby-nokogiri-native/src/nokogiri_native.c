#include <mruby.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include "cruby_api.h"

void Init_nokogiri(void);

static mrb_value
nokogiri_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_nokogiri);
  return mrb_true_value();
}

void
mrb_picoruby_nokogiri_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "NokogiriNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, NOKOGIRI_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", nokogiri_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_nokogiri_native_gem_final(mrb_state *mrb)
{
}
