#include <string.h>
#include <mruby.h>
#include <mruby/array.h>
#include <mruby/presym.h>
#include <mruby/string.h>

#include "prism/buffer.h"
#include "prism/errors_format.h"
#include "prism/serialize.h"
#include "prism/string_query.h"
#include "prism/version.h"
#include "prism/arena.h"
#include "prism/ast.h"
#include "prism/parser.h"

extern MRC_THREAD_LOCAL mrb_state *global_mrb;

typedef void (*serialize_fn)(pm_buffer_t *buffer, const uint8_t *source, size_t size, const char *data);

static mrb_value
terminated_copy(mrb_state *mrb, mrb_value str)
{
  return mrb_str_new(mrb, RSTRING_PTR(str), RSTRING_LEN(str));
}

static mrb_value
buffer_string(mrb_state *mrb, pm_buffer_t *buffer)
{
  return mrb_str_new(mrb, pm_buffer_value(buffer), pm_buffer_length(buffer));
}

static mrb_value
serialize(mrb_state *mrb, serialize_fn fn)
{
  mrb_value source, options;
  mrb_get_args(mrb, "SS", &source, &options);
  source = terminated_copy(mrb, source);
  options = terminated_copy(mrb, options);

  mrb_state *saved = global_mrb;
  global_mrb = mrb;
  pm_buffer_t *buffer = pm_buffer_new();
  fn(buffer, (const uint8_t *)RSTRING_PTR(source), (size_t)RSTRING_LEN(source), RSTRING_PTR(options));
  mrb_value result = buffer_string(mrb, buffer);
  pm_buffer_free(buffer);
  global_mrb = saved;
  return result;
}

static mrb_value
prism_native_parse_errors_format(mrb_state *mrb, mrb_value self)
{
  mrb_value source, options;
  mrb_int format;
  mrb_get_args(mrb, "SSi", &source, &options, &format);
  source = terminated_copy(mrb, source);
  options = terminated_copy(mrb, options);

  mrb_state *saved = global_mrb;
  global_mrb = mrb;
  pm_buffer_t *buffer = pm_buffer_new();
  int8_t level = pm_serialize_parse_errors_format(buffer, (const uint8_t *)RSTRING_PTR(source), (size_t)RSTRING_LEN(source), RSTRING_PTR(options), (pm_errors_format_type_t)format);
  mrb_value result = mrb_ary_new_capa(mrb, 2);
  mrb_ary_push(mrb, result, mrb_fixnum_value(level));
  mrb_ary_push(mrb, result, buffer_string(mrb, buffer));
  pm_buffer_free(buffer);
  global_mrb = saved;
  return result;
}

void
mrb_picoruby_prism_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "PrismNative");
  mrb_define_module_function(mrb, module, "parse_errors_format", prism_native_parse_errors_format, MRB_ARGS_REQ(3));
}

void
mrb_picoruby_prism_native_gem_final(mrb_state *mrb)
{
}
