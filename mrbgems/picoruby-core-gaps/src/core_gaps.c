#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/presym.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/irep.h>
#include <mruby/proc.h>
#include <mruby/string.h>
#include "../include/core_gaps.h"

mrb_value
core_gaps_to_ary(mrb_state *mrb, mrb_value object)
{
  if (mrb_array_p(object) || mrb_immediate_p(object) || mrb_string_p(object) || mrb_hash_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_ary))) return object;
  mrb_value array = mrb_funcall_argv(mrb, object, MRB_SYM(to_ary), 0, NULL);
  return mrb_nil_p(array) ? object : mrb_ensure_array_type(mrb, array);
}

mrb_value
core_gaps_to_hash(mrb_state *mrb, mrb_value object)
{
  if (mrb_hash_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_hash))) return object;
  return mrb_funcall_argv(mrb, object, MRB_SYM(to_hash), 0, NULL);
}

mrb_value
core_gaps_passed_keywords(mrb_state *mrb, mrb_value *arguments)
{
  mrb_int length = RARRAY_LEN(*arguments);
  mrb_value last = length > 0 ? RARRAY_PTR(*arguments)[length - 1] : mrb_nil_value();
  if (!mrb_hash_p(last) || !(mrb_hash_ptr(last)->flags & HASH_IS_KEYWORDS)) return mrb_nil_value();
  *arguments = mrb_ary_new_from_values(mrb, length - 1, RARRAY_PTR(*arguments));
  return mrb_hash_dup(mrb, last);
}

mrb_bool
core_gaps_rescue_p(mrb_state *mrb, mrb_value exception, struct RClass *matcher)
{
  struct RClass *owner = mrb_class(mrb, mrb_obj_value(matcher));
  mrb_method_search_vm(mrb, &owner, MRB_OPSYM(eqq));
  if (owner == mrb->module_class) return mrb_obj_is_kind_of(mrb, exception, matcher);
  return mrb_test(mrb_funcall_argv(mrb, mrb_obj_value(matcher), MRB_OPSYM(eqq), 1, &exception));
}

mrb_bool
core_gaps_str_equal_p(mrb_state *mrb, mrb_value string, mrb_value object)
{
  if (mrb_string_p(object) || mrb_immediate_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_str))) return mrb_str_equal(mrb, string, object);
  return mrb_test(mrb_funcall_argv(mrb, object, MRB_OPSYM(eq), 1, &string));
}

mrb_int
core_gaps_cmp(mrb_state *mrb, mrb_value number, mrb_value object)
{
  mrb_value result = mrb_funcall_argv(mrb, number, MRB_OPSYM(cmp), 1, &object);
  return mrb_integer_p(result) ? mrb_integer(result) : -2;
}

mrb_bool
core_gaps_missing_p(mrb_state *mrb, mrb_value object)
{
  struct RClass *owner = mrb_class(mrb, object);
  mrb_method_search_vm(mrb, &owner, MRB_SYM(method_missing));
  return owner != mrb_class_get(mrb, "BasicObject");
}

static mrb_value
array_with_to_ary(mrb_state *mrb, mrb_value self, mrb_sym method)
{
  const mrb_value *arguments;
  mrb_int count;
  mrb_get_args(mrb, "*", &arguments, &count);
  mrb_value converted = mrb_ary_new_from_values(mrb, count, arguments);
  for (mrb_int i = 0; i < count; i++) mrb_ary_set(mrb, converted, i, core_gaps_to_ary(mrb, RARRAY_PTR(converted)[i]));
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
  for (mrb_int i = 0; i < count; i++) mrb_ary_concat(mrb, added, mrb_ensure_array_type(mrb, core_gaps_to_ary(mrb, arguments[i])));
  return mrb_funcall_argv(mrb, self, MRB_SYM(__concat_array), 1, &added);
}

