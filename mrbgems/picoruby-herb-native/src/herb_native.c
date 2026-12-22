#include <stdarg.h>
#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/error.h>
#include <mruby/hash.h>
#include <mruby/proc.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include "ruby.h"

#define ARGUMENTS_MAX 16

struct herb_native_encoding {
  const char *name;
};

typedef struct {
  void (*function)(void);
  int expected;
  int argc;
  VALUE argv[ARGUMENTS_MAX];
  VALUE self;
} call_t;

typedef struct {
  VALUE (*function)(VALUE);
  VALUE argument;
} body_t;

extern MRC_THREAD_LOCAL mrb_state *global_mrb;
static mrb_state *state;

void Init_herb(void);

static VALUE
to_value(mrb_value value)
{
  if (mrb_nil_p(value)) return Qnil;
  switch (mrb_type(value)) {
    case MRB_TT_FALSE: return Qfalse;
    case MRB_TT_TRUE: return Qtrue;
    case MRB_TT_INTEGER: return herb_native_integer(mrb_integer(value));
    case MRB_TT_SYMBOL: return ID2SYM(mrb_symbol(value));
    case MRB_TT_FLOAT: return DBL2NUM(mrb_float(value));
    default: return (VALUE)mrb_ptr(value);
  }
}

static mrb_value
from_value(VALUE value)
{
  if (value == Qnil) return mrb_nil_value();
  if (value == Qfalse) return mrb_false_value();
  if (value == Qtrue) return mrb_true_value();
  if (value & 1) return mrb_int_value(state, (mrb_int)((intptr_t)value >> 1));
  if ((value & 3) == 2) return mrb_float_value(state, NUM2DBL(value));
  if ((value & 0xff) == 0x0c) return mrb_symbol_value((mrb_sym)(value >> 8));
  return mrb_obj_value((void *)value);
}

static struct RClass *
class_ptr(VALUE klass)
{
  return mrb_class_ptr(from_value(klass));
}

static void
copy_arguments(mrb_value *to, int argc, const VALUE *from)
{
  for (int i = 0; i < argc; i++) to[i] = from_value(from[i]);
}

VALUE
herb_native_integer(long long number)
{
  if (number > INTPTR_MAX >> 1 || number < INTPTR_MIN >> 1) mrb_raise(state, mrb_class_get(state, "RangeError"), "integer out of range");
  return ((VALUE)(intptr_t)number << 1) | 1;
}

long long
herb_native_long(VALUE value)
{
  return (long long)mrb_as_int(state, from_value(value));
}

VALUE
DBL2NUM(double number)
{
  uint64_t bits;
  memcpy(&bits, &number, sizeof(bits));
  if (number == 0.0 && bits == 0) return (VALUE)0x8000000000000002;
  int top = (int)((bits >> 60) & 7);
  if (top != 3 && top != 4) mrb_raise(state, mrb_class_get(state, "RangeError"), "float out of range");
  bits = (bits << 3) | (bits >> 61);
  return (VALUE)((bits & ~(uint64_t)3) | 2);
}

double
NUM2DBL(VALUE value)
{
  if ((value & 3) != 2) return mrb_as_float(state, from_value(value));
  if (value == (VALUE)0x8000000000000002) return 0.0;
  uint64_t bits = value;
  bits = (2 - (bits >> 63)) | (bits & ~(uint64_t)3);
  bits = (bits >> 3) | (bits << 61);
  double number;
  memcpy(&number, &bits, sizeof(number));
  return number;
}

ID
rb_intern(const char *name)
{
  return mrb_intern_cstr(state, name);
}

VALUE
ID2SYM(ID id)
{
  return ((VALUE)id << 8) | 0x0c;
}

VALUE
herb_native_object_class(void)
{
  return (VALUE)state->object_class;
}

VALUE
herb_native_class(const char *name)
{
  return (VALUE)mrb_class_ptr(mrb_const_get(state, mrb_obj_value(state->object_class), rb_intern(name)));
}

