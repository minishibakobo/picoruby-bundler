#include <string.h>

#include <mruby.h>
#include <mruby/class.h>
#include <mruby/error.h>
#include <mruby/internal.h>
#include <mruby/presym.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include "../include/core_gaps.h"

#define NAME mrb_intern_lit(mrb, "__encoding_name")

mrb_value
core_gaps_encoding_name(mrb_state *mrb, struct RString *string)
{
  return RSTR_BINARY_P(string) && string->flags & MRB_FL_HAS_GIV ? mrb_iv_get(mrb, mrb_obj_value(string), NAME) : mrb_nil_value();
}

void
core_gaps_set_encoding_name(mrb_state *mrb, struct RString *string, mrb_value name)
{
  if (!mrb_nil_p(name)) mrb_iv_set(mrb, mrb_obj_value(string), NAME, name);
  else if (string->flags & MRB_FL_HAS_GIV) mrb_iv_remove(mrb, mrb_obj_value(string), NAME);
}

static mrb_bool
ascii_only(struct RString *string)
{
  for (mrb_int i = 0; i < RSTR_LEN(string); i++) {
    if (RSTR_PTR(string)[i] & 0x80) return FALSE;
  }
  return TRUE;
}

mrb_bool
core_gaps_ascii_compatible_p(mrb_value name)
{
  static const char *const incompatible[] = {"UTF-16", "UTF-32", "ISO-2022-JP", "CP5022", "IBM037"};
  if (mrb_nil_p(name)) return TRUE;
  for (size_t i = 0; i < sizeof(incompatible) / sizeof(*incompatible); i++) {
    if (strncmp(RSTRING_PTR(name), incompatible[i], strlen(incompatible[i])) == 0) return FALSE;
  }
  return TRUE;
}

mrb_bool
core_gaps_same_encoding_p(mrb_state *mrb, struct RString *string, struct RString *other)
{
  if (RSTR_BINARY_P(string) == RSTR_BINARY_P(other) && !CORE_GAPS_ENCODING_NAMED(string, other)) return TRUE;
  mrb_value name = core_gaps_encoding_name(mrb, string), other_name = core_gaps_encoding_name(mrb, other);
  if (RSTR_LEN(string) == 0) return TRUE;
  if (ascii_only(string) && core_gaps_ascii_compatible_p(name) && core_gaps_ascii_compatible_p(other_name)) return TRUE;
  if (RSTR_BINARY_P(string) != RSTR_BINARY_P(other)) return FALSE;
  if (mrb_nil_p(name) || mrb_nil_p(other_name)) return mrb_nil_p(name) && mrb_nil_p(other_name);
  return RSTRING_LEN(name) == RSTRING_LEN(other_name) && memcmp(RSTRING_PTR(name), RSTRING_PTR(other_name), RSTRING_LEN(name)) == 0;
}

static const char *
shown_encoding(struct RString *string, mrb_value name)
{
  return !mrb_nil_p(name) ? RSTRING_PTR(name) : RSTR_BINARY_P(string) ? "BINARY (ASCII-8BIT)" : "UTF-8";
}

mrb_value
core_gaps_join(mrb_state *mrb, struct RString *to, struct RString *head, struct RString *tail)
{
  mrb_value name = core_gaps_encoding_name(mrb, head), other = core_gaps_encoding_name(mrb, tail);
  mrb_bool binary = RSTR_BINARY_P(head);
  mrb_bool same = mrb_nil_p(name) || mrb_nil_p(other) ? mrb_nil_p(name) && mrb_nil_p(other) && binary == RSTR_BINARY_P(tail) : mrb_str_equal(mrb, name, other);
  mrb_bool head_plain = RSTR_LEN(head) == 0 || (core_gaps_ascii_compatible_p(name) && ascii_only(head));
  mrb_bool tail_plain = RSTR_LEN(tail) == 0 || (core_gaps_ascii_compatible_p(other) && ascii_only(tail));
  if (!same && RSTR_LEN(tail) > 0 && (!tail_plain || !core_gaps_ascii_compatible_p(name))) {
    if (!(head_plain && (RSTR_LEN(head) == 0 || core_gaps_ascii_compatible_p(other)))) {
      if (!mrb_nil_p(name) || !mrb_nil_p(other)) {
        mrb_raisef(mrb, mrb_class_get_under_id(mrb, mrb_module_get_id(mrb, MRB_SYM(Encoding)), MRB_SYM(CompatibilityError)), "incompatible character encodings: %s and %s", shown_encoding(head, name), shown_encoding(tail, other));
      }
      binary = TRUE;
    }
    else {
      binary = RSTR_BINARY_P(tail);
      name = other;
    }
  }
  mrb_value result = mrb_obj_value(to);
  if (to != head) mrb_str_cat(mrb, result, RSTR_PTR(head), RSTR_LEN(head));
  else mrb_str_modify(mrb, to);
  mrb_str_cat(mrb, result, RSTR_PTR(tail), RSTR_LEN(tail));
  RSTR_ENCODING_SET(to, binary ? MRB_STR_ENCODING_BINARY : MRB_STR_ENCODING_UTF8);
  core_gaps_set_encoding_name(mrb, to, name);
  return result;
}