static mrb_bool
flatten_into(mrb_state *mrb, mrb_value result, mrb_value array, mrb_int depth)
{
  mrb_bool converted = FALSE;
  for (mrb_int i = 0; i < RARRAY_LEN(array); i++) {
    mrb_value element = RARRAY_PTR(array)[i];
    int arena = mrb_gc_arena_save(mrb);
    mrb_value inner = depth == 0 ? element : core_gaps_to_ary(mrb, element);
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

static mrb_func_t downcase_string, upcase_string;

static mrb_value
string_ascii_case(mrb_state *mrb, mrb_value self, mrb_func_t convert, char first, char last)
{
  mrb_sym option;
  if (mrb_get_args(mrb, "|n", &option) == 0) return convert(mrb, self);
  if (option != MRB_SYM(ascii)) mrb_raisef(mrb, E_ARGUMENT_ERROR, "invalid option: %n", option);
  mrb_value converted = mrb_str_dup(mrb, self);
  mrb_str_modify(mrb, mrb_str_ptr(converted));
  char *bytes = RSTRING_PTR(converted);
  for (mrb_int i = 0; i < RSTRING_LEN(converted); i++) if (bytes[i] >= first && bytes[i] <= last) bytes[i] ^= 0x20;
  return converted;
}

static mrb_value
string_downcase(mrb_state *mrb, mrb_value self)
{
  return string_ascii_case(mrb, self, downcase_string, 'A', 'Z');
}

static mrb_value
string_upcase(mrb_state *mrb, mrb_value self)
{
  return string_ascii_case(mrb, self, upcase_string, 'a', 'z');
}

static mrb_bool
ascii_only(mrb_value string)
{
  for (mrb_int i = 0; i < RSTRING_LEN(string); i++) {
    if (RSTRING_PTR(string)[i] & 0x80) return FALSE;
  }
  return TRUE;
}

static void
take_encoding(mrb_state *mrb, mrb_value string, mrb_value added)
{
  if (RSTR_BINARY_P(mrb_str_ptr(string)) == RSTR_BINARY_P(mrb_str_ptr(added)) || mrb_frozen_p(mrb_str_ptr(string)) || ascii_only(added) || !ascii_only(string)) return;
  mrb_str_modify(mrb, mrb_str_ptr(string));
  RSTR_ENC_COPY(mrb_str_ptr(string), mrb_str_ptr(added));
}

const mrb_value *
core_gaps_convert_argument(mrb_state *mrb, const mrb_value *argv, mrb_int at, enum mrb_vtype type)
{
  mrb_value object = argv[at];
  mrb_sym method = type == MRB_TT_STRING ? MRB_SYM(to_str) : type == MRB_TT_ARRAY ? MRB_SYM(to_ary) : type == MRB_TT_HASH ? MRB_SYM(to_hash) : MRB_SYM(to_int);
  if (!mrb_immediate_p(object) && mrb_respond_to(mrb, object, method)) {
    struct mrb_context *context = mrb->c;
    mrb_bool on_stack = argv >= context->stbase && argv < context->stend;
    ptrdiff_t offset = argv - context->stbase;
    mrb_value converted = mrb_funcall_argv(mrb, object, method, 0, NULL);
    if (!core_gaps_argument_p(converted, type) || mrb_nil_p(converted)) {
      const char *name = type == MRB_TT_STRING ? "String" : type == MRB_TT_ARRAY ? "Array" : type == MRB_TT_HASH ? "Hash" : "Integer";
      mrb_raisef(mrb, E_TYPE_ERROR, "can't convert %T into %s (%T#%n gives %T)", object, name, object, method, converted);
    }
    mrb_gc_protect(mrb, converted);
    if (on_stack) argv = context->stbase + offset;
    ((mrb_value *)argv)[at] = converted;
    return argv;
  }
  switch (type) {
    case MRB_TT_STRING: mrb_ensure_string_type(mrb, object); break;
    case MRB_TT_ARRAY: mrb_ensure_array_type(mrb, object); break;
    case MRB_TT_HASH: mrb_ensure_hash_type(mrb, object); break;
    default: mrb_ensure_int_type(mrb, object); break;
  }
  return argv;
}

static mrb_func_t append_string;

static mrb_value
string_append(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  if (mrb_string_p(object)) {
    if (CORE_GAPS_ENCODING_NAMED(mrb_str_ptr(self), mrb_str_ptr(object))) return mrb_str_cat_str(mrb, self, object);
    take_encoding(mrb, self, object);
  }
  if (mrb_string_p(object) || mrb_integer_p(object)) return append_string(mrb, self);
  if (mrb_nil_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_str))) mrb_raisef(mrb, E_TYPE_ERROR, "no implicit conversion of %s into String", mrb_nil_p(object) ? "nil" : mrb_obj_classname(mrb, object));
  return mrb_str_cat_str(mrb, self, mrb_ensure_string_type(mrb, mrb_funcall_argv(mrb, object, MRB_SYM(to_str), 0, NULL)));
}

