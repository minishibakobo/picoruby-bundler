#include <string.h>

#include <mruby.h>
#include <mruby/string.h>

#include "cruby_api.h"

#define VERSIONS(each) each(2_18_0) each(2_21_2) each(3_3_2)
#define DECLARE(version) void Init_parser_##version(void); void Init_generator_##version(void);
#define ENTRY(version) { #version, Init_parser_##version, Init_generator_##version },

VERSIONS(DECLARE)

static const struct {
  const char *version;
  void (*parser)(void);
  void (*generator)(void);
} extensions[] = { VERSIONS(ENTRY) };

static mrb_value
json_native_load(mrb_state *mrb, mrb_value self)
{
  const char *name, *version;
  mrb_get_args(mrb, "zz", &name, &version);
  for (size_t i = 0; i < sizeof(extensions) / sizeof(extensions[0]); i++) {
    if (strcmp(extensions[i].version, version) != 0) continue;
    cruby_api_load(mrb, strcmp(name, "parser") == 0 ? extensions[i].parser : extensions[i].generator);
    return mrb_true_value();
  }
  return mrb_false_value();
}

void
mrb_picoruby_json_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "JsonNative");
  mrb_define_module_function(mrb, module, "load", json_native_load, MRB_ARGS_REQ(2));
}

void
mrb_picoruby_json_native_gem_final(mrb_state *mrb)
{
}
