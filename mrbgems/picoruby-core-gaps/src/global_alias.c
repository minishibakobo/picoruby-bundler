#include <mruby.h>
#include <mruby/error.h>
#include <mruby/internal.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include "core_gaps.h"

#define ALIASES_MAX 128

static struct { mrb_sym name, original; } aliases[ALIASES_MAX];
static int aliases_count;

static mrb_value
read_original(mrb_state *mrb, int index)
{
  mrb_sym original = aliases[index].original;
  const char *name = mrb_sym_name(mrb, original);
  const char *part = strchr("&`'+", name[1]);
  if (!part || name[1] == '\0' || name[2] != '\0') return mrb_gv_get(mrb, original);
  mrb_value match = mrb_gv_get(mrb, mrb_intern_lit(mrb, "$~"));
  if (mrb_nil_p(match)) return match;
  if (*part == '&') return mrb_funcall(mrb, match, "[]", 1, mrb_fixnum_value(0));
  return mrb_funcall(mrb, match, *part == '`' ? "pre_match" : *part == '\'' ? "post_match" : "__last_group", 0);
}

#define ACCESSORS(index) \
  static mrb_value get_##index(mrb_state *mrb) { return read_original(mrb, 0x##index); } \
  static void set_##index(mrb_state *mrb, mrb_value value) { mrb_gv_set(mrb, aliases[0x##index].original, value); }
#define ENTRY(index) { get_##index, set_##index },
#define ROW(each, tens) \
  each(tens##0) each(tens##1) each(tens##2) each(tens##3) each(tens##4) each(tens##5) each(tens##6) each(tens##7) \
  each(tens##8) each(tens##9) each(tens##a) each(tens##b) each(tens##c) each(tens##d) each(tens##e) each(tens##f)
#define EACH_INDEX(each) ROW(each, 0) ROW(each, 1) ROW(each, 2) ROW(each, 3) ROW(each, 4) ROW(each, 5) ROW(each, 6) ROW(each, 7)

EACH_INDEX(ACCESSORS)

static const struct {
  mrb_value (*get)(mrb_state *);
  void (*set)(mrb_state *, mrb_value);
} accessors[ALIASES_MAX] = { EACH_INDEX(ENTRY) };

static void
alias_global(mrb_state *mrb, mrb_sym name, mrb_sym original)
{
  int index = 0;
  for (int i = 0; i < aliases_count; i++) {
    if (aliases[i].name == original) original = aliases[i].original;
  }
  if (name == original) return;
  while (index < aliases_count && aliases[index].name != name) index++;
  if (index == ALIASES_MAX) mrb_raise(mrb, E_RUNTIME_ERROR, "too many aliases of global variables");
  if (index == aliases_count) aliases_count++;
  aliases[index].name = name;
  aliases[index].original = original;
  mrb_gv_define_virtual(mrb, name, accessors[index].get, accessors[index].set);
}

static mrb_value
kernel_alias_global(mrb_state *mrb, mrb_value self)
{
  mrb_sym name, original;
  mrb_get_args(mrb, "nn", &name, &original);
  alias_global(mrb, name, original);
  return mrb_nil_value();
}

void
core_gaps_global_alias_init(mrb_state *mrb)
{
  static const char *const names[][2] = {
    { "$>", "$stdout" }, { "$PROGRAM_NAME", "$0" }, { "$-I", "$LOAD_PATH" }, { "$-v", "$VERBOSE" },
    { "$-w", "$VERBOSE" }, { "$-d", "$DEBUG" }, { "$-0", "$/" }, { "$-F", "$;" }
  };
  aliases_count = 0;
  for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) alias_global(mrb, mrb_intern_cstr(mrb, names[i][0]), mrb_intern_cstr(mrb, names[i][1]));
  mrb_define_private_method(mrb, mrb->kernel_module, "__alias_global_variable", kernel_alias_global, MRB_ARGS_REQ(2));
}