mrb_func_t
core_gaps_replace_function(mrb_state *mrb, struct RClass *owner, mrb_sym name, mrb_func_t function, mrb_aspec aspec)
{
  mrb_method_t method = mrb_method_search_vm(mrb, &owner, name);
  mrb_func_t original = MRB_METHOD_CFUNC(method);
  mrb_define_method_id(mrb, owner, name, function, aspec);
  return original;
}

static mrb_value
module_ruby2_keywords(mrb_state *mrb, mrb_value self)
{
  const mrb_value *names;
  mrb_int count;
  mrb_get_args(mrb, "*", &names, &count);
  for (mrb_int i = 0; i < count; i++) {
    struct RClass *owner = mrb_class_ptr(self);
    mrb_method_t method = mrb_method_search_vm(mrb, &owner, mrb_obj_to_sym(mrb, names[i]));
    if (MRB_METHOD_UNDEF_P(method)) mrb_raisef(mrb, E_NAME_ERROR, "undefined method '%v' for %v", names[i], self);
    if (MRB_METHOD_CFUNC_P(method)) continue;
    mrb_irep *irep = (mrb_irep*)MRB_METHOD_PROC(method)->body.irep;
    if (!(irep->flags & MRB_IREP_NO_FREE)) irep->flags |= IREP_MARKS_KEYWORDS;
  }
  return mrb_nil_value();
}

static mrb_value
proc_ruby2_keywords(mrb_state *mrb, mrb_value self)
{
  const struct RProc *proc = mrb_proc_ptr(self);
  if (MRB_PROC_CFUNC_P(proc) || MRB_PROC_ALIAS_P(proc)) return self;
  mrb_irep *irep = (mrb_irep *)proc->body.irep;
  if (!(irep->flags & MRB_IREP_NO_FREE)) irep->flags |= IREP_MARKS_KEYWORDS;
  return self;
}

static mrb_func_t compare_strings, equal_arrays, define_struct;

static mrb_func_t make_struct;

static mrb_value
struct_make(mrb_state *mrb, mrb_value self)
{
  mrb_int count = mrb_get_argc(mrb);
  mrb_value last = !mrb->c->ci->kw && count > 0 ? mrb_get_argv(mrb)[count - 1] : mrb_nil_value();
  if (!mrb_hash_p(last) || !(mrb_hash_ptr(last)->flags & HASH_IS_KEYWORDS)) return make_struct(mrb, self);
  const mrb_value *arguments;
  mrb_value block;
  mrb_get_args(mrb, "*&", &arguments, &count, &block);
  mrb_value parts[] = {mrb_ary_new_from_values(mrb, count - 1, arguments), last};
  return mrb_funcall_with_block(mrb, self, mrb_intern_lit(mrb, "__new_with_keywords"), 2, parts, block);
}

static mrb_value
struct_define(mrb_state *mrb, mrb_value self)
{
  mrb_value defined = define_struct(mrb, self);
  if (mrb_class_p(defined)) make_struct = core_gaps_replace_function(mrb, mrb_singleton_class_ptr(mrb, defined), MRB_SYM(new), struct_make, MRB_ARGS_ANY());
  return defined;
}

