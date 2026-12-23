#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

void Init_sqlite3_native(void);

static mrb_value
sqlite3_native_load(mrb_state *mrb, mrb_value self)
{
  cruby_api_load(mrb, Init_sqlite3_native);
  return mrb_true_value();
}

void
mrb_picoruby_sqlite3_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "Sqlite3Native");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, SQLITE3_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", sqlite3_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_sqlite3_native_gem_final(mrb_state *mrb)
{
}
