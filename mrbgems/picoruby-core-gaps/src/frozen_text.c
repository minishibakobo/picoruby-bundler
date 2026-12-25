#include <string.h>

#include <mruby.h>
#include <mruby/hash.h>
#include <mruby/irep.h>
#include <mruby/string.h>
#include "../include/core_gaps.h"

#define RECENT_SIZE 4096

static struct {
  const mrb_irep_pool *literal;
  struct RString *string;
} recent[RECENT_SIZE];

static mrb_value texts;

mrb_value
core_gaps_frozen_text(mrb_state *mrb, const mrb_irep_pool *literal)
{
  mrb_int size = literal->tt >> 2;
  const char *bytes = literal->u.str;
  size_t at = ((uintptr_t)literal >> 4) % RECENT_SIZE;
  if (recent[at].literal == literal) {
    struct RString *string = recent[at].string;
    if (RSTR_LEN(string) == size && (RSTR_PTR(string) == bytes || memcmp(RSTR_PTR(string), bytes, size) == 0)) return mrb_obj_value(string);
  }
  if (!mrb_hash_p(texts)) {
    texts = mrb_hash_new(mrb);
    mrb_gc_register(mrb, texts);
  }
  mrb_value text = literal->tt & IREP_TT_SFLAG ? mrb_str_new_static(mrb, bytes, size) : mrb_str_new(mrb, bytes, size);
  mrb_value known = mrb_hash_get(mrb, texts, text);
  if (mrb_nil_p(known)) {
    mrb_obj_freeze(mrb, text);
    mrb_hash_set(mrb, texts, text, text);
    known = text;
  }
  recent[at].literal = literal;
  recent[at].string = mrb_str_ptr(known);
  return known;
}