static mrb_value
string_compare(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  if (mrb_string_p(object)) {
    mrb_value order = compare_strings(mrb, self);
    if (!mrb_integer_p(order) || mrb_integer(order) != 0 || core_gaps_same_encoding_p(mrb, mrb_str_ptr(self), mrb_str_ptr(object))) return order;
    return mrb_int_value(mrb, RSTR_BINARY_P(mrb_str_ptr(self)) ? -1 : 1);
  }
  if (mrb_immediate_p(object)) return mrb_nil_value();
  if (!mrb_respond_to(mrb, object, MRB_SYM(to_str)) || !mrb_respond_to(mrb, object, MRB_OPSYM(cmp))) return mrb_nil_value();
  mrb_value order = mrb_funcall_argv(mrb, object, MRB_OPSYM(cmp), 1, &self);
  return mrb_integer_p(order) ? mrb_int_value(mrb, -mrb_integer(order)) : mrb_nil_value();
}

static mrb_value
array_equal(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  if (mrb_array_p(object) || mrb_immediate_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_ary))) return equal_arrays(mrb, self);
  return mrb_bool_value(mrb_test(mrb_funcall_argv(mrb, object, MRB_OPSYM(eq), 1, &self)));
}

static mrb_value
update_hash(mrb_state *mrb, mrb_value self)
{
  mrb_int hash, index, element;
  mrb_get_args(mrb, "iii", &hash, &index, &element);
  uint64_t mixed = (uint64_t)element * 0x9e3779b97f4a7c15u;
  mixed = (mixed ^ mixed >> 32 ^ (uint64_t)hash) * 0xff51afd7ed558ccdu;
  return mrb_int_value(mrb, (mrb_int)((mixed ^ mixed >> 32) >> 3));
}

static struct RClass*
copy_link(mrb_state *mrb, struct RClass *copy, struct RClass *link)
{
  copy->super = mrb_class_ptr(mrb_obj_dup(mrb, mrb_obj_value(link)));
  mrb_field_write_barrier(mrb, (struct RBasic*)copy, (struct RBasic*)copy->super);
  return copy->super;
}

static mrb_func_t copy_module;

static mrb_value
module_initialize_copy(mrb_state *mrb, mrb_value self)
{
  copy_module(mrb, self);
  struct RClass *copy = mrb_class_ptr(self);
  struct RClass *original = mrb_class_ptr(mrb_get_arg1(mrb));
  if (!(original->flags & MRB_FL_CLASS_IS_PREPENDED) || copy->super != original->super) return self;
  struct RClass *link = original->super;
  while (!(link->flags & MRB_FL_CLASS_IS_ORIGIN)) {
    copy = copy_link(mrb, copy, link);
    link = link->super;
  }
  struct RClass *origin = copy_link(mrb, copy, link);
  origin->c = mrb_class_ptr(self);
  mrb_field_write_barrier(mrb, (struct RBasic*)origin, (struct RBasic*)origin->c);
  return self;
}

static mrb_value
hash_ruby2_keywords_hash(mrb_state *mrb, mrb_value self)
{
  mrb_value hash;
  mrb_get_args(mrb, "H", &hash);
  hash = mrb_hash_dup(mrb, hash);
  mrb_hash_ptr(hash)->flags |= HASH_IS_KEYWORDS;
  return hash;
}

static mrb_value
hash_ruby2_keywords_hash_p(mrb_state *mrb, mrb_value self)
{
  mrb_value hash;
  mrb_get_args(mrb, "H", &hash);
  return mrb_bool_value((mrb_hash_ptr(hash)->flags & HASH_IS_KEYWORDS) != 0);
}

static mrb_func_t add_string;

static mrb_value
string_add(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  if (mrb_string_p(object) || mrb_immediate_p(object) || !mrb_respond_to(mrb, object, MRB_SYM(to_str))) return add_string(mrb, self);
  return mrb_str_plus(mrb, self, mrb_ensure_string_type(mrb, mrb_funcall_argv(mrb, object, MRB_SYM(to_str), 0, NULL)));
}

static mrb_func_t eval_string;