bool
RB_TYPE_P(VALUE value, int type)
{
  mrb_value object = from_value(value);
  return type == T_STRING ? mrb_string_p(object) : mrb_array_p(object);
}

void
Check_Type(VALUE value, int type)
{
  if (RB_TYPE_P(value, type)) return;
  mrb_value object = from_value(value);
  const char *expected = type == T_STRING ? "String" : "Array";
  if (mrb_nil_p(object) || mrb_true_p(object) || mrb_false_p(object)) {
    mrb_raisef(state, mrb_class_get(state, "TypeError"), "wrong argument type %v (expected %s)", mrb_inspect(state, object), expected);
  }
  mrb_raisef(state, mrb_class_get(state, "TypeError"), "wrong argument type %T (expected %s)", object, expected);
}

char *
herb_native_string_pointer(VALUE string)
{
  return RSTR_PTR(mrb_str_ptr(from_value(string)));
}

long
herb_native_string_length(VALUE string)
{
  return (long)RSTR_LEN(mrb_str_ptr(from_value(string)));
}

long
herb_native_array_length(VALUE array)
{
  return (long)ARY_LEN(mrb_ary_ptr(from_value(array)));
}

VALUE
rb_define_module(const char *name)
{
  return (VALUE)mrb_define_module(state, name);
}

VALUE
rb_define_module_under(VALUE outer, const char *name)
{
  return (VALUE)mrb_define_module_under(state, class_ptr(outer), name);
}

VALUE
rb_define_class_under(VALUE outer, const char *name, VALUE super)
{
  return (VALUE)mrb_define_class_under(state, class_ptr(outer), name, class_ptr(super));
}

static mrb_value
call_body(mrb_state *mrb, void *data)
{
  call_t *call = data;
  switch (call->expected) {
    case -1: return from_value(((VALUE (*)(int, VALUE *, VALUE))call->function)(call->argc, call->argv, call->self));
    case 0: return from_value(((VALUE (*)(VALUE))call->function)(call->self));
    default: return from_value(((VALUE (*)(VALUE, VALUE))call->function)(call->self, call->argv[0]));
  }
}

static mrb_value
call_function(mrb_state *mrb, mrb_value self)
{
  const mrb_value *argv;
  mrb_int argc;
  call_t call;
  mrb_get_args(mrb, "*", &argv, &argc);
  call.function = (void (*)(void))mrb_cptr(mrb_proc_cfunc_env_get(mrb, 0));
  call.expected = (int)mrb_integer(mrb_proc_cfunc_env_get(mrb, 1));
  if (call.expected >= 0 && argc != call.expected) mrb_argnum_error(mrb, argc, call.expected, call.expected);
  if (argc > ARGUMENTS_MAX) mrb_argnum_error(mrb, argc, 0, ARGUMENTS_MAX);

  mrb_state *saved_state = state;
  mrb_state *saved_global = global_mrb;
  state = mrb;
  global_mrb = mrb;
  call.argc = (int)argc;
  call.self = to_value(self);
  for (mrb_int i = 0; i < argc; i++) call.argv[i] = to_value(argv[i]);
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(mrb, call_body, &call, &failed);
  global_mrb = saved_global;
  state = saved_state;
  if (failed) mrb_exc_raise(mrb, result);
  return result;
}

void
herb_native_define_singleton_method(VALUE object, const char *name, void (*function)(void), int argc)
{
  mrb_value environment[2] = { mrb_cptr_value(state, (void *)function), mrb_int_value(state, argc) };
  struct RProc *proc = mrb_proc_new_cfunc_with_env(state, call_function, 2, environment);
  mrb_method_t method;
  MRB_METHOD_FROM_PROC(method, proc);
  mrb_define_method_raw(state, mrb_singleton_class_ptr(state, from_value(object)), rb_intern(name), method);
}

VALUE
rb_const_get(VALUE module, ID name)
{
  return to_value(mrb_const_get(state, from_value(module), name));
}

