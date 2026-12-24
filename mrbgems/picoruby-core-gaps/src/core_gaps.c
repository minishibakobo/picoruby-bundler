#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/presym.h>
#include <mruby/proc.h>

static mrb_value
to_array(mrb_state *mrb, mrb_value object)
{
  if (mrb_array_p(object) || mrb_immediate_p(object) || mrb_string_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_ary))) return object;
  mrb_value array = mrb_funcall_argv(mrb, object, MRB_SYM(to_ary), 0, NULL);
  return mrb_nil_p(array) ? object : mrb_ensure_array_type(mrb, array);
}

static mrb_value
array_with_to_ary(mrb_state *mrb, mrb_value self, mrb_sym method)
{
  const mrb_value *arguments;
  mrb_int count;
  mrb_get_args(mrb, "*", &arguments, &count);
  mrb_value converted = mrb_ary_new_from_values(mrb, count, arguments);
  for (mrb_int i = 0; i < count; i++) mrb_ary_set(mrb, converted, i, to_array(mrb, RARRAY_PTR(converted)[i]));
  return mrb_funcall_argv(mrb, self, method, count, RARRAY_PTR(converted));
}

#define ARRAY_ARGUMENT_METHODS(each) \
  each(plus, MRB_OPSYM(add), MRB_ARGS_REQ(1)) \
  each(minus, MRB_OPSYM(sub), MRB_ARGS_REQ(1)) \
  each(or, MRB_OPSYM(or), MRB_ARGS_REQ(1)) \
  each(and, MRB_OPSYM(and), MRB_ARGS_REQ(1)) \
  each(replace, MRB_SYM(replace), MRB_ARGS_REQ(1)) \
  each(union, MRB_SYM(union), MRB_ARGS_ANY()) \
  each(difference, MRB_SYM(difference), MRB_ARGS_ANY()) \
  each(intersection, MRB_SYM(intersection), MRB_ARGS_ANY())

#define DEFINE_ARRAY_METHOD(name, symbol, aspec) \
  static mrb_value \
  array_##name(mrb_state *mrb, mrb_value self) \
  { \
    return array_with_to_ary(mrb, self, MRB_SYM(__##name##_array)); \
  }

ARRAY_ARGUMENT_METHODS(DEFINE_ARRAY_METHOD)

static mrb_value
array_concat(mrb_state *mrb, mrb_value self)
{
  const mrb_value *arguments;
  mrb_int count;
  mrb_get_args(mrb, "*", &arguments, &count);
  mrb_value added = mrb_ary_new(mrb);
  for (mrb_int i = 0; i < count; i++) mrb_ary_concat(mrb, added, mrb_ensure_array_type(mrb, to_array(mrb, arguments[i])));
  return mrb_funcall_argv(mrb, self, MRB_SYM(__concat_array), 1, &added);
}

static mrb_bool
flatten_into(mrb_state *mrb, mrb_value result, mrb_value array, mrb_int depth)
{
  mrb_bool converted = FALSE;
  for (mrb_int i = 0; i < RARRAY_LEN(array); i++) {
    mrb_value element = RARRAY_PTR(array)[i];
    int arena = mrb_gc_arena_save(mrb);
    mrb_value inner = depth == 0 ? element : to_array(mrb, element);
    if (depth != 0 && mrb_array_p(inner)) {
      if (!mrb_array_p(element)) converted = TRUE;
      if (flatten_into(mrb, result, inner, depth - 1)) converted = TRUE;
    }
    else {
      mrb_ary_push(mrb, result, element);
    }
    mrb_gc_arena_restore(mrb, arena);
  }
  return converted;
}

static mrb_value
array_flatten(mrb_state *mrb, mrb_value self)
{
  mrb_value depth = mrb_nil_value();
  mrb_get_args(mrb, "|o", &depth);
  mrb_value flat = mrb_funcall_argv(mrb, self, MRB_SYM(__flatten_array), mrb_nil_p(depth) ? 0 : 1, &depth);
  mrb_value result = mrb_ary_new(mrb);
  return flatten_into(mrb, result, self, mrb_nil_p(depth) ? -1 : mrb_as_int(mrb, depth)) ? result : flat;
}

static mrb_value
array_flatten_bang(mrb_state *mrb, mrb_value self)
{
  mrb_value depth = mrb_nil_value();
  mrb_get_args(mrb, "|o", &depth);
  mrb_value result = mrb_ary_new(mrb);
  if (!flatten_into(mrb, result, self, mrb_nil_p(depth) ? -1 : mrb_as_int(mrb, depth))) return mrb_funcall_argv(mrb, self, MRB_SYM_B(__flatten_array), mrb_nil_p(depth) ? 0 : 1, &depth);
  return mrb_ary_replace(mrb, self, result), self;
}

static mrb_value
array_grep(mrb_state *mrb, mrb_value self)
{
  mrb_value pattern, block;
  mrb_get_args(mrb, "o&", &pattern, &block);
  mrb_value found = mrb_ary_new(mrb);
  int arena = mrb_gc_arena_save(mrb);
  for (mrb_int i = 0; i < RARRAY_LEN(self); i++) {
    mrb_value element = RARRAY_PTR(self)[i];
    if (mrb_test(mrb_funcall_argv(mrb, pattern, MRB_OPSYM(eqq), 1, &element))) {
      mrb_ary_push(mrb, found, mrb_nil_p(block) ? element : mrb_yield(mrb, block, element));
    }
    mrb_gc_arena_restore(mrb, arena);
  }
  return found;
}

void
mrb_picoruby_core_gaps_gem_init(mrb_state *mrb)
{
  struct RClass *array = mrb->array_class;
#define REGISTER_ARRAY_METHOD(name, symbol, aspec) \
  mrb_define_alias_id(mrb, array, MRB_SYM(__##name##_array), symbol); \
  mrb_define_method_id(mrb, array, symbol, array_##name, aspec);
  ARRAY_ARGUMENT_METHODS(REGISTER_ARRAY_METHOD)
  mrb_define_alias_id(mrb, array, MRB_SYM(__concat_array), MRB_SYM(concat));
  mrb_define_method_id(mrb, array, MRB_SYM(concat), array_concat, MRB_ARGS_ANY());
  mrb_define_alias_id(mrb, array, MRB_SYM(__flatten_array), MRB_SYM(flatten));
  mrb_define_method_id(mrb, array, MRB_SYM(flatten), array_flatten, MRB_ARGS_OPT(1));
  mrb_define_alias_id(mrb, array, MRB_SYM_B(__flatten_array), MRB_SYM_B(flatten));
  mrb_define_method_id(mrb, array, MRB_SYM_B(flatten), array_flatten_bang, MRB_ARGS_OPT(1));
  mrb_define_method_id(mrb, array, MRB_SYM(grep), array_grep, MRB_ARGS_REQ(1) | MRB_ARGS_BLOCK());
}

void
mrb_picoruby_core_gaps_gem_final(mrb_state *mrb)
{
}
