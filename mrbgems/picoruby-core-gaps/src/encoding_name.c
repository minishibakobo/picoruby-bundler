#include <stdbool.h>

#include <mruby.h>
#include <mruby/class.h>
#include <mruby/internal.h>
#include <mruby/presym.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include "../include/core_gaps.h"

#define NAME mrb_intern_lit(mrb, "__encoding_name")

static mrb_value
name_of(mrb_state *mrb, struct RString *string)
{
  return RSTR_BINARY_P(string) && string->flags & MRB_FL_HAS_GIV ? mrb_iv_get(mrb, mrb_obj_value(string), NAME) : mrb_nil_value();
}

static void
set_name(mrb_state *mrb, struct RString *string, mrb_value name)
{
  if (!mrb_nil_p(name)) mrb_iv_set(mrb, mrb_obj_value(string), NAME, name);
  else if (string->flags & MRB_FL_HAS_GIV) mrb_iv_remove(mrb, mrb_obj_value(string), NAME);
}

static mrb_value
string_encoding_name(mrb_state *mrb, mrb_value self)
{
  return name_of(mrb, mrb_str_ptr(self));
}

static mrb_value
string_force_encoding(mrb_state *mrb, mrb_value self)
{
  mrb_value encoding;
  mrb_get_args(mrb, "S", &encoding);
  mrb_check_frozen_value(mrb, self);
  bool utf8 = MRB_STR_CASECMP_P(encoding, "UTF-8");
  mrb_value name = mrb_nil_value();
  if (!utf8 && !MRB_STR_CASECMP_P(encoding, "ASCII-8BIT") && !MRB_STR_CASECMP_P(encoding, "BINARY")) {
    name = mrb_funcall_id(mrb, mrb_obj_value(mrb_module_get_id(mrb, MRB_SYM(Encoding))), MRB_SYM(find), 1, encoding);
    utf8 = mrb_nil_p(name) || MRB_STR_CASECMP_P(name, "UTF-8");
    if (utf8 || MRB_STR_CASECMP_P(name, "ASCII-8BIT")) name = mrb_nil_value();
  }
  RSTR_ENCODING_SET(mrb_str_ptr(self), utf8 ? MRB_STR_ENCODING_UTF8 : MRB_STR_ENCODING_BINARY);
  set_name(mrb, mrb_str_ptr(self), name);
  return self;
}

void
core_gaps_encoding_name_init(mrb_state *mrb)
{
  mrb_define_method(mrb, mrb->string_class, "__encoding_name", string_encoding_name, MRB_ARGS_NONE());
  mrb_define_method(mrb, mrb->string_class, "force_encoding", string_force_encoding, MRB_ARGS_REQ(1));
}