void
rb_gc_register_mark_object(VALUE object)
{
  mrb_gc_register(state, from_value(object));
}

VALUE
rb_obj_alloc(VALUE klass)
{
  struct RClass *pointer = class_ptr(klass);
  enum mrb_vtype type = MRB_INSTANCE_TT(pointer);
  return (VALUE)mrb_obj_alloc(state, type == MRB_TT_FALSE ? MRB_TT_OBJECT : type, pointer);
}

VALUE
rb_obj_class(VALUE object)
{
  return (VALUE)mrb_obj_class(state, from_value(object));
}

VALUE
rb_class_new_instance(int argc, const VALUE *argv, VALUE klass)
{
  mrb_value values[ARGUMENTS_MAX * 2];
  if (argc > ARGUMENTS_MAX * 2) mrb_raise(state, mrb_class_get(state, "ArgumentError"), "too many arguments");
  copy_arguments(values, argc, argv);
  return to_value(mrb_obj_new(state, class_ptr(klass), argc, values));
}

VALUE
rb_class_new_instance_kw(int argc, const VALUE *argv, VALUE klass, int keywords)
{
  mrb_value arguments[2] = { from_value(klass), from_value(argv[argc - 1]) };
  mrb_value module = mrb_const_get(state, mrb_obj_value(state->object_class), rb_intern("HerbNative"));
  return to_value(mrb_funcall_argv(state, module, rb_intern("new_with_keywords"), 2, arguments));
}

VALUE
rb_ivar_set(VALUE object, ID name, VALUE value)
{
  mrb_iv_set(state, from_value(object), name, from_value(value));
  return value;
}

VALUE
rb_funcall(VALUE receiver, ID name, int argc, ...)
{
  mrb_value values[ARGUMENTS_MAX];
  va_list list;
  if (argc > ARGUMENTS_MAX) mrb_raise(state, mrb_class_get(state, "ArgumentError"), "too many arguments");
  va_start(list, argc);
  for (int i = 0; i < argc; i++) values[i] = from_value(va_arg(list, VALUE));
  va_end(list);
  return to_value(mrb_funcall_argv(state, from_value(receiver), name, argc, values));
}

VALUE
rb_str_new(const char *bytes, long length)
{
  return to_value(mrb_str_new(state, bytes, length));
}

VALUE
rb_utf8_str_new(const char *bytes, long length)
{
  return rb_str_new(bytes, length);
}

VALUE
rb_utf8_str_new_cstr(const char *text)
{
  return rb_str_new(text, (long)strlen(text));
}

VALUE
rb_str_freeze(VALUE string)
{
  return to_value(mrb_obj_freeze(state, from_value(string)));
}

rb_encoding *
rb_utf8_encoding(void)
{
  static rb_encoding encoding = { "UTF-8" };
  return &encoding;
}

rb_encoding *
rb_ascii8bit_encoding(void)
{
  static rb_encoding encoding = { "ASCII-8BIT" };
  return &encoding;
}

VALUE
rb_enc_associate(VALUE string, rb_encoding *encoding)
{
  return rb_funcall(string, rb_intern("force_encoding"), 1, rb_utf8_str_new_cstr(encoding->name));
}

VALUE
rb_enc_interned_str(const char *bytes, long length, rb_encoding *encoding)
{
  return rb_str_freeze(rb_str_new(bytes, length));
}

VALUE
rb_ary_new(void)
{
  return to_value(mrb_ary_new(state));
}

VALUE
rb_ary_new_capa(long capacity)
{
  return to_value(mrb_ary_new_capa(state, capacity));
}

VALUE
rb_ary_push(VALUE array, VALUE value)
{
  mrb_ary_push(state, from_value(array), from_value(value));
  return array;
}

VALUE
rb_ary_entry(VALUE array, long index)
{
  return to_value(mrb_ary_entry(from_value(array), index));
}

VALUE
rb_hash_new(void)
{
  return to_value(mrb_hash_new(state));
}

