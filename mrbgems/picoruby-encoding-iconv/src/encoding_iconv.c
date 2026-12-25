#include <errno.h>
#include <iconv.h>
#include <stdbool.h>

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/error.h>
#include <mruby/internal.h>
#include <mruby/presym.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include "../../picoruby-core-gaps/include/core_gaps.h"

static void
close_conversion(mrb_state *mrb, void *pointer)
{
  if (pointer) iconv_close((iconv_t)pointer);
}

static const struct mrb_data_type conversion_type = {"Iconv", close_conversion};

static mrb_value
encoding_constant(mrb_state *mrb, mrb_sym name)
{
  return mrb_const_get(mrb, mrb_obj_value(mrb_module_get_id(mrb, MRB_SYM(Encoding))), name);
}

static mrb_value
string_encoding_name(mrb_state *mrb, mrb_value self)
{
  return core_gaps_encoding_name(mrb, mrb_str_ptr(self));
}

static mrb_value
string_encoding(mrb_state *mrb, mrb_value self)
{
  if (!RSTR_BINARY_P(mrb_str_ptr(self))) return encoding_constant(mrb, MRB_SYM(UTF_8));
  mrb_value name = core_gaps_encoding_name(mrb, mrb_str_ptr(self));
  return mrb_nil_p(name) ? encoding_constant(mrb, MRB_SYM(BINARY)) : name;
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
  core_gaps_set_encoding_name(mrb, mrb_str_ptr(self), name);
  return self;
}

static mrb_func_t bytes_ascii_only;

static mrb_value
string_ascii_only(mrb_state *mrb, mrb_value self)
{
  return core_gaps_ascii_compatible_p(core_gaps_encoding_name(mrb, mrb_str_ptr(self))) ? bytes_ascii_only(mrb, self) : mrb_bool_value(RSTRING_LEN(self) == 0);
}

static mrb_value
string_bytes(mrb_state *mrb, mrb_value self)
{
  mrb_value bytes = mrb_str_dup(mrb, self);
  RSTR_ENCODING_SET(mrb_str_ptr(bytes), MRB_STR_ENCODING_BINARY);
  core_gaps_set_encoding_name(mrb, mrb_str_ptr(bytes), mrb_nil_value());
  return bytes;
}

static mrb_value
iconv_run(mrb_state *mrb, mrb_value self)
{
  mrb_value source, block;
  const char *to, *from;
  mrb_get_args(mrb, "Szz&", &source, &to, &from, &block);
  iconv_t conversion = iconv_open(to, from);
  if (conversion == (iconv_t)-1) return mrb_nil_value();
  mrb_value holder = mrb_obj_value(mrb_data_object_alloc(mrb, mrb->object_class, conversion, &conversion_type));
  mrb_value result = mrb_str_new_capa(mrb, RSTRING_LEN(source) + 16);
  RSTR_ENCODING_SET(mrb_str_ptr(result), MRB_STR_ENCODING_BINARY);
  source = mrb_str_dup_frozen(mrb, source);

  char *position = RSTRING_PTR(source);
  size_t left = RSTRING_LEN(source);
  mrb_value inserted = mrb_nil_value();
  size_t skipped = 0;
  bool ending = left == 0;
  int arena = mrb_gc_arena_save(mrb);
  for (;;) {
    char buffer[4096];
    char *output = buffer;
    size_t room = sizeof(buffer);
    bool inserting = !mrb_nil_p(inserted);
    char *extra = inserting ? RSTRING_PTR(inserted) : NULL;
    size_t extra_left = inserting ? RSTRING_LEN(inserted) : 0;
    size_t done = iconv(conversion, inserting ? &extra : ending ? NULL : &position, inserting ? &extra_left : ending ? NULL : &left, &output, &room);
    int error = done == (size_t)-1 ? errno : 0;
    mrb_str_cat(mrb, result, buffer, output - buffer);
    if (error == E2BIG) {
      if (inserting) inserted = mrb_str_new(mrb, extra, extra_left);
      continue;
    }
    if (inserting) {
      if (error) mrb_raise(mrb, E_ARGUMENT_ERROR, "replacement string can't be converted");
      inserted = mrb_nil_value();
      position += skipped;
      left -= skipped;
      ending = left == 0;
      continue;
    }
    if (ending) break;
    if (error == 0) {
      ending = true;
      continue;
    }
    mrb_value answer = mrb_yield_argv(mrb, block, 2, (mrb_value[]){mrb_int_value(mrb, position - RSTRING_PTR(source)), mrb_bool_value(error == EINVAL)});
    mrb_value text = mrb_ary_entry(answer, 0);
    mrb_int skip = mrb_integer(mrb_ary_entry(answer, 1));
    skipped = skip < 1 ? 1 : (size_t)skip > left ? left : (size_t)skip;
    if (mrb_true_p(mrb_ary_entry(answer, 2))) {
      mrb_str_cat_str(mrb, result, text);
      position += skipped;
      left -= skipped;
      ending = left == 0;
    }
    else {
      inserted = text;
    }
    mrb_gc_arena_restore(mrb, arena);
    mrb_gc_protect(mrb, inserted);
  }
  iconv_close(conversion);
  DATA_PTR(holder) = NULL;
  return result;
}

void
mrb_picoruby_encoding_iconv_gem_init(mrb_state *mrb)
{
  struct RClass *string = mrb->string_class;
  mrb_define_method(mrb, string, "encoding", string_encoding, MRB_ARGS_NONE());
  mrb_define_method(mrb, string, "__encoding_name", string_encoding_name, MRB_ARGS_NONE());
  mrb_define_method(mrb, string, "force_encoding", string_force_encoding, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, string, "b", string_bytes, MRB_ARGS_NONE());
  bytes_ascii_only = core_gaps_replace_function(mrb, string, MRB_SYM_Q(ascii_only), string_ascii_only, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, mrb_module_get_id(mrb, MRB_SYM(Encoding)), "__iconv", iconv_run, MRB_ARGS_REQ(3) | MRB_ARGS_BLOCK());
}

void
mrb_picoruby_encoding_iconv_gem_final(mrb_state *mrb)
{
}
