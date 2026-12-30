#ifndef CORE_GAPS_H
#define CORE_GAPS_H

#include <mruby.h>
#include <mruby/hash.h>
#include <mruby/irep.h>

#define HASH_IS_KEYWORDS (1 << 16)
#define IREP_MARKS_KEYWORDS (1 << 6)

mrb_value core_gaps_passed_keywords(mrb_state *mrb, mrb_value *arguments);
mrb_bool core_gaps_rescue_p(mrb_state *mrb, mrb_value exception, struct RClass *matcher);
void core_gaps_encoding_name_init(mrb_state *mrb);
mrb_func_t core_gaps_replace_function(mrb_state *mrb, struct RClass *owner, mrb_sym name, mrb_func_t function, mrb_aspec aspec);
void core_gaps_global_alias_init(mrb_state *mrb);

#endif