VALUE
rb_hash_aset(VALUE hash, VALUE key, VALUE value)
{
  mrb_hash_set(state, from_value(hash), from_value(key), from_value(value));
  return value;
}

VALUE
rb_hash_lookup(VALUE hash, VALUE key)
{
  return rb_hash_lookup2(hash, key, Qnil);
}

VALUE
rb_hash_lookup2(VALUE hash, VALUE key, VALUE fallback)
{
  return to_value(mrb_hash_fetch(state, from_value(hash), from_value(key), from_value(fallback)));
}

int
rb_scan_args(int argc, const VALUE *argv, const char *format, ...)
{
  int required = format[0] - '0';
  bool keywords = argc > required && mrb_hash_p(from_value(argv[argc - 1]));
  int given = argc - (keywords ? 1 : 0);
  va_list list;
  if (given != required) mrb_argnum_error(state, given, required, required);
  va_start(list, format);
  for (int i = 0; i < required; i++) *va_arg(list, VALUE *) = argv[i];
  *va_arg(list, VALUE *) = keywords ? argv[argc - 1] : Qnil;
  va_end(list);
  return given;
}

static mrb_value
format_text(const char *format, va_list list)
{
  mrb_value text = mrb_str_new(state, NULL, 0);
  char buffer[32];
  while (*format) {
    if (*format != '%') {
      mrb_str_cat(state, text, format++, 1);
      continue;
    }
    format++;
    bool inspect = *format == '+';
    if (inspect) format++;
    switch (*format++) {
      case '\x01': {
        mrb_value object = from_value(va_arg(list, VALUE));
        mrb_str_append(state, text, inspect ? mrb_inspect(state, object) : mrb_obj_as_string(state, object));
        break;
      }
      case 'd':
        snprintf(buffer, sizeof(buffer), "%d", va_arg(list, int));
        mrb_str_cat_cstr(state, text, buffer);
        break;
      case 'p':
        snprintf(buffer, sizeof(buffer), "%p", va_arg(list, void *));
        mrb_str_cat_cstr(state, text, buffer);
        break;
      default:
        mrb_raise(state, mrb_class_get(state, "ArgumentError"), "malformed format string");
    }
  }
  return text;
}

VALUE
rb_sprintf(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  mrb_value text = format_text(format, list);
  va_end(list);
  return to_value(text);
}

void
rb_raise(VALUE klass, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  mrb_value text = format_text(format, list);
  va_end(list);
  mrb_exc_raise(state, mrb_exc_new_str(state, class_ptr(klass), text));
}

static mrb_value
ensure_body(mrb_state *mrb, void *data)
{
  body_t *body = data;
  return from_value(body->function(body->argument));
}

VALUE
rb_ensure(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*cleanup)(VALUE), VALUE cleanup_argument)
{
  body_t data = { body, body_argument };
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(state, ensure_body, &data, &failed);
  cleanup(cleanup_argument);
  if (failed) mrb_exc_raise(state, result);
  return to_value(result);
}

void *
rb_thread_call_without_gvl(void *(*function)(void *), void *argument, void (*unblock)(void *), void *unblock_argument)
{
  return function(argument);
}

static mrb_value
init_body(mrb_state *mrb, void *data)
{
  Init_herb();
  return mrb_true_value();
}

static mrb_value
herb_native_load(mrb_state *mrb, mrb_value self)
{
  mrb_bool failed = FALSE;
  mrb_state *saved = state;
  state = mrb;
  mrb_value result = mrb_protect_error(mrb, init_body, NULL, &failed);
  state = saved;
  if (failed) mrb_exc_raise(mrb, result);
  return result;
}

void
mrb_picoruby_herb_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "HerbNative");
  mrb_define_const(mrb, module, "VERSION", mrb_str_new_lit(mrb, HERB_NATIVE_VERSION));
  mrb_define_module_function(mrb, module, "load", herb_native_load, MRB_ARGS_NONE());
}

void
mrb_picoruby_herb_native_gem_final(mrb_state *mrb)
{
}
