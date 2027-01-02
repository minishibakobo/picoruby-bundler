#include <mruby.h>
#include <stddef.h>
#include <string.h>

#include "regex_engine.h"

typedef uint32_t OnigCodePoint;
typedef unsigned char UChar;
#define USE_UNICODE_PROPERTIES
#define USE_UNICODE_AGE_PROPERTIES
#include "name2ctype.h"

static int
property_number(const char *name, size_t n)
{
  UChar key[MAX_WORD_LENGTH + 1];
  unsigned int len = 0;
  for (size_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)name[i];
    if (c == ' ' || c == '-' || c == '_') continue;
    if (c >= 0x80 || len >= MAX_WORD_LENGTH) return -1;
    key[len++] = (c >= 'A' && c <= 'Z') ? c + ('a' - 'A') : c;
  }
  key[len] = 0;
  return uniname2ctype(key, len);
}

static bool
property_all(const char *name, size_t n, regex_range_fn add, void *ctx)
{
  int number = property_number(name, n);
  if (number < 0) return false;
  const OnigCodePoint *range = CodeRanges[number];
  for (OnigCodePoint i = 0; i < range[0]; i++) add(ctx, range[1 + i * 2], range[2 + i * 2]);
  return true;
}

void
mrb_picoruby_regexp_property_gem_init(mrb_state *mrb)
{
  (void)mrb;
  regex_set_property(property_all);
}

void
mrb_picoruby_regexp_property_gem_final(mrb_state *mrb)
{
  (void)mrb;
}