static mrb_value
kernel_eval(mrb_state *mrb, mrb_value self)
{
  mrb_value *argv = (mrb_value *)mrb_get_argv(mrb);
  if (mrb_get_argc(mrb) != 4 || !mrb_string_p(argv[0]) || !mrb_integer_p(argv[3]) || mrb_integer(argv[3]) != 0) return eval_string(mrb, self);
  const char *source = RSTRING_PTR(argv[0]), *end = source + RSTRING_LEN(argv[0]), *line = source;
  while (line < end && (*line == ' ' || *line == '\t')) line++;
  if (line < end && *line == '#') while (line < end && *line != '\n') line++;
  if (line == end || *line != '\n') return eval_string(mrb, self);
  argv[0] = mrb_str_new(mrb, line + 1, end - line - 1);
  argv[3] = mrb_int_value(mrb, 1);
  return eval_string(mrb, self);
}

static mrb_value
marshal_singleton_p(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  return mrb_bool_value(!mrb_immediate_p(object) && !mrb_float_p(object) && mrb_obj_ptr(object)->c->tt == MRB_TT_SCLASS);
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
  downcase_string = core_gaps_replace_function(mrb, mrb->string_class, MRB_SYM(downcase), string_downcase, MRB_ARGS_OPT(1));
  upcase_string = core_gaps_replace_function(mrb, mrb->string_class, MRB_SYM(upcase), string_upcase, MRB_ARGS_OPT(1));
  add_string = core_gaps_replace_function(mrb, mrb->string_class, MRB_OPSYM(add), string_add, MRB_ARGS_REQ(1));
  append_string = core_gaps_replace_function(mrb, mrb->string_class, MRB_OPSYM(lshift), string_append, MRB_ARGS_REQ(1));
  mrb_define_private_method(mrb, mrb_singleton_class_ptr(mrb, mrb_obj_value(mrb_define_module(mrb, "Marshal"))), "__singleton?", marshal_singleton_p, MRB_ARGS_REQ(1));
  eval_string = core_gaps_replace_function(mrb, mrb->kernel_module, MRB_SYM(eval), kernel_eval, MRB_ARGS_ARG(1, 3));
  mrb_define_private_method_id(mrb, mrb->kernel_module, MRB_SYM(eval), kernel_eval, MRB_ARGS_ARG(1, 3));
  core_gaps_script_visibility_init(mrb);
  core_gaps_match_scope_init(mrb);
  core_gaps_global_alias_init(mrb);
  core_gaps_messages_init(mrb);
  mrb_define_module_function_id(mrb, mrb_module_get(mrb, "Enumerable"), MRB_SYM(__update_hash), update_hash, MRB_ARGS_REQ(3));
  copy_module = core_gaps_replace_function(mrb, mrb->module_class, MRB_SYM(initialize_copy), module_initialize_copy, MRB_ARGS_REQ(1) | MRB_MT_PRIVATE);
  mrb_define_private_method_id(mrb, mrb->module_class, MRB_SYM(ruby2_keywords), module_ruby2_keywords, MRB_ARGS_ANY());
  mrb_define_method_id(mrb, mrb->proc_class, MRB_SYM(ruby2_keywords), proc_ruby2_keywords, MRB_ARGS_NONE());
  compare_strings = core_gaps_replace_function(mrb, mrb->string_class, MRB_OPSYM(cmp), string_compare, MRB_ARGS_REQ(1));
  struct RClass *struct_class = mrb_class_get(mrb, "Struct");
  struct RClass *struct_singleton = mrb_singleton_class_ptr(mrb, mrb_obj_value(struct_class));
  define_struct = core_gaps_replace_function(mrb, struct_singleton, MRB_SYM(new), struct_define, MRB_ARGS_ANY());
  equal_arrays = core_gaps_replace_function(mrb, array, MRB_OPSYM(eq), array_equal, MRB_ARGS_REQ(1));
  mrb_define_class_method_id(mrb, mrb->hash_class, MRB_SYM(ruby2_keywords_hash), hash_ruby2_keywords_hash, MRB_ARGS_REQ(1));
  mrb_define_class_method_id(mrb, mrb->hash_class, MRB_SYM_Q(ruby2_keywords_hash), hash_ruby2_keywords_hash_p, MRB_ARGS_REQ(1));
}

void
mrb_picoruby_core_gaps_gem_final(mrb_state *mrb)
{
}
