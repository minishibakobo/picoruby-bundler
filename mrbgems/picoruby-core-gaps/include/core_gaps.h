#ifndef CORE_GAPS_H
#define CORE_GAPS_H

#include <stdarg.h>

#include <mruby.h>
#include <mruby/hash.h>
#include <mruby/irep.h>

#define HASH_IS_KEYWORDS (1 << 16)
#define IREP_MARKS_KEYWORDS (1 << 6)

#define core_gaps_numeric_p(object) (mrb_integer_p(object) || mrb_float_p(object) || mrb_bigint_p(object))

mrb_value core_gaps_to_ary(mrb_state *mrb, mrb_value object);
mrb_value core_gaps_to_hash(mrb_state *mrb, mrb_value object);
mrb_value core_gaps_passed_keywords(mrb_state *mrb, mrb_value *arguments);
mrb_bool core_gaps_rescue_p(mrb_state *mrb, mrb_value exception, struct RClass *matcher);
mrb_bool core_gaps_str_equal_p(mrb_state *mrb, mrb_value string, mrb_value object);
mrb_int core_gaps_cmp(mrb_state *mrb, mrb_value number, mrb_value object);
const mrb_value *core_gaps_convert_argument(mrb_state *mrb, const mrb_value *argv, mrb_int at, enum mrb_vtype type);

static inline mrb_bool
core_gaps_argument_p(mrb_value value, enum mrb_vtype type)
{
  return type == MRB_TT_INTEGER ? mrb_type(value) == type || mrb_type(value) == MRB_TT_FLOAT || mrb_type(value) == MRB_TT_BIGINT || mrb_nil_p(value) : mrb_type(value) == type;
}

static inline void
core_gaps_keywords_to_argument(mrb_state *mrb)
{
  const mrb_value *arguments;
  mrb_int count;
  if (mrb->c->ci->kw) mrb_get_args(mrb, "*!", &arguments, &count);
}

#define CORE_GAPS_ENCODING_NAMED(s1, s2) (((s1)->flags | (s2)->flags) & MRB_FL_HAS_GIV)
#define CORE_GAPS_COPY_ENCODING_NAME(to, from) do { if (CORE_GAPS_ENCODING_NAMED(to, from)) core_gaps_set_encoding_name(mrb, to, core_gaps_encoding_name(mrb, from)); } while (0)

struct RString;

mrb_value core_gaps_encoding_name(mrb_state *mrb, struct RString *string);
void core_gaps_set_encoding_name(mrb_state *mrb, struct RString *string, mrb_value name);
mrb_bool core_gaps_same_encoding_p(mrb_state *mrb, struct RString *string, struct RString *other);
mrb_bool core_gaps_ascii_compatible_p(mrb_value name);
mrb_value core_gaps_join(mrb_state *mrb, struct RString *to, struct RString *head, struct RString *tail);

mrb_value core_gaps_frozen_text(mrb_state *mrb, const mrb_irep_pool *literal);

mrb_bool core_gaps_missing_p(mrb_state *mrb, mrb_value object);

mrb_func_t core_gaps_replace_function(mrb_state *mrb, struct RClass *owner, mrb_sym name, mrb_func_t function, mrb_aspec aspec);
void core_gaps_script_visibility_init(mrb_state *mrb);
void core_gaps_match_scope_init(mrb_state *mrb);
void core_gaps_global_alias_init(mrb_state *mrb);
void core_gaps_messages_init(mrb_state *mrb);

const char *core_gaps_wording(const char *format);
mrb_value core_gaps_shown(mrb_state *mrb, mrb_value object);
mrb_value core_gaps_described(mrb_state *mrb, mrb_value object);
mrb_float core_gaps_operand(mrb_state *mrb, mrb_value operand, const char *receiver);
mrb_value core_gaps_missing_keywords(mrb_state *mrb, const mrb_irep *irep, mrb_sym first);
mrb_value core_gaps_unknown_keywords(mrb_state *mrb, mrb_value keywords);
mrb_value core_gaps_with_required_keywords(mrb_state *mrb, mrb_value text);

#endif
