#include <errno.h>
#include <iconv.h>
#include <mruby.h>
#include <mruby/array.h>
#include <mruby/string.h>

static mrb_value
encoding_iconv(mrb_state *mrb, mrb_value self)
{
  mrb_value text;
  const char *to, *from;
  mrb_get_args(mrb, "Szz", &text, &to, &from);
  mrb_value out = mrb_str_new_capa(mrb, RSTRING_LEN(text) * 4 + 64);
  mrb_int room = RSTRING_LEN(text) * 4 + 64;
  mrb_str_resize(mrb, out, room);
  iconv_t cd = iconv_open(to, from);
  if (cd == (iconv_t)-1) return mrb_assoc_new(mrb, mrb_nil_value(), mrb_nil_value());
  char *in = RSTRING_PTR(text), *put = RSTRING_PTR(out);
  size_t left = (size_t)RSTRING_LEN(text), space = (size_t)room;
  size_t done = iconv(cd, &in, &left, &put, &space);
  int why = errno;
  if (done != (size_t)-1) iconv(cd, NULL, NULL, &put, &space);
  iconv_close(cd);
  mrb_str_resize(mrb, out, room - (mrb_int)space);
  mrb_value all[3];
  all[0] = out;
  all[1] = mrb_fixnum_value(in - RSTRING_PTR(text));
  all[2] = done != (size_t)-1 ? mrb_nil_value() : mrb_fixnum_value(why == EINVAL ? (mrb_int)left : 1);
  return mrb_ary_new_from_values(mrb, 3, all);
}

void
mrb_picoruby_encoding_iconv_gem_init(mrb_state *mrb)
{
  mrb_define_module_function(mrb, mrb_module_get(mrb, "Encoding"), "__iconv", encoding_iconv, MRB_ARGS_REQ(3));
}

void
mrb_picoruby_encoding_iconv_gem_final(mrb_state *mrb)
{
  (void)mrb;
}
