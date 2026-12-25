#ifndef CORE_GAPS_H
#define CORE_GAPS_H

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
mrb_bool core_gaps_missing_p(mrb_state *mrb, mrb_value object);

mrb_func_t core_gaps_replace_function(mrb_state *mrb, struct RClass *owner, mrb_sym name, mrb_func_t function, mrb_aspec aspec);
void core_gaps_script_visibility_init(mrb_state *mrb);
void core_gaps_match_scope_init(mrb_state *mrb);
void core_gaps_global_alias_init(mrb_state *mrb);

#endif
