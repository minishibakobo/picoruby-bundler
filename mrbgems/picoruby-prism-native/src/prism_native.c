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
prism_native_version(mrb_state *mrb, mrb_value self)
{
  return mrb_str_new_cstr(mrb, pm_version());
}

static mrb_value
prism_native_parse(mrb_state *mrb, mrb_value self)
{
  return serialize(mrb, pm_serialize_parse);
}

static mrb_value
prism_native_parse_comments(mrb_state *mrb, mrb_value self)
{
  return serialize(mrb, pm_serialize_parse_comments);
}

static mrb_value
prism_native_lex(mrb_state *mrb, mrb_value self)
{
  return serialize(mrb, pm_serialize_lex);
}

static mrb_value
prism_native_parse_lex(mrb_state *mrb, mrb_value self)
{
  return serialize(mrb, pm_serialize_parse_lex);
}

static mrb_value
prism_native_parse_success_p(mrb_state *mrb, mrb_value self)
{
  mrb_value source, options;
  mrb_get_args(mrb, "SS", &source, &options);
  source = terminated_copy(mrb, source);
  options = terminated_copy(mrb, options);

  mrb_state *saved = global_mrb;
  global_mrb = mrb;
  bool success = pm_serialize_parse_success_p((const uint8_t *)RSTRING_PTR(source), (size_t)RSTRING_LEN(source), RSTRING_PTR(options));
  global_mrb = saved;
  return mrb_bool_value(success);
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

static mrb_value
prism_native_string_query(mrb_state *mrb, mrb_value self)
{
  mrb_sym kind;
  mrb_value string;
  const char *encoding_name;
  mrb_get_args(mrb, "nSz", &kind, &string, &encoding_name);
  string = terminated_copy(mrb, string);

  const uint8_t *source = (const uint8_t *)RSTRING_PTR(string);
  size_t length = (size_t)RSTRING_LEN(string);
  pm_string_query_t result;

  if (kind == mrb_intern_lit(mrb, "local")) {
    result = pm_string_query_local(source, length, encoding_name);
  }
  else if (kind == mrb_intern_lit(mrb, "constant")) {
    result = pm_string_query_constant(source, length, encoding_name);
  }
  else if (kind == mrb_intern_lit(mrb, "method_name")) {
    result = pm_string_query_method_name(source, length, encoding_name);
  }
  else if (kind == mrb_intern_lit(mrb, "keyword")) {
    result = pm_string_query_keyword(source, length, encoding_name);
  }
  else {
    mrb_raise(mrb, E_ARGUMENT_ERROR, "unknown string query kind");
  }
  return mrb_fixnum_value((mrb_int)result);
}

struct global_variables {
  mrb_state *mrb;
  mrb_value found;
  const char *source;
  const uint8_t *alias;
  mrb_sym next_role;
};

static void
global_variables_token(pm_parser_t *parser, pm_token_t *token, void *data)
{
  struct global_variables *variables = (struct global_variables *)data;
  mrb_state *mrb = variables->mrb;
  mrb_sym role = variables->next_role;
  variables->next_role = MRB_SYM(variable);
  switch (token->type) {
  case PM_TOKEN_KEYWORD_ALIAS:
    variables->alias = token->start;
    variables->next_role = MRB_SYM(alias);
    break;
  case PM_TOKEN_SYMBOL_BEGIN:
    variables->next_role = MRB_SYM(symbol);
    break;
  case PM_TOKEN_GLOBAL_VARIABLE:
  case PM_TOKEN_BACK_REFERENCE: {
    int arena = mrb_gc_arena_save(mrb);
    const uint8_t *start = role == MRB_SYM(alias) ? variables->alias : token->start;
    mrb_value entry[4] = {
      mrb_symbol_value(role),
      mrb_str_new(mrb, (const char *)token->start, token->end - token->start),
      mrb_fixnum_value((const char *)start - variables->source),
      mrb_fixnum_value((const char *)token->end - variables->source)
    };
    mrb_ary_push(mrb, variables->found, mrb_ary_new_from_values(mrb, 4, entry));
    mrb_gc_arena_restore(mrb, arena);
    if (role == MRB_SYM(alias)) variables->next_role = MRB_SYM(original);
    break;
  }
  default:
    break;
  }
}

static mrb_value
prism_native_global_variable_tokens(mrb_state *mrb, mrb_value self)
{
  mrb_value source;
  mrb_get_args(mrb, "S", &source);
  source = terminated_copy(mrb, source);
  struct global_variables variables = { mrb, mrb_ary_new(mrb), RSTRING_PTR(source), NULL, MRB_SYM(variable) };

  mrb_state *saved = global_mrb;
  global_mrb = mrb;
  pm_arena_t *arena = pm_arena_new();
  pm_parser_t *parser = pm_parser_new(arena, (const uint8_t *)RSTRING_PTR(source), (size_t)RSTRING_LEN(source), NULL);
  pm_parser_lex_callback_set(parser, global_variables_token, &variables);
  pm_parse(parser);
  pm_parser_free(parser);
  pm_arena_free(arena);
  global_mrb = saved;
  return variables.found;
}

void
mrb_picoruby_prism_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "PrismNative");
  mrb_define_module_function(mrb, module, "version", prism_native_version, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "parse", prism_native_parse, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "parse_comments", prism_native_parse_comments, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "lex", prism_native_lex, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "parse_lex", prism_native_parse_lex, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "parse_success?", prism_native_parse_success_p, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "parse_errors_format", prism_native_parse_errors_format, MRB_ARGS_REQ(3));
  mrb_define_module_function(mrb, module, "global_variable_tokens", prism_native_global_variable_tokens, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "string_query", prism_native_string_query, MRB_ARGS_REQ(3));
}

void
mrb_picoruby_prism_native_gem_final(mrb_state *mrb)
{
}
