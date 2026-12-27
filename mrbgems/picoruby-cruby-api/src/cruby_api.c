#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#include <stdarg.h>
#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/error.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/proc.h>
#include <mruby/range.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include "cruby_api.h"
#include "ruby.h"
#include "ruby/io.h"
#undef rb_funcall

#define ARGUMENTS_MAX 16


struct cruby_api_encoding {
  const char *name;
  struct cruby_api_encoding *next;
};

typedef struct call {
  void (*function)(void);
  int expected;
  int argc;
  VALUE argv[ARGUMENTS_MAX];
  VALUE self;
  mrb_value block;
  mrb_sym name;
  struct RClass *owner;
  struct call *caller;
} call_t;

typedef struct {
  const rb_data_type_t *type;
  void *data;
} typed_data_t;

typedef struct {
  const char *name;
  int type;
} type_name_t;

typedef struct {
  VALUE (*function)(VALUE);
  VALUE argument;
} body_t;

extern MRC_THREAD_LOCAL mrb_state *global_mrb;
static mrb_state *state;
static call_t *current_call;
static VALUE *marked;
static size_t marked_length, marked_capacity;
static VALUE **globals;
static size_t globals_length, globals_capacity;
static mrb_value errinfo, jump, wrapped, kept_globals;

#define ERROR_CLASS(name) mrb_class_get(state, name)
#define TAG_RAISE 6

static void free_typed_data(mrb_state *mrb, void *pointer);
static void free_boxed_number(mrb_state *mrb, void *pointer);
static const struct mrb_data_type typed_data_type = { "typed data", free_typed_data };
static const struct mrb_data_type boxed_number_type = { "number", free_boxed_number };

static void
free_typed_data(mrb_state *mrb, void *pointer)
{
  typed_data_t *typed = pointer;
  if (typed->data && typed->type->function.dfree) {
    if (typed->type->function.dfree == RUBY_TYPED_DEFAULT_FREE) free(typed->data);
    else typed->type->function.dfree(typed->data);
  }
  mrb_free(mrb, typed);
}

static void
free_boxed_number(mrb_state *mrb, void *pointer)
{
  mrb_free(mrb, pointer);
}

static VALUE
box_number(mrb_value number)
{
  if (!mrb_immediate_p(number)) return (VALUE)mrb_ptr(number);
  mrb_value *box = mrb_malloc(state, sizeof(mrb_value));
  *box = number;
  return (VALUE)mrb_data_object_alloc(state, state->object_class, box, &boxed_number_type);
}

static VALUE
to_value(mrb_value value)
{
  if (mrb_nil_p(value)) return Qnil;
  switch (mrb_type(value)) {
    case MRB_TT_FALSE: return Qfalse;
    case MRB_TT_TRUE: return Qtrue;
    case MRB_TT_INTEGER: return cruby_api_integer(mrb_integer(value));
    case MRB_TT_SYMBOL: return ID2SYM(mrb_symbol(value));
    case MRB_TT_FLOAT: return DBL2NUM(mrb_float(value));
    default: return (VALUE)mrb_ptr(value);
  }
}

static VALUE
held(mrb_value value)
{
  mrb_gc_protect(state, value);
  return to_value(value);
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
  struct RData *data = (struct RData *)value;
  if (data->tt == MRB_TT_CDATA && data->type == &boxed_number_type) return *(mrb_value *)data->data;
  return mrb_obj_value((void *)value);
}

static void
grow(void **items, size_t *capacity, size_t length, size_t size)
{
  if (length < *capacity) return;
  *capacity = *capacity ? *capacity * 2 : 64;
  *items = mrb_realloc(state, *items, *capacity * size);
}

static mrb_sym
hidden_name(const char *name)
{
  return mrb_intern_cstr(state, name);
}

static VALUE (*alloc_function(struct RClass *klass))(VALUE)
{
  mrb_sym name = hidden_name("__alloc_function__");
  for (; klass; klass = klass->super) {
    if (klass->tt == MRB_TT_ICLASS) continue;
    mrb_value function = mrb_iv_get(state, mrb_obj_value(klass), name);
    if (mrb_cptr_p(function)) return (VALUE (*)(VALUE))mrb_cptr(function);
  }
  return NULL;
}

static typed_data_t *
typed_data(mrb_value object)
{
  if (!mrb_data_p(object)) return NULL;
  struct RData *data = RDATA(object);
  if (data->type == &typed_data_type) return data->data;
  if (data->type) return NULL;
  VALUE (*allocate)(VALUE) = alloc_function(data->c);
  if (!allocate) return NULL;
  struct RData *source = (struct RData *)allocate((VALUE)mrb_obj_class(state, object));
  data->data = source->data;
  data->type = source->type;
  source->data = NULL;
  source->type = NULL;
  return data->data;
}

static mrb_sym
marked_objects_name(void)
{
  static mrb_sym name;
  return name ? name : (name = hidden_name("__marked_objects__"));
}

static void
protect_marked_objects(mrb_value object)
{
  if (mrb_data_p(object) && RDATA(object)->type == &typed_data_type) mrb_gc_protect(state, mrb_iv_get(state, object, marked_objects_name()));
}

static void
keep_marked_objects(mrb_value object)
{
  if (!mrb_data_p(object) || RDATA(object)->type != &typed_data_type) return;
  typed_data_t *typed = RDATA(object)->data;
  if (!typed->data || !typed->type->function.dmark) return;
  marked_length = 0;
  typed->type->function.dmark(typed->data);
  mrb_sym name = marked_objects_name();
  mrb_value kept = mrb_iv_get(state, object, name);
  if (mrb_array_p(kept) && (size_t)RARRAY_LEN(kept) == marked_length) {
    size_t same = 0;
    while (same < marked_length && (VALUE)mrb_ptr(RARRAY_PTR(kept)[same]) == marked[same]) same++;
    if (same == marked_length) return;
  }
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = TRUE;
  kept = mrb_ary_new_capa(state, (mrb_int)marked_length);
  for (size_t i = 0; i < marked_length; i++) mrb_ary_push(state, kept, mrb_obj_value((void *)marked[i]));
  struct RBasic *owner = mrb_basic_ptr(object);
  mrb_bool frozen = owner->frozen;
  owner->frozen = FALSE;
  mrb_iv_set(state, object, name, kept);
  owner->frozen = frozen;
  state->gc.disabled = disabled;
}

void
rb_gc_mark(VALUE object)
{
  if (object == Qfalse || (object & 7) != 0 || object == Qnil) return;
  grow((void **)&marked, &marked_capacity, marked_length, sizeof(VALUE));
  marked[marked_length++] = object;
}

void
rb_gc_mark_locations(const VALUE *start, const VALUE *end)
{
  while (start < end) rb_gc_mark(*start++);
}

void
rb_global_variable(VALUE *variable)
{
  grow((void **)&globals, &globals_capacity, globals_length, sizeof(VALUE *));
  globals[globals_length++] = variable;
}

static void
keep_globals(void)
{
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = TRUE;
  for (size_t i = 0; i < globals_length; i++) {
    VALUE value = *globals[i];
    if (RB_SPECIAL_CONST_P(value)) continue;
    if ((mrb_int)i < RARRAY_LEN(kept_globals) && !mrb_immediate_p(RARRAY_PTR(kept_globals)[i]) && (VALUE)mrb_ptr(RARRAY_PTR(kept_globals)[i]) == value) continue;
    mrb_ary_set(state, kept_globals, (mrb_int)i, mrb_obj_value((void *)value));
  }
  state->gc.disabled = disabled;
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
cruby_api_integer(long long number)
{
  if (number > INTPTR_MAX >> 1 || number < INTPTR_MIN >> 1) return box_number(mrb_int_value(state, (mrb_int)number));
  return ((VALUE)(intptr_t)number << 1) | 1;
}

static const char *
conversion_name(mrb_value value)
{
  if (mrb_nil_p(value)) return "nil";
  if (mrb_true_p(value)) return "true";
  if (mrb_false_p(value)) return "false";
  return mrb_obj_classname(state, value);
}

long long
cruby_api_long(VALUE value)
{
  mrb_value number = from_value(value);
  if (mrb_integer_p(number)) return (long long)mrb_integer(number);
  if (mrb_bigint_p(number)) mrb_raise(state, ERROR_CLASS("RangeError"), "bignum too big to convert into 'long'");
  if (mrb_float_p(number)) {
    double real = mrb_float(number);
    if (real > -9223372036854777856.0 && real < 9223372036854775808.0) return (long long)real;
    rb_raise(rb_eRangeError, "float %-.10g out of range of integer", real);
  }
  if (!mrb_respond_to(state, number, rb_intern("to_int"))) {
    mrb_raisef(state, ERROR_CLASS("TypeError"), "no implicit conversion of %s into Integer", conversion_name(number));
  }
  return (long long)mrb_as_int(state, mrb_funcall_argv(state, number, rb_intern("to_int"), 0, NULL));
}

VALUE
cruby_api_unsigned_integer(unsigned long long number)
{
  if (number <= INT64_MAX) return cruby_api_integer((long long)number);
  VALUE high = rb_funcall(cruby_api_integer((long long)(number >> 32)), rb_intern("<<"), 1, cruby_api_integer(32));
  return rb_funcall(high, rb_intern("|"), 1, cruby_api_integer((long long)(number & UINT32_MAX)));
}

unsigned long long
cruby_api_unsigned_long(VALUE value)
{
  if (!mrb_bigint_p(from_value(value))) return (unsigned long long)cruby_api_long(value);
  if (NUM2INT(rb_funcall(value, rb_intern("bit_length"), 0)) > 64) {
    mrb_raise(state, ERROR_CLASS("RangeError"), "bignum too big to convert into 'unsigned long'");
  }
  VALUE low = rb_funcall(value, rb_intern("&"), 1, cruby_api_integer(UINT32_MAX));
  VALUE high = rb_funcall(rb_funcall(value, rb_intern(">>"), 1, cruby_api_integer(32)), rb_intern("&"), 1, cruby_api_integer(UINT32_MAX));
  return (unsigned long long)cruby_api_long(high) << 32 | (unsigned long long)cruby_api_long(low);
}

int
cruby_api_int(VALUE value)
{
  long long number = cruby_api_long(value);
  if (number > INT32_MAX) mrb_raisef(state, ERROR_CLASS("RangeError"), "integer %i too big to convert to 'int'", (mrb_int)number);
  if (number < INT32_MIN) mrb_raisef(state, ERROR_CLASS("RangeError"), "integer %i too small to convert to 'int'", (mrb_int)number);
  return (int)number;
}

static VALUE
box_nonfinite(double number)
{
  static VALUE boxes[3];
  VALUE *box = &boxes[isnan(number) ? 0 : number > 0 ? 1 : 2];
  if (!*box) {
    *box = box_number(mrb_float_value(state, number));
    mrb_gc_register(state, mrb_obj_value((void *)*box));
  }
  return *box;
}

VALUE
DBL2NUM(double number)
{
  if (!isfinite(number)) return box_nonfinite(number);
  uint64_t bits;
  memcpy(&bits, &number, sizeof(bits));
  if (number == 0.0 && bits == 0) return (VALUE)0x8000000000000002;
  int top = (int)((bits >> 60) & 7);
  if (top != 3 && top != 4) return box_number(mrb_float_value(state, number));
  bits = (bits << 3) | (bits >> 61);
  return (VALUE)((bits & ~(uint64_t)3) | 2);
}

double
NUM2DBL(VALUE value)
{
  if ((value & 3) != 2) {
    mrb_value number = from_value(value);
    if (mrb_string_p(number) || (mrb_immediate_p(number) && !mrb_float_p(number) && !mrb_integer_p(number))) {
      mrb_raisef(state, ERROR_CLASS("TypeError"), "no implicit conversion of %s into Float", conversion_name(number));
    }
    return mrb_as_float(state, number);
  }
  if (value == (VALUE)0x8000000000000002) return 0.0;
  uint64_t bits = value;
  bits = (2 - (bits >> 63)) | (bits & ~(uint64_t)3);
  bits = (bits >> 3) | (bits << 61);
  double number;
  memcpy(&number, &bits, sizeof(number));
  return number;
}

VALUE
rb_Integer(VALUE value)
{
  return rb_funcall(cruby_api_class("Kernel"), rb_intern("Integer"), 1, value);
}

VALUE
rb_to_int(VALUE value)
{
  mrb_value number = from_value(value);
  return mrb_integer_p(number) || mrb_bigint_p(number) ? value : cruby_api_integer(cruby_api_long(value));
}

ID
rb_intern(const char *name)
{
  return mrb_intern_cstr(state, name);
}

const char *
rb_id2name(ID id)
{
  return mrb_sym_name(state, id);
}

VALUE
ID2SYM(ID id)
{
  return ((VALUE)id << 8) | 0x0c;
}

VALUE
cruby_api_object_class(void)
{
  return (VALUE)state->object_class;
}

VALUE
cruby_api_class(const char *name)
{
  return (VALUE)mrb_class_ptr(mrb_const_get(state, mrb_obj_value(state->object_class), rb_intern(name)));
}

int
cruby_api_type(VALUE value)
{
  mrb_value object = from_value(value);
  if (mrb_nil_p(object)) return T_NIL;
  switch (mrb_type(object)) {
    case MRB_TT_FALSE: return T_FALSE;
    case MRB_TT_TRUE: return T_TRUE;
    case MRB_TT_INTEGER: return (value & 1) ? T_FIXNUM : T_BIGNUM;
    case MRB_TT_BIGINT: return T_BIGNUM;
    case MRB_TT_FLOAT: return T_FLOAT;
    case MRB_TT_SYMBOL: return T_SYMBOL;
    case MRB_TT_STRING: return T_STRING;
    case MRB_TT_ARRAY: return T_ARRAY;
    case MRB_TT_HASH: return T_HASH;
    case MRB_TT_CLASS:
    case MRB_TT_SCLASS: return T_CLASS;
    case MRB_TT_MODULE: return T_MODULE;
    case MRB_TT_PROC: return T_DATA;
    case MRB_TT_CDATA: return mrb_obj_is_kind_of(state, object, ERROR_CLASS("Regexp")) ? T_REGEXP : T_DATA;
    case MRB_TT_RATIONAL: return T_RATIONAL;
    case MRB_TT_COMPLEX: return T_COMPLEX;
    case MRB_TT_RANGE:
    case MRB_TT_STRUCT: return T_STRUCT;
    default: return T_OBJECT;
  }
}

bool
RB_TYPE_P(VALUE value, int type)
{
  return cruby_api_type(value) == type;
}

void
Check_Type(VALUE value, int type)
{
  static const type_name_t names[] = {
    { "Object", T_OBJECT }, { "Class", T_CLASS }, { "Module", T_MODULE }, { "Float", T_FLOAT }, { "String", T_STRING },
    { "Array", T_ARRAY }, { "Hash", T_HASH }, { "Integer", T_FIXNUM }, { "Symbol", T_SYMBOL }, { "Data", T_DATA }
  };
  if (RB_TYPE_P(value, type)) return;
  const char *expected = "Object";
  for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
    if (names[i].type == type) expected = names[i].name;
  }
  mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected %s)", conversion_name(from_value(value)), expected);
}

VALUE
cruby_api_string_value(VALUE *value)
{
  mrb_value object = from_value(*value);
  if (mrb_string_p(object)) return *value;
  if (!mrb_respond_to(state, object, rb_intern("to_str"))) {
    mrb_raisef(state, ERROR_CLASS("TypeError"), "no implicit conversion of %s into String", conversion_name(object));
  }
  *value = to_value(mrb_funcall_argv(state, object, rb_intern("to_str"), 0, NULL));
  Check_Type(*value, T_STRING);
  return *value;
}

char *
cruby_api_string_value_pointer(VALUE *value)
{
  return cruby_api_string_pointer(cruby_api_string_value(value));
}

char *
cruby_api_string_value_cstr(VALUE *value)
{
  mrb_value string = from_value(cruby_api_string_value(value));
  if (memchr(RSTRING_PTR(string), 0, RSTRING_LEN(string))) mrb_raise(state, ERROR_CLASS("ArgumentError"), "string contains null byte");
  return (char *)mrb_string_cstr(state, string);
}

char *
cruby_api_string_pointer(VALUE string)
{
  struct RString *text = mrb_str_ptr(from_value(string));
  if (RSTR_SHARED_P(text) && RSTR_PTR(text)[RSTR_LEN(text)] != '\0') {
    mrb_bool frozen = mrb_frozen_p(text);
    text->frozen = 0;
    mrb_str_modify_keep_cr(state, text);
    text->frozen = frozen;
  }
  return RSTR_PTR(text);
}

long
cruby_api_string_length(VALUE string)
{
  return (long)RSTR_LEN(mrb_str_ptr(from_value(string)));
}

long
cruby_api_array_length(VALUE array)
{
  return (long)ARY_LEN(mrb_ary_ptr(from_value(array)));
}

const VALUE *
cruby_api_array_values(VALUE array)
{
  long length = cruby_api_array_length(array);
  VALUE *values = (VALUE *)cruby_api_string_pointer(rb_str_new(NULL, (long)sizeof(VALUE) * (length + 1)));
  for (long i = 0; i < length; i++) values[i] = rb_ary_entry(array, i);
  return values;
}

VALUE
rb_check_string_type(VALUE value)
{
  if (RB_TYPE_P(value, T_STRING)) return value;
  VALUE string = rb_check_funcall(value, rb_intern("to_str"), 0, NULL);
  return string == Qundef ? Qnil : string;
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

static VALUE call_values(VALUE receiver, const char *name, int argc, const VALUE *argv);

static mrb_value
call_body(mrb_state *mrb, void *data)
{
  call_t *call = data;
  VALUE *argv = call->argv;
  void (*function)(void) = call->function;
  switch (call->expected) {
    case -1: return from_value(((VALUE (*)(int, VALUE *, VALUE))function)(call->argc, argv, call->self));
    case 0: return from_value(((VALUE (*)(VALUE))function)(call->self));
    case 1: return from_value(((VALUE (*)(VALUE, VALUE))function)(call->self, argv[0]));
    case 2: return from_value(((VALUE (*)(VALUE, VALUE, VALUE))function)(call->self, argv[0], argv[1]));
    case 3: return from_value(((VALUE (*)(VALUE, VALUE, VALUE, VALUE))function)(call->self, argv[0], argv[1], argv[2]));
    case 4: return from_value(((VALUE (*)(VALUE, VALUE, VALUE, VALUE, VALUE))function)(call->self, argv[0], argv[1], argv[2], argv[3]));
    case 5: return from_value(((VALUE (*)(VALUE, VALUE, VALUE, VALUE, VALUE, VALUE))function)(call->self, argv[0], argv[1], argv[2], argv[3], argv[4]));
    case 6: return from_value(((VALUE (*)(VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE))function)(call->self, argv[0], argv[1], argv[2], argv[3], argv[4], argv[5]));
    default: mrb_raise(mrb, ERROR_CLASS("ArgumentError"), "C function of too many arguments");
  }
}

static mrb_value
call_function(mrb_state *mrb, mrb_value self)
{
  const mrb_value *argv;
  mrb_int argc;
  call_t call;
  mrb_get_args(mrb, "*&", &argv, &argc, &call.block);
  call.name = mrb->c->ci->mid;
  call.owner = mrb->c->ci->u.target_class;
  call.caller = current_call;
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
  protect_marked_objects(self);
  for (mrb_int i = 0; i < argc; i++) protect_marked_objects(argv[i]);
  mrb_int wrapped_start = RARRAY_LEN(wrapped);
  current_call = &call;
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(mrb, call_body, &call, &failed);
  current_call = call.caller;
  keep_marked_objects(self);
  for (mrb_int i = 0; i < argc; i++) keep_marked_objects(argv[i]);
  while (RARRAY_LEN(wrapped) > wrapped_start) keep_marked_objects(mrb_ary_pop(mrb, wrapped));
  keep_globals();
  global_mrb = saved_global;
  state = saved_state;
  if (failed) mrb_exc_raise(mrb, result);
  return result;
}

static void
define_method(struct RClass *klass, const char *name, void (*function)(void), int argc)
{
  mrb_value environment[2] = { mrb_cptr_value(state, (void *)function), mrb_int_value(state, argc) };
  struct RProc *proc = mrb_proc_new_cfunc_with_env(state, call_function, 2, environment);
  mrb_method_t method;
  MRB_METHOD_FROM_PROC(method, proc);
  mrb_define_method_raw(state, klass, rb_intern(name), method);
}

void
cruby_api_define_singleton_method(VALUE object, const char *name, void (*function)(void), int argc)
{
  define_method(mrb_singleton_class_ptr(state, from_value(object)), name, function, argc);
}

void
cruby_api_define_method(VALUE klass, const char *name, void (*function)(void), int argc, const char *visibility)
{
  define_method(class_ptr(klass), name, function, argc);
  if (visibility) rb_funcall(klass, rb_intern(visibility), 1, ID2SYM(rb_intern(name)));
}

VALUE
rb_define_class(const char *name, VALUE super)
{
  return (VALUE)mrb_define_class(state, name, class_ptr(super));
}

static void
instances_hold_data(mrb_value klass)
{
  MRB_SET_INSTANCE_TT(mrb_class_ptr(klass), MRB_TT_CDATA);
  MRB_DEFINE_ALLOCATOR(mrb_class_ptr(klass));
  mrb_value subclasses = mrb_funcall_argv(state, klass, mrb_intern_lit(state, "subclasses"), 0, NULL);
  for (mrb_int i = 0; i < ARY_LEN(mrb_ary_ptr(subclasses)); i++) instances_hold_data(ARY_PTR(mrb_ary_ptr(subclasses))[i]);
}

static VALUE
allocate_instance(VALUE klass)
{
  return alloc_function(class_ptr(klass))(klass);
}

void
rb_define_alloc_func(VALUE klass, VALUE (*function)(VALUE))
{
  cruby_api_define_singleton_method(klass, "allocate", (void (*)(void))allocate_instance, 0);
  rb_funcall(klass, rb_intern("extend"), 1, cruby_api_class("CRubyApiAllocation"));
  mrb_iv_set(state, from_value(klass), hidden_name("__alloc_function__"), mrb_cptr_value(state, (void *)function));
  instances_hold_data(from_value(klass));
}

void
rb_undef_alloc_func(VALUE klass)
{
  MRB_UNDEF_ALLOCATOR(class_ptr(klass));
}

void
rb_undef_method(VALUE klass, const char *name)
{
  mrb_undef_method(state, class_ptr(klass), name);
}

void
rb_const_set(VALUE module, ID name, VALUE value)
{
  mrb_const_set(state, from_value(module), name, from_value(value));
}

void
rb_define_const(VALUE module, const char *name, VALUE value)
{
  rb_const_set(module, rb_intern(name), value);
}

int
rb_const_defined(VALUE module, ID name)
{
  return mrb_const_defined(state, from_value(module), name);
}

VALUE
rb_const_remove(VALUE module, ID name)
{
  return rb_funcall(module, rb_intern("remove_const"), 1, ID2SYM(name));
}

VALUE
rb_const_get_at(VALUE module, ID name)
{
  if (!mrb_const_defined_at(state, from_value(module), name)) {
    mrb_name_error(state, name, "uninitialized constant %v::%n", from_value(module), name);
  }
  return rb_const_get(module, name);
}

VALUE
cruby_api_wrap(VALUE klass, const rb_data_type_t *type, void *data)
{
  struct RClass *pointer = klass ? class_ptr(klass) : state->object_class;
  if (pointer != state->object_class && MRB_INSTANCE_TT(pointer) != MRB_TT_CDATA) MRB_SET_INSTANCE_TT(pointer, MRB_TT_CDATA);
  typed_data_t *typed = mrb_malloc(state, sizeof(typed_data_t));
  typed->type = type;
  typed->data = data;
  struct RData *object = mrb_data_object_alloc(state, pointer, typed, &typed_data_type);
  mrb_ary_push(state, wrapped, mrb_obj_value(object));
  return (VALUE)object;
}

void *
cruby_api_unwrap(VALUE object, const rb_data_type_t *type)
{
  mrb_value value = from_value(object);
  typed_data_t *typed = typed_data(value);
  if (typed) {
    for (const rb_data_type_t *own = typed->type; own; own = own->parent) {
      if (own == type) return typed->data;
    }
    mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected %s)", typed->type->wrap_struct_name, type->wrap_struct_name);
  }
  mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected %s)", conversion_name(value), type->wrap_struct_name);
}

void **
cruby_api_data(VALUE object)
{
  mrb_value value = from_value(object);
  typed_data_t *typed = typed_data(value);
  if (!typed) mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected Data)", conversion_name(value));
  return &typed->data;
}

void *
ruby_xmalloc(size_t size)
{
  void *pointer = malloc(size ? size : 1);
  if (!pointer) mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
  return pointer;
}

void *
ruby_xcalloc(size_t count, size_t size)
{
  void *pointer = calloc(count ? count : 1, size ? size : 1);
  if (!pointer) mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
  return pointer;
}

void *
ruby_xrealloc(void *pointer, size_t size)
{
  void *resized = realloc(pointer, size ? size : 1);
  if (!resized) mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
  return resized;
}

void
ruby_xfree(void *pointer)
{
  free(pointer);
}

char *
ruby_strdup(const char *text)
{
  size_t size = strlen(text) + 1;
  return memcpy(ruby_xmalloc(size), text, size);
}

void *
cruby_api_buffer(VALUE *holder, size_t size)
{
  *holder = rb_str_new(NULL, (long)size);
  return cruby_api_string_pointer(*holder);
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
  if (argc > ARGUMENTS_MAX * 2) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many arguments");
  copy_arguments(values, argc, argv);
  return to_value(mrb_obj_new(state, class_ptr(klass), argc, values));
}

VALUE
rb_class_new_instance_kw(int argc, const VALUE *argv, VALUE klass, int keywords)
{
  mrb_value arguments[2] = { from_value(klass), from_value(argv[argc - 1]) };
  mrb_value module = mrb_const_get(state, mrb_obj_value(state->object_class), rb_intern("CRubyApi"));
  return to_value(mrb_funcall_argv(state, module, rb_intern("new_with_keywords"), 2, arguments));
}

ID
rb_to_id(VALUE name)
{
  return mrb_obj_to_sym(state, from_value(name));
}

const char *
rb_obj_classname(VALUE object)
{
  return mrb_obj_classname(state, from_value(object));
}

void
rb_obj_call_init(VALUE object, int argc, const VALUE *argv)
{
  mrb_value values[ARGUMENTS_MAX];
  if (argc > ARGUMENTS_MAX) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many arguments");
  copy_arguments(values, argc, argv);
  mrb_value block = current_call ? current_call->block : mrb_nil_value();
  mrb_funcall_with_block(state, from_value(object), rb_intern("initialize"), argc, values, block);
}

VALUE
rb_obj_is_kind_of(VALUE object, VALUE klass)
{
  return mrb_obj_is_kind_of(state, from_value(object), class_ptr(klass)) ? Qtrue : Qfalse;
}

VALUE
rb_obj_as_string(VALUE object)
{
  return to_value(mrb_obj_as_string(state, from_value(object)));
}

int
rb_respond_to(VALUE object, ID name)
{
  return RTEST(rb_funcall(object, rb_intern("respond_to?"), 1, ID2SYM(name)));
}

VALUE
rb_iv_set(VALUE object, const char *name, VALUE value)
{
  return rb_ivar_set(object, rb_intern(name), value);
}

VALUE
rb_iv_get(VALUE object, const char *name)
{
  return rb_ivar_get(object, rb_intern(name));
}

VALUE
rb_ivar_get(VALUE object, ID name)
{
  return held(mrb_iv_get(state, from_value(object), name));
}

VALUE
rb_ivar_set(VALUE object, ID name, VALUE value)
{
  mrb_value owner = from_value(object);
  if (mrb_exception_p(owner) && name == rb_intern("mesg")) mrb_exc_mesg_set(state, mrb_exc_ptr(owner), mrb_obj_as_string(state, from_value(value)));
  else if (mrb_exception_p(owner) && name == rb_intern("bt")) call_values(object, "set_backtrace", 1, &value);
  else mrb_iv_set(state, owner, name, from_value(value));
  return value;
}

VALUE
rb_funcall(VALUE receiver, ID name, int argc, ...)
{
  mrb_value values[ARGUMENTS_MAX];
  va_list list;
  if (argc > ARGUMENTS_MAX) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many arguments");
  va_start(list, argc);
  for (int i = 0; i < argc; i++) values[i] = from_value(va_arg(list, VALUE));
  va_end(list);
  return to_value(mrb_funcall_argv(state, from_value(receiver), name, argc, values));
}

VALUE
rb_funcallv(VALUE receiver, ID name, int argc, const VALUE *argv)
{
  mrb_value *values = mrb_malloc(state, sizeof(mrb_value) * (argc + 1));
  copy_arguments(values, argc, argv);
  mrb_value arguments = mrb_ary_new_from_values(state, argc, values);
  mrb_free(state, values);
  return to_value(mrb_funcall_argv(state, from_value(receiver), name, argc, RARRAY_PTR(arguments)));
}

VALUE
rb_require(const char *feature)
{
  return rb_funcall(cruby_api_class("Kernel"), rb_intern("require"), 1, rb_utf8_str_new_cstr(feature));
}

VALUE
rb_path_to_class(VALUE path)
{
  return rb_funcall(cruby_api_class("CRubyApi"), rb_intern("path_to_class"), 1, path);
}

VALUE
rb_check_funcall(VALUE receiver, ID name, int argc, const VALUE *argv)
{
  return rb_respond_to(receiver, name) ? rb_funcallv(receiver, name, argc, argv) : Qundef;
}

VALUE
rb_call_super(int argc, const VALUE *argv)
{
  struct RClass *owner = current_call->owner->super;
  mrb_value values[ARGUMENTS_MAX];
  mrb_method_t method = mrb_method_search_vm(state, &owner, current_call->name);
  if (argc > ARGUMENTS_MAX) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many arguments");
  if (MRB_METHOD_UNDEF_P(method)) {
    mrb_no_method_error(state, current_call->name, mrb_nil_value(), "super: no superclass method '%n'", current_call->name);
  }
  copy_arguments(values, argc, argv);
  if (!MRB_METHOD_PROC_P(method)) mrb_raise(state, ERROR_CLASS("NotImplementedError"), "super into a C function of PicoRuby");
  const struct RProc *proc = MRB_METHOD_PROC(method);
  if (!MRB_PROC_CFUNC_P(proc) || MRB_PROC_CFUNC(proc) != call_function) {
    return to_value(mrb_yield_with_class(state, mrb_obj_value((void *)proc), argc, values, from_value(current_call->self), owner));
  }
  struct REnv *environment = MRB_PROC_ENV(proc);
  call_t call = *current_call;
  call.function = (void (*)(void))mrb_cptr(environment->stack[0]);
  call.expected = (int)mrb_integer(environment->stack[1]);
  if (call.expected >= 0 && argc != call.expected) mrb_argnum_error(state, argc, call.expected, call.expected);
  call.argc = argc;
  for (int i = 0; i < argc; i++) call.argv[i] = argv[i];
  call.owner = owner;
  call.caller = current_call;
  current_call = &call;
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(state, call_body, &call, &failed);
  current_call = call.caller;
  if (failed) mrb_exc_raise(state, result);
  return to_value(result);
}

int
rb_block_given_p(void)
{
  return current_call && !mrb_nil_p(current_call->block);
}

void
rb_need_block(void)
{
  if (!rb_block_given_p()) mrb_raise(state, ERROR_CLASS("LocalJumpError"), "no block given (yield)");
}

VALUE
rb_block_proc(void)
{
  if (!rb_block_given_p()) mrb_raise(state, ERROR_CLASS("ArgumentError"), "tried to create Proc object without a block");
  return to_value(current_call->block);
}

VALUE
rb_yield(VALUE value)
{
  rb_need_block();
  return to_value(mrb_yield(state, current_call->block, from_value(value)));
}

static mrb_value
call_block(mrb_state *mrb, mrb_value self)
{
  const mrb_value *argv;
  mrb_value block;
  mrb_int argc;
  mrb_get_args(mrb, "*&", &argv, &argc, &block);
  VALUE values[ARGUMENTS_MAX];
  if (argc > ARGUMENTS_MAX) mrb_argnum_error(mrb, argc, 0, ARGUMENTS_MAX);
  for (mrb_int i = 0; i < argc; i++) values[i] = to_value(argv[i]);
  rb_block_call_func *function = (rb_block_call_func *)mrb_cptr(mrb_proc_cfunc_env_get(mrb, 0));
  VALUE data = to_value(mrb_proc_cfunc_env_get(mrb, 1));
  mrb_value result = from_value(function(argc > 0 ? values[0] : Qnil, data, (int)argc, values, to_value(block)));
  mrb_gc_protect(mrb, result);
  keep_marked_objects(mrb_proc_cfunc_env_get(mrb, 2));
  return result;
}

static mrb_value
block_of(rb_block_call_func *function, VALUE data)
{
  mrb_value environment[3] = { mrb_cptr_value(state, (void *)function), from_value(data), from_value(current_call->self) };
  return mrb_obj_value(mrb_proc_new_cfunc_with_env(state, call_block, 3, environment));
}

typedef struct {
  mrb_value receiver, block;
  mrb_sym name;
  int argc;
  mrb_value argv[ARGUMENTS_MAX];
} block_call_t;

static mrb_value
block_call_body(mrb_state *mrb, void *data)
{
  block_call_t *call = data;
  return mrb_funcall_with_block(mrb, call->receiver, call->name, call->argc, call->argv, call->block);
}

VALUE
rb_block_call(VALUE receiver, ID name, int argc, const VALUE *argv, rb_block_call_func *function, VALUE data)
{
  block_call_t body = { from_value(receiver), block_of(function, data), name, argc };
  if (argc > ARGUMENTS_MAX) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many arguments");
  copy_arguments(body.argv, argc, argv);
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(state, block_call_body, &body, &failed);
  current_call = call;
  if (!failed) return to_value(result);
  if (mrb_exception_p(result) && mrb_obj_ptr(result)->c == state->eException_class && mrb_true_p(mrb_iv_get(state, result, hidden_name("__iter_break__")))) return Qnil;
  mrb_exc_raise(state, result);
}

void
rb_iter_break(void)
{
  mrb_value stop = mrb_exc_new_lit(state, state->eException_class, "break");
  mrb_iv_set(state, stop, hidden_name("__iter_break__"), mrb_true_value());
  mrb_exc_raise(state, stop);
}

VALUE
rb_catch(const char *tag, rb_block_call_func *function, VALUE data)
{
  mrb_value name = mrb_symbol_value(rb_intern(tag));
  return to_value(mrb_funcall_with_block(state, mrb_obj_value(state->kernel_module), rb_intern("catch"), 1, &name, block_of(function, data)));
}

static VALUE
binary(mrb_value string)
{
  RSTR_ENCODING_SET(mrb_str_ptr(string), MRB_STR_ENCODING_BINARY);
  return to_value(string);
}

VALUE
rb_str_new(const char *bytes, long length)
{
  return binary(mrb_str_new(state, bytes, length));
}

VALUE
rb_utf8_str_new(const char *bytes, long length)
{
  return to_value(mrb_str_new(state, bytes, length));
}

VALUE
rb_utf8_str_new_cstr(const char *text)
{
  return rb_utf8_str_new(text, (long)strlen(text));
}

VALUE
rb_str_new_cstr(const char *text)
{
  return rb_str_new(text, (long)strlen(text));
}

VALUE
rb_str_new_frozen(VALUE string)
{
  mrb_value object = from_value(string);
  return mrb_frozen_p(mrb_basic_ptr(object)) ? string : rb_str_freeze(to_value(mrb_str_dup(state, object)));
}

VALUE
rb_str_buf_new(long capacity)
{
  return binary(mrb_str_new_capa(state, capacity));
}

static mrb_bool
ascii_only(const char *bytes, mrb_int length)
{
  for (mrb_int i = 0; i < length; i++) {
    if (bytes[i] & 0x80) return FALSE;
  }
  return TRUE;
}

static void
take_encoding(mrb_value string, const char *bytes, mrb_int length, mrb_bool binary)
{
  struct RString *text = mrb_str_ptr(string);
  if (RSTR_BINARY_P(text) == binary || mrb_frozen_p(text) || ascii_only(bytes, length) || !ascii_only(RSTR_PTR(text), RSTR_LEN(text))) return;
  mrb_str_modify(state, text);
  RSTR_ENCODING_SET(text, binary ? MRB_STR_ENCODING_BINARY : MRB_STR_ENCODING_UTF8);
}

VALUE
rb_str_concat(VALUE string, VALUE other)
{
  mrb_value added = from_value(other);
  if (mrb_string_p(added)) take_encoding(from_value(string), RSTRING_PTR(added), RSTRING_LEN(added), RSTR_BINARY_P(mrb_str_ptr(added)));
  mrb_str_append(state, from_value(string), from_value(other));
  return string;
}

VALUE
rb_str_cat(VALUE string, const char *bytes, long length)
{
  mrb_str_cat(state, from_value(string), bytes, length);
  return string;
}

VALUE
rb_str_cat_cstr(VALUE string, const char *text)
{
  return rb_str_cat(string, text, (long)strlen(text));
}

VALUE
rb_str_split(VALUE string, const char *separator)
{
  return rb_funcall(string, rb_intern("split"), 1, rb_utf8_str_new_cstr(separator));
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
  return rb_funcall(string, rb_intern("force_encoding"), 1, rb_utf8_str_new_cstr((encoding ? encoding : rb_ascii8bit_encoding())->name));
}

rb_encoding *
rb_default_internal_encoding(void)
{
  VALUE encoding = rb_funcall(cruby_api_class("Encoding"), rb_intern("default_internal"), 0);
  return NIL_P(encoding) ? NULL : rb_to_encoding(encoding);
}

rb_encoding *
rb_to_encoding(VALUE encoding)
{
  static rb_encoding *known;
  if (RB_TYPE_P(encoding, T_STRING)) encoding = rb_funcall(cruby_api_class("Encoding"), rb_intern("find"), 1, encoding);
  VALUE name = rb_funcall(encoding, rb_intern("name"), 0);
  const char *text = StringValueCStr(name);
  if (strcmp(text, "UTF-8") == 0) return rb_utf8_encoding();
  if (strcmp(text, "ASCII-8BIT") == 0 || strcmp(text, "BINARY") == 0) return rb_ascii8bit_encoding();
  rb_encoding *found = known;
  while (found && strcmp(found->name, text) != 0) found = found->next;
  if (found) return found;
  found = ruby_xmalloc(sizeof(rb_encoding));
  found->name = ruby_strdup(text);
  found->next = known;
  known = found;
  return found;
}

enum { ASCII8BIT_INDEX, UTF8_INDEX, USASCII_INDEX };

int
rb_ascii8bit_encindex(void)
{
  return ASCII8BIT_INDEX;
}

int
rb_utf8_encindex(void)
{
  return UTF8_INDEX;
}

int
rb_usascii_encindex(void)
{
  return USASCII_INDEX;
}

int
rb_enc_find_index(const char *name)
{
  if (strcasecmp(name, "UTF-8") == 0) return UTF8_INDEX;
  if (strcasecmp(name, "ASCII-8BIT") == 0 || strcasecmp(name, "BINARY") == 0) return ASCII8BIT_INDEX;
  return strcasecmp(name, "US-ASCII") == 0 ? USASCII_INDEX : -1;
}

int
rb_to_encoding_index(VALUE encoding)
{
  return rb_enc_find_index(rb_to_encoding(encoding)->name);
}

int
rb_enc_get_index(VALUE string)
{
  mrb_value text = from_value(string);
  if (!mrb_string_p(text)) return -1;
  if (strcmp(mrb_obj_classname(state, text), "Encoding::Name") == 0) return rb_enc_find_index(cruby_api_string_pointer(string));
  if (!RSTR_BINARY_P(mrb_str_ptr(text))) return UTF8_INDEX;
  mrb_value name = mrb_iv_get(state, text, mrb_intern_lit(state, "__encoding_name"));
  return mrb_nil_p(name) ? ASCII8BIT_INDEX : rb_enc_find_index(RSTRING_PTR(name));
}

rb_encoding *
rb_enc_get(VALUE string)
{
  switch (rb_enc_get_index(string)) {
    case ASCII8BIT_INDEX: return rb_ascii8bit_encoding();
    case UTF8_INDEX: return rb_utf8_encoding();
    default: return RB_TYPE_P(string, T_STRING) ? rb_to_encoding(rb_funcall(string, rb_intern("encoding"), 0)) : NULL;
  }
}

char *
rb_enc_left_char_head(const char *start, const char *position, const char *end, rb_encoding *encoding)
{
  if (encoding == rb_utf8_encoding()) {
    while (position > start && position < end && ((unsigned char)*position & 0xc0) == 0x80) position--;
  }
  return (char *)position;
}

VALUE
rb_enc_associate_index(VALUE string, int index)
{
  return rb_enc_associate(string, index == UTF8_INDEX ? rb_utf8_encoding() : rb_ascii8bit_encoding());
}

VALUE
rb_str_export_to_enc(VALUE string, rb_encoding *encoding)
{
  return string;
}

VALUE
rb_enc_str_new(const char *bytes, long length, rb_encoding *encoding)
{
  return !encoding || encoding == rb_utf8_encoding() ? rb_utf8_str_new(bytes, length) : rb_enc_associate(rb_str_new(bytes, length), encoding);
}

VALUE
rb_enc_str_new_cstr(const char *text, rb_encoding *encoding)
{
  return rb_enc_str_new(text, (long)strlen(text), encoding);
}

VALUE
rb_external_str_new_with_enc(const char *bytes, long length, rb_encoding *encoding)
{
  return rb_enc_str_new(bytes, length, encoding);
}

VALUE
rb_enc_str_buf_cat(VALUE string, const char *bytes, long length, rb_encoding *encoding)
{
  take_encoding(from_value(string), bytes, length, encoding == rb_ascii8bit_encoding());
  return rb_str_cat(string, bytes, length);
}

VALUE
rb_str_conv_enc(VALUE string, rb_encoding *from, rb_encoding *to)
{
  if (!to || to == from) return string;
  return rb_funcall(string, rb_intern("encode"), 1, rb_utf8_str_new_cstr(to->name));
}

VALUE
rb_enc_interned_str(const char *bytes, long length, rb_encoding *encoding)
{
  return rb_str_freeze(rb_enc_str_new(bytes, length, encoding));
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
rb_ary_new_from_args(long count, ...)
{
  VALUE array = rb_ary_new_capa(count);
  va_list list;
  va_start(list, count);
  for (long i = 0; i < count; i++) rb_ary_push(array, va_arg(list, VALUE));
  va_end(list);
  return array;
}

VALUE
rb_ary_new_from_values(long count, const VALUE *values)
{
  VALUE array = rb_ary_new_capa(count);
  for (long i = 0; i < count; i++) rb_ary_push(array, values[i]);
  return array;
}

VALUE
rb_assoc_new(VALUE first, VALUE second)
{
  return rb_ary_new_from_args(2, first, second);
}

VALUE
rb_ary_delete_at(VALUE array, long index)
{
  return rb_funcall(array, rb_intern("delete_at"), 1, cruby_api_integer(index));
}

VALUE
rb_range_beg_len(VALUE range, long *begin, long *length, long size, int raise)
{
  mrb_value object = from_value(range);
  mrb_int first, count;
  if (!mrb_range_p(object)) return Qfalse;
  enum mrb_range_beg_len found = mrb_range_beg_len(state, object, &first, &count, size, TRUE);
  if (found == MRB_RANGE_TYPE_MISMATCH) return Qfalse;
  if (found == MRB_RANGE_OUT) {
    if (raise) mrb_raisef(state, ERROR_CLASS("RangeError"), "%v out of range", object);
    return Qnil;
  }
  *begin = (long)first;
  *length = (long)count;
  return Qtrue;
}

VALUE
rb_ary_push(VALUE array, VALUE value)
{
  mrb_ary_push(state, from_value(array), from_value(value));
  return array;
}

VALUE
rb_ary_pop(VALUE array)
{
  return held(mrb_ary_pop(state, from_value(array)));
}

void
rb_ary_store(VALUE array, long index, VALUE value)
{
  mrb_ary_set(state, from_value(array), index, from_value(value));
}

VALUE
rb_ary_subseq(VALUE array, long begin, long length)
{
  return to_value(mrb_ary_new_from_values(state, length, RARRAY_PTR(from_value(array)) + begin));
}

VALUE
rb_ary_entry(VALUE array, long index)
{
  return held(mrb_ary_entry(from_value(array), index));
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
rb_hash_aref(VALUE hash, VALUE key)
{
  return held(mrb_hash_get(state, from_value(hash), from_value(key)));
}

VALUE
rb_hash_lookup(VALUE hash, VALUE key)
{
  return rb_hash_lookup2(hash, key, Qnil);
}

VALUE
rb_hash_lookup2(VALUE hash, VALUE key, VALUE fallback)
{
  mrb_value table = from_value(hash), name = from_value(key);
  if (fallback != Qundef) return held(mrb_hash_fetch(state, table, name, from_value(fallback)));
  return mrb_hash_key_p(state, table, name) ? to_value(mrb_hash_get(state, table, name)) : fallback;
}

static int
format_digit(const char **format)
{
  return **format >= '0' && **format <= '9' ? *(*format)++ - '0' : 0;
}

int
rb_scan_args(int argc, const VALUE *argv, const char *format, ...)
{
  int required = format_digit(&format);
  int optional = format_digit(&format);
  bool rest = *format == '*';
  if (rest) format++;
  int trailing = format_digit(&format);
  bool wants_keywords = *format == ':';
  if (wants_keywords) format++;
  bool wants_block = *format == '&';

  bool keywords = wants_keywords && argc > required + trailing && mrb_hash_p(from_value(argv[argc - 1]));
  int given = argc - (keywords ? 1 : 0);
  if (given < required + trailing || (!rest && given > required + optional + trailing)) {
    mrb_argnum_error(state, given, required + trailing, rest ? -1 : required + optional + trailing);
  }

  va_list list;
  va_start(list, format);
  int index = 0;
  int left = given - required - trailing;
  for (int i = 0; i < required; i++) {
    VALUE *slot = va_arg(list, VALUE *);
    if (slot) *slot = argv[index];
    index++;
  }
  for (int i = 0; i < optional; i++) {
    VALUE *slot = va_arg(list, VALUE *);
    VALUE value = left > 0 ? argv[index] : Qnil;
    if (left > 0) { index++; left--; }
    if (slot) *slot = value;
  }
  if (rest) {
    VALUE *slot = va_arg(list, VALUE *);
    VALUE values = rb_ary_new_capa(left);
    for (; left > 0; left--) rb_ary_push(values, argv[index++]);
    if (slot) *slot = values;
  }
  for (int i = 0; i < trailing; i++) {
    VALUE *slot = va_arg(list, VALUE *);
    if (slot) *slot = argv[index];
    index++;
  }
  if (wants_keywords) {
    VALUE *slot = va_arg(list, VALUE *);
    if (slot) *slot = keywords ? argv[argc - 1] : Qnil;
  }
  if (wants_block) {
    VALUE *slot = va_arg(list, VALUE *);
    if (slot) *slot = rb_block_given_p() ? rb_block_proc() : Qnil;
  }
  va_end(list);
  return given;
}

static void
raise_keywords(const char *problem, mrb_value names)
{
  mrb_value list = mrb_str_new_lit(state, "");
  for (mrb_int i = 0; i < RARRAY_LEN(names); i++) {
    if (i > 0) mrb_str_cat_lit(state, list, ", ");
    mrb_str_append(state, list, mrb_inspect(state, RARRAY_PTR(names)[i]));
  }
  mrb_raisef(state, ERROR_CLASS("ArgumentError"), "%s keyword%s: %v", problem, RARRAY_LEN(names) > 1 ? "s" : "", list);
}

int
rb_get_kwargs(VALUE hash, const ID *names, int required, int optional, VALUE *values)
{
  bool open = optional < 0;
  int count = required + (open ? -optional - 1 : optional);
  int found = 0;
  mrb_value missing = mrb_ary_new(state);
  mrb_value rest = NIL_P(hash) ? mrb_hash_new(state) : mrb_hash_dup(state, from_value(hash));
  for (int i = 0; i < count; i++) {
    mrb_value key = mrb_symbol_value(names[i]);
    bool given = mrb_hash_key_p(state, rest, key);
    mrb_value value = given ? mrb_hash_delete_key(state, rest, key) : mrb_nil_value();
    if (values) values[i] = given ? to_value(value) : Qundef;
    if (given) found++;
    else if (i < required) mrb_ary_push(state, missing, key);
  }
  if (RARRAY_LEN(missing) > 0) raise_keywords("missing", missing);
  if (!open && mrb_hash_size(state, rest) > 0) raise_keywords("unknown", mrb_hash_keys(state, rest));
  return found;
}

static mrb_value
format_text(const char *format, va_list list)
{
  mrb_value text = mrb_str_new(state, NULL, 0);
  while (*format) {
    if (*format != '%') {
      const char *start = format;
      while (*format && *format != '%') format++;
      mrb_str_cat(state, text, start, format - start);
      continue;
    }
    char specification[32] = "%";
    size_t length = 1;
    int longs = 0;
    format++;
    while (*format && strchr("-+ #0123456789.*hlzjt", *format) && length < 20) {
      if (*format == '*') {
        length += snprintf(specification + length, 12, "%d", va_arg(list, int));
      }
      else {
        if (strchr("lzjt", *format)) longs++;
        specification[length++] = *format;
      }
      format++;
    }
    if (*format == '\x01') {
      mrb_value object = from_value(va_arg(list, VALUE));
      mrb_str_append(state, text, specification[1] == '+' ? mrb_inspect(state, object) : mrb_obj_as_string(state, object));
      format++;
      continue;
    }
    specification[length] = *format;
    char small[64];
    char *buffer = small;
    int size = 0;
    double real;
    for (int pass = 0; pass < 2; pass++) {
      size_t capacity = pass == 0 ? sizeof(small) : (size_t)size + 1;
      va_list copy;
      va_copy(copy, list);
      switch (*format) {
        case 'd': case 'i': case 'u': case 'x': case 'X': case 'o': case 'c':
          size = longs ? snprintf(buffer, capacity, specification, va_arg(copy, long)) : snprintf(buffer, capacity, specification, va_arg(copy, int));
          break;
        case 'f': case 'g': case 'e':
          real = va_arg(copy, double);
          size = isfinite(real) ? snprintf(buffer, capacity, specification, real) : snprintf(buffer, capacity, "%s", isnan(real) ? "NaN" : real > 0 ? "Inf" : "-Inf");
          break;
        case 's':
          size = snprintf(buffer, capacity, specification, va_arg(copy, const char *));
          break;
        case 'p':
          size = snprintf(buffer, capacity, "0x%0*lx", (int)sizeof(void *) * 2, (unsigned long)va_arg(copy, void *));
          break;
        case '%':
          size = snprintf(buffer, capacity, "%%");
          break;
        default:
          va_end(copy);
          mrb_raise(state, ERROR_CLASS("ArgumentError"), "malformed format string");
      }
      va_end(copy);
      if ((size_t)size < capacity) break;
      buffer = mrb_malloc(state, (size_t)size + 1);
    }
    mrb_str_cat(state, text, buffer, size);
    if (buffer != small) mrb_free(state, buffer);
    switch (*format) {
      case 'f': case 'g': case 'e': (void)va_arg(list, double); break;
      case 's': (void)va_arg(list, const char *); break;
      case 'p': (void)va_arg(list, void *); break;
      case '%': break;
      default:
        if (longs) (void)va_arg(list, long);
        else (void)va_arg(list, int);
    }
    format++;
  }
  return text;
}

VALUE
rb_vsprintf(const char *format, va_list list)
{
  va_list copy;
  va_copy(copy, list);
  mrb_value text = format_text(format, copy);
  va_end(copy);
  return to_value(text);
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

void
rb_error_arity(int argc, int min, int max)
{
  mrb_argnum_error(state, argc, min, max);
}

void
rb_bug(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  vfprintf(stderr, format, list);
  va_end(list);
  abort();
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

void
rb_memerror(void)
{
  mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
}

void
rb_exc_raise(VALUE exception)
{
  mrb_exc_raise(state, from_value(exception));
}

VALUE
rb_exc_new_cstr(VALUE klass, const char *message)
{
  return rb_exc_new_str(klass, rb_utf8_str_new_cstr(message));
}

VALUE
rb_exc_new_str(VALUE klass, VALUE message)
{
  return to_value(mrb_exc_new_str(state, class_ptr(klass), from_value(message)));
}

static void
keep(mrb_value *slot, mrb_value value)
{
  mrb_value previous = *slot;
  if (!mrb_immediate_p(value)) mrb_gc_register(state, value);
  *slot = value;
  if (!mrb_immediate_p(previous)) mrb_gc_unregister(state, previous);
}

VALUE
rb_errinfo(void)
{
  return mrb_exception_p(errinfo) ? to_value(errinfo) : Qnil;
}

void
rb_set_errinfo(VALUE exception)
{
  keep(&errinfo, from_value(exception));
}

VALUE
rb_protect(VALUE (*body)(VALUE), VALUE argument, int *tag)
{
  body_t data = { body, argument };
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(state, ensure_body, &data, &failed);
  current_call = call;
  if (tag) *tag = failed ? TAG_RAISE : 0;
  if (!failed) return to_value(result);
  keep(&errinfo, result);
  keep(&jump, result);
  return Qnil;
}

void
rb_jump_tag(int tag)
{
  mrb_value raised = mrb_nil_p(errinfo) ? jump : errinfo;
  mrb_gc_protect(state, raised);
  keep(&errinfo, mrb_nil_value());
  keep(&jump, mrb_nil_value());
  mrb_exc_raise(state, raised);
}

VALUE
rb_rescue(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*rescue)(VALUE, VALUE), VALUE rescue_argument)
{
  body_t data = { body, body_argument };
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(state, ensure_body, &data, &failed);
  current_call = call;
  if (!failed) return to_value(result);
  if (mrb_break_p(result) || !mrb_obj_is_kind_of(state, result, ERROR_CLASS("StandardError"))) mrb_exc_raise(state, result);
  return rescue ? rescue(rescue_argument, to_value(result)) : Qnil;
}

VALUE
rb_rescue2(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*rescue)(VALUE, VALUE), VALUE rescue_argument, ...)
{
  body_t data = { body, body_argument };
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = mrb_protect_error(state, ensure_body, &data, &failed);
  current_call = call;
  if (!failed) return to_value(result);
  mrb_bool rescued = FALSE;
  va_list classes;
  va_start(classes, rescue_argument);
  for (VALUE klass; !mrb_break_p(result) && !rescued && (klass = va_arg(classes, VALUE)) != 0;) rescued = mrb_obj_is_kind_of(state, result, class_ptr(klass));
  va_end(classes);
  if (!rescued) mrb_exc_raise(state, result);
  return rescue ? rescue(rescue_argument, to_value(result)) : Qnil;
}

VALUE
rb_thread_create(VALUE (*function)(void *), void *argument)
{
  return rb_funcall((VALUE)mrb_ptr(mrb_const_get(state, mrb_obj_value(state->object_class), mrb_intern_lit(state, "CRubyApi"))), rb_intern("ended_thread"), 0);
}

static pthread_t main_thread;

int
ruby_native_thread_p(void)
{
  if (pthread_equal(main_thread, pthread_self())) return 1;
  fputs("PicoRuby cannot run a callback of ffi on a thread that a C library started\n", stderr);
  abort();
}

VALUE
rb_obj_is_instance_of(VALUE object, VALUE klass)
{
  return mrb_obj_is_instance_of(state, from_value(object), class_ptr(klass)) ? Qtrue : Qfalse;
}

VALUE
rb_obj_dup(VALUE object)
{
  return to_value(mrb_obj_dup(state, from_value(object)));
}

VALUE
rb_ary_dup(VALUE array)
{
  return rb_obj_dup(array);
}

VALUE
rb_str_to_str(VALUE object)
{
  return to_value(mrb_ensure_string_type(state, from_value(object)));
}

void
rb_define_attr(VALUE klass, const char *name, int read, int write)
{
  VALUE symbol = ID2SYM(rb_intern(name));
  if (read) rb_funcall(klass, rb_intern("attr_reader"), 1, symbol);
  if (write) rb_funcall(klass, rb_intern("attr_writer"), 1, symbol);
}

VALUE
rb_thread_current(void)
{
  return rb_funcall(cruby_api_class("Thread"), rb_intern("current"), 0);
}

VALUE
rb_thread_local_aref(VALUE thread, ID name)
{
  return rb_funcall(thread, rb_intern("[]"), 1, ID2SYM(name));
}

VALUE
rb_thread_local_aset(VALUE thread, ID name, VALUE value)
{
  return rb_funcall(thread, rb_intern("[]="), 2, ID2SYM(name), value);
}

static void
warn(VALUE category, const char *format, va_list list)
{
  rb_funcall(cruby_api_class("CRubyApi"), rb_intern("warning"), 2, rb_vsprintf(format, list), category);
}

void
rb_warning(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  warn(Qnil, format, list);
  va_end(list);
}

void
rb_category_warning(rb_warning_category_t category, const char *format, ...)
{
  va_list list;
  VALUE name = category == RB_WARN_CATEGORY_NONE ? Qnil : ID2SYM(rb_intern(category == RB_WARN_CATEGORY_DEPRECATED ? "deprecated" : "experimental"));
  va_start(list, format);
  warn(name, format, list);
  va_end(list);
}

typedef struct entry {
  st_data_t key;
  st_data_t value;
  struct entry *next;
} entry_t;

struct cruby_api_table {
  entry_t **buckets;
  size_t size;
  size_t count;
};

static entry_t **
table_slot(st_table *table, st_data_t key)
{
  entry_t **slot = &table->buckets[((uint64_t)key * 0x9e3779b97f4a7c15u >> 32) % table->size];
  while (*slot && (*slot)->key != key) slot = &(*slot)->next;
  return slot;
}

st_table *
st_init_numtable_with_size(size_t size)
{
  st_table *table = ruby_xmalloc(sizeof(st_table));
  table->size = size > 8 ? size : 8;
  table->count = 0;
  table->buckets = ruby_xcalloc(table->size, sizeof(entry_t *));
  return table;
}

st_table *
st_init_numtable(void)
{
  return st_init_numtable_with_size(8);
}

static void
table_grow(st_table *table)
{
  entry_t **buckets = table->buckets;
  size_t size = table->size;
  table->size = size * 2;
  table->buckets = ruby_xcalloc(table->size, sizeof(entry_t *));
  for (size_t i = 0; i < size; i++) {
    for (entry_t *entry = buckets[i], *next; entry; entry = next) {
      next = entry->next;
      entry_t **slot = table_slot(table, entry->key);
      entry->next = NULL;
      *slot = entry;
    }
  }
  free(buckets);
}

int
st_insert(st_table *table, st_data_t key, st_data_t value)
{
  entry_t **slot = table_slot(table, key);
  if (*slot) {
    (*slot)->value = value;
    return 1;
  }
  if (table->count >= table->size) {
    table_grow(table);
    slot = table_slot(table, key);
  }
  *slot = ruby_xmalloc(sizeof(entry_t));
  **slot = (entry_t){ key, value, NULL };
  table->count++;
  return 0;
}

int
st_lookup(st_table *table, st_data_t key, st_data_t *value)
{
  entry_t *entry = *table_slot(table, key);
  if (entry && value) *value = entry->value;
  return entry != NULL;
}

int
st_delete(st_table *table, st_data_t *key, st_data_t *value)
{
  entry_t **slot = table_slot(table, *key);
  entry_t *entry = *slot;
  if (!entry) return 0;
  if (value) *value = entry->value;
  *slot = entry->next;
  free(entry);
  table->count--;
  return 1;
}

int
st_foreach(st_table *table, int (*function)(st_data_t, st_data_t, st_data_t), st_data_t argument)
{
  for (size_t i = 0; i < table->size; i++) {
    entry_t **slot = &table->buckets[i];
    while (*slot) {
      entry_t *entry = *slot;
      int result = function(entry->key, entry->value, argument);
      if (result == ST_STOP) return 0;
      if (result == ST_DELETE) {
        *slot = entry->next;
        free(entry);
        table->count--;
      }
      else {
        slot = &entry->next;
      }
    }
  }
  return 0;
}

void
st_free_table(st_table *table)
{
  for (size_t i = 0; i < table->size; i++) {
    for (entry_t *entry = table->buckets[i], *next; entry; entry = next) {
      next = entry->next;
      free(entry);
    }
  }
  free(table->buckets);
  free(table);
}

void *
rb_thread_call_without_gvl(void *(*function)(void *), void *argument, void (*unblock)(void *), void *unblock_argument)
{
  return function(argument);
}

void *
rb_thread_call_with_gvl(void *(*function)(void *), void *argument)
{
  return function(argument);
}

int
ruby_thread_has_gvl_p(void)
{
  return 1;
}

static VALUE
call_values(VALUE receiver, const char *name, int argc, const VALUE *argv)
{
  return rb_funcallv(receiver, rb_intern(name), argc, argv);
}

VALUE
cruby_api_enumerator(VALUE object, int argc, const VALUE *argv)
{
  VALUE arguments[ARGUMENTS_MAX + 1] = { ID2SYM(current_call->name) };
  memcpy(arguments + 1, argv, sizeof(VALUE) * (size_t)argc);
  return call_values(object, "to_enum", argc + 1, arguments);
}

ID
cruby_api_operator(int character)
{
  char name = (char)character;
  return mrb_intern(state, &name, 1);
}

VALUE
rb_apply(VALUE receiver, ID name, VALUE arguments)
{
  mrb_value values = mrb_ary_dup(state, from_value(arguments));
  return to_value(mrb_funcall_argv(state, from_value(receiver), name, RARRAY_LEN(values), RARRAY_PTR(values)));
}

VALUE
rb_singleton_class(VALUE object)
{
  return (VALUE)mrb_singleton_class_ptr(state, from_value(object));
}

VALUE
cruby_api_class_of(VALUE object)
{
  mrb_value value = from_value(object);
  return mrb_class_p(value) || mrb_module_p(value) ? rb_singleton_class(object) : (VALUE)mrb_class(state, value);
}

VALUE
rb_class_new(VALUE super)
{
  return call_values(cruby_api_class("Class"), "new", 1, &super);
}

const char *
rb_class2name(VALUE klass)
{
  return mrb_class_name(state, class_ptr(klass));
}

VALUE
rb_path2class(const char *path)
{
  return rb_path_to_class(rb_utf8_str_new_cstr(path));
}

VALUE
rb_rational_new(VALUE numerator, VALUE denominator)
{
  VALUE parts[2] = { numerator, denominator };
  return call_values(rb_mKernel, "Rational", 2, parts);
}

VALUE
rb_rational_num(VALUE rational)
{
  return call_values(rational, "numerator", 0, NULL);
}

VALUE
rb_rational_den(VALUE rational)
{
  return call_values(rational, "denominator", 0, NULL);
}

VALUE
rb_int_positive_pow(long base, unsigned long exponent)
{
  VALUE power = ULONG2NUM(exponent);
  return call_values(LONG2NUM(base), "**", 1, &power);
}

unsigned long
ruby_scan_digits(const char *text, ssize_t length, int base, size_t *read, int *overflow)
{
  unsigned long number = 0;
  size_t index = 0;
  *overflow = 0;
  while (length < 0 || index < (size_t)length) {
    int character = (unsigned char)text[index];
    int digit = isdigit(character) ? character - '0' : isalpha(character) ? tolower(character) - 'a' + 10 : base;
    if (digit >= base) break;
    if (__builtin_mul_overflow(number, (unsigned long)base, &number) || __builtin_add_overflow(number, (unsigned long)digit, &number)) *overflow = 1;
    index++;
  }
  *read = index;
  return number;
}

VALUE
rb_str_to_inum(VALUE string, int base, int strict)
{
  VALUE arguments[2] = { string, INT2FIX(base) };
  return strict ? call_values(rb_mKernel, "Integer", 2, arguments) : call_values(string, "to_i", 1, arguments + 1);
}

VALUE
rb_cstr_to_inum(const char *text, int base, int strict)
{
  return rb_str_to_inum(rb_utf8_str_new_cstr(text), base, strict);
}

VALUE
rb_num_coerce_cmp(VALUE left, VALUE right, ID name)
{
  VALUE arguments[3] = { left, right, ID2SYM(name) };
  return call_values(cruby_api_class("CRubyApi"), "coerce_compare", 3, arguments);
}

int
rb_cmpint(VALUE order, VALUE left, VALUE right)
{
  if (NIL_P(order)) {
    mrb_value other = from_value(right);
    mrb_value shown = mrb_immediate_p(other) || mrb_float_p(other) ? mrb_inspect(state, other) : mrb_str_new_cstr(state, mrb_obj_classname(state, other));
    mrb_raisef(state, ERROR_CLASS("ArgumentError"), "comparison of %s with %v failed: comparator returned nil", rb_obj_classname(left), shown);
  }
  long long number = cruby_api_long(order);
  return number > 0 ? 1 : number < 0 ? -1 : 0;
}

VALUE
rb_hash(VALUE object)
{
  return call_values(object, "hash", 0, NULL);
}

st_index_t
rb_memhash(const void *bytes, long length)
{
  st_index_t hash = (st_index_t)14695981039346656037ull;
  for (long i = 0; i < length; i++) hash = (hash ^ ((const unsigned char *)bytes)[i]) * (st_index_t)1099511628211ull;
  return hash;
}

int
rb_integer_pack(VALUE integer, void *words, size_t count, size_t size, size_t nails, int flags)
{
  if (count != 1 || size != sizeof(long long)) mrb_raise(state, ERROR_CLASS("NotImplementedError"), "rb_integer_pack packs one word of 64 bits");
  int sign = cruby_api_long(call_values(integer, "<=>", 1, &(VALUE){ INT2FIX(0) })) < 0 ? -1 : cruby_api_long(call_values(integer, "<=>", 1, &(VALUE){ INT2FIX(0) })) > 0 ? 1 : 0;
  int bits = cruby_api_int(call_values(integer, "bit_length", 0, NULL));
  if (bits > 64) {
    memset(words, 0, size);
    return sign * 2;
  }
  VALUE mask = cruby_api_unsigned_integer(UINT64_MAX);
  unsigned long long number = cruby_api_unsigned_long(call_values(integer, "&", 1, &mask));
  memcpy(words, &number, size);
  return bits == 64 && sign < 0 && number != 0 ? -2 : sign;
}

void
rb_include_module(VALUE module, VALUE included)
{
  mrb_include_module(state, class_ptr(module), class_ptr(included));
}

void
rb_extend_object(VALUE object, VALUE module)
{
  call_values(object, "extend", 1, &module);
}

void
rb_define_alias(VALUE klass, const char *name, const char *original)
{
  mrb_define_alias(state, class_ptr(klass), name, original);
}

int
rb_typeddata_is_kind_of(VALUE object, const rb_data_type_t *type)
{
  typed_data_t *typed = typed_data(from_value(object));
  for (const rb_data_type_t *own = typed ? typed->type : NULL; own; own = own->parent) {
    if (own == type) return 1;
  }
  return 0;
}

int
rb_ivar_defined(VALUE object, ID name)
{
  return mrb_iv_defined(state, from_value(object), name);
}

void
rb_check_frozen(VALUE object)
{
  mrb_check_frozen_value(state, from_value(object));
}

VALUE
rb_str_dup(VALUE string)
{
  return to_value(mrb_str_dup(state, from_value(string)));
}

VALUE
rb_str_plus(VALUE left, VALUE right)
{
  return to_value(mrb_str_plus(state, from_value(left), from_value(right)));
}

VALUE
rb_str_subseq(VALUE string, long begin, long length)
{
  VALUE arguments[2] = { LONG2NUM(begin), LONG2NUM(length) };
  return call_values(string, "byteslice", 2, arguments);
}

VALUE
rb_f_sprintf(int argc, const VALUE *argv)
{
  return call_values(rb_mKernel, "format", argc, argv);
}

VALUE
rb_str_format(int argc, const VALUE *argv, VALUE format)
{
  VALUE arguments[ARGUMENTS_MAX] = { format };
  if (argc >= ARGUMENTS_MAX) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many arguments");
  memcpy(arguments + 1, argv, sizeof(VALUE) * (size_t)argc);
  return rb_f_sprintf(argc + 1, arguments);
}

VALUE
rb_str_encode(VALUE string, VALUE encoding, int flags, VALUE options)
{
  return call_values(string, "encode", 1, &encoding);
}

VALUE
rb_sym2str(VALUE symbol)
{
  return to_value(mrb_sym_str(state, mrb_symbol(from_value(symbol))));
}

VALUE
rb_enc_from_encoding(rb_encoding *encoding)
{
  if (!encoding) return Qnil;
  if (encoding == rb_utf8_encoding()) return call_values(rb_utf8_str_new("", 0), "encoding", 0, NULL);
  if (encoding == rb_ascii8bit_encoding()) return call_values(rb_str_new("", 0), "encoding", 0, NULL);
  return call_values(cruby_api_class("Encoding"), "find", 1, &(VALUE){ rb_utf8_str_new_cstr(encoding->name) });
}

int
rb_enc_str_asciionly_p(VALUE string)
{
  return RTEST(call_values(string, "ascii_only?", 0, NULL));
}

VALUE
rb_hash_delete(VALUE hash, VALUE key)
{
  return held(mrb_hash_delete_key(state, from_value(hash), from_value(key)));
}

void
cruby_api_hash_foreach(VALUE hash, int (*function)(VALUE, VALUE, VALUE), VALUE argument, bool keeps_nothing)
{
  mrb_value table = from_value(hash);
  mrb_value keys = mrb_hash_keys(state, table);
  int arena = mrb_gc_arena_save(state);
  for (mrb_int i = 0; i < RARRAY_LEN(keys); i++) {
    mrb_value key = RARRAY_PTR(keys)[i];
    int next = function(to_value(key), to_value(mrb_hash_get(state, table, key)), argument);
    if (next == ST_DELETE) mrb_hash_delete_key(state, table, key);
    if (keeps_nothing) mrb_gc_arena_restore(state, arena);
    if (next == ST_STOP) break;
  }
}

void
rb_sys_fail(const char *message)
{
  mrb_sys_fail(state, message);
  abort();
}

static void
warn_always(const char *format, va_list list, VALUE category)
{
  VALUE arguments[2] = { rb_vsprintf(format, list), category };
  call_values(cruby_api_class("CRubyApi"), "warn_always", 2, arguments);
}

void
rb_warn(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  warn_always(format, list, Qnil);
  va_end(list);
}

void
rb_category_warn(rb_warning_category_t category, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  warn_always(format, list, category == RB_WARN_CATEGORY_DEPRECATED ? ID2SYM(rb_intern("deprecated")) : category == RB_WARN_CATEGORY_EXPERIMENTAL ? ID2SYM(rb_intern("experimental")) : Qnil);
  va_end(list);
}

VALUE
rb_marshal_load(VALUE source)
{
  return call_values(cruby_api_class("Marshal"), "load", 1, &source);
}

VALUE
rb_gv_get(const char *name)
{
  return held(mrb_gv_get(state, *name == '$' ? rb_intern(name) : mrb_intern_str(state, mrb_format(state, "$%s", name))));
}

int
rb_proc_arity(VALUE proc)
{
  return cruby_api_int(call_values(proc, "arity", 0, NULL));
}

VALUE
rb_reg_new(const char *source, long length, int options)
{
  VALUE arguments[2] = { rb_str_new(source, length), INT2FIX(options) };
  return call_values(cruby_api_class("Regexp"), "new", 2, arguments);
}

VALUE
rb_reg_nth_match(int number, VALUE match)
{
  return NIL_P(match) ? Qnil : call_values(match, "[]", 1, &(VALUE){ INT2FIX(number) });
}

VALUE
rb_backref_get(void)
{
  return held(mrb_gv_get(state, rb_intern("$~")));
}

void
rb_backref_set(VALUE match)
{
  mrb_gv_set(state, rb_intern("$~"), from_value(match));
}

VALUE
cruby_api_string_class(void)
{
  return (VALUE)state->string_class;
}

VALUE
cruby_api_array_class(void)
{
  return (VALUE)state->array_class;
}

VALUE
cruby_api_hash_class(void)
{
  return (VALUE)state->hash_class;
}

VALUE
cruby_api_float_class(void)
{
  return (VALUE)state->float_class;
}

VALUE
cruby_api_integer_class(void)
{
  return (VALUE)state->integer_class;
}

int
cruby_api_frozen(VALUE object)
{
  mrb_value value = from_value(object);
  return mrb_immediate_p(value) || mrb_frozen_p(mrb_basic_ptr(value));
}

VALUE
rb_inspect(VALUE object)
{
  return to_value(mrb_inspect(state, from_value(object)));
}

VALUE
rb_str_tmp_new(long length)
{
  return binary(mrb_str_new(state, NULL, length));
}

VALUE
rb_str_new_shared(VALUE string)
{
  return rb_str_dup(string);
}

VALUE
rb_str_replace(VALUE string, VALUE other)
{
  return call_values(string, "replace", 1, &other);
}

void
rb_str_modify(VALUE string)
{
  mrb_str_modify(state, mrb_str_ptr(from_value(string)));
}

void
rb_str_set_len(VALUE string, long length)
{
  struct RString *pointer = mrb_str_ptr(from_value(string));
  mrb_str_modify(state, pointer);
  RSTR_SET_LEN(pointer, length);
  RSTR_PTR(pointer)[length] = '\0';
}

VALUE
rb_str_substr(VALUE string, long begin, long length)
{
  VALUE arguments[2] = { LONG2NUM(begin), LONG2NUM(length) };
  return call_values(string, "[]", 2, arguments);
}

VALUE
rb_str_intern(VALUE string)
{
  return to_value(mrb_str_intern(state, from_value(string)));
}

VALUE
rb_str_catf(VALUE string, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  mrb_value text = format_text(format, list);
  va_end(list);
  mrb_str_append(state, from_value(string), text);
  return string;
}

VALUE
rb_convert_type(VALUE value, int type, const char *name, const char *method)
{
  if (RB_TYPE_P(value, type)) return value;
  VALUE converted = rb_check_funcall(value, rb_intern(method), 0, NULL);
  if (converted == Qundef) rb_raise(rb_eTypeError, "no implicit conversion of %s into %s", conversion_name(from_value(value)), name);
  if (!RB_TYPE_P(converted, type)) {
    rb_raise(rb_eTypeError, "can't convert %s into %s (%s#%s gives %s)", rb_obj_classname(value), name, rb_obj_classname(value), method, rb_obj_classname(converted));
  }
  return converted;
}

double
rb_cstr_to_dbl(const char *text, int strict)
{
  char *end;
  double number = strtod(text, &end);
  if (strict && (end == text || *end)) rb_raise(rb_eArgError, "invalid value for Float(): \"%s\"", text);
  return number;
}

VALUE
rb_class_name(VALUE klass)
{
  return call_values(klass, "name", 0, NULL);
}

VALUE
rb_io_write(VALUE io, VALUE string)
{
  return call_values(io, "write", 1, &string);
}

VALUE
rb_io_flush(VALUE io)
{
  return call_values(io, "flush", 0, NULL);
}

VALUE
rb_obj_is_proc(VALUE object)
{
  return mrb_proc_p(from_value(object)) ? Qtrue : Qfalse;
}

VALUE
rb_proc_call_with_block(VALUE proc, int argc, const VALUE *argv, VALUE block)
{
  if (!NIL_P(block)) mrb_raise(state, ERROR_CLASS("NotImplementedError"), "rb_proc_call_with_block does not pass a block");
  return call_values(proc, "call", argc, argv);
}

VALUE
cruby_api_struct_get(VALUE structure, long index)
{
  return call_values(structure, "[]", 1, &(VALUE){ LONG2NUM(index) });
}

long
cruby_api_hash_size(VALUE hash)
{
  return (long)mrb_hash_size(state, from_value(hash));
}

int
rb_enc_str_coderange(VALUE string)
{
  const char *text = cruby_api_string_pointer(string);
  long length = cruby_api_string_length(string);
  long i = 0;
  uint64_t word;
  for (; i + (long)sizeof(word) <= length; i += sizeof(word)) {
    memcpy(&word, text + i, sizeof(word));
    if (word & 0x8080808080808080ull) break;
  }
  while (i < length && !((unsigned char)text[i] & 0x80)) i++;
  if (i == length) return ENC_CODERANGE_7BIT;
  return mrb_str_valid_encoding_p(state, from_value(string)) ? ENC_CODERANGE_VALID : ENC_CODERANGE_BROKEN;
}

long
rb_enc_strlen(const char *start, const char *end, rb_encoding *encoding)
{
  return encoding == rb_utf8_encoding() ? (long)mrb_utf8_strlen(start, end - start) : (long)(end - start);
}

VALUE
rb_ary_join(VALUE array, VALUE separator)
{
  return to_value(mrb_ary_join(state, from_value(array), from_value(separator)));
}

VALUE
rb_catch_obj(VALUE tag, rb_block_call_func *function, VALUE data)
{
  mrb_value label = from_value(tag);
  return to_value(mrb_funcall_with_block(state, mrb_obj_value(state->kernel_module), rb_intern("catch"), 1, &label, block_of(function, data)));
}

void
rb_throw_obj(VALUE tag, VALUE value)
{
  VALUE arguments[2] = { tag, value };
  call_values(rb_mKernel, "throw", 2, arguments);
  abort();
}

FILE *
rb_io_stdio_file(rb_io_t *file)
{
  int flags = fcntl(file->fd, F_GETFL);
  int access = flags & O_ACCMODE;
  return fdopen(file->fd, access == O_RDONLY ? "r" : access == O_WRONLY ? "w" : "r+");
}

static mrb_value
init_body(mrb_state *mrb, void *data)
{
  (*(void (**)(void))data)();
  return mrb_true_value();
}

ID
rb_intern3(const char *name, long length, rb_encoding *encoding)
{
  (void)encoding;
  return mrb_intern(state, name, (size_t)length);
}

int
cruby_api_positive(VALUE integer)
{
  return cruby_api_long(call_values(integer, "<=>", 1, &(VALUE){ INT2FIX(0) })) >= 0;
}

size_t
rb_absint_size(VALUE integer, int *leading_zero_bits)
{
  size_t bits = NUM2SIZET(call_values(call_values(integer, "abs", 0, NULL), "bit_length", 0, NULL));
  size_t bytes = (bits + 7) / 8;
  if (leading_zero_bits) *leading_zero_bits = (int)(bytes * 8 - bits);
  return bytes;
}

VALUE
rb_obj_clone(VALUE object)
{
  return call_values(object, "clone", 0, NULL);
}

VALUE
rb_String(VALUE object)
{
  return call_values(rb_mKernel, "String", 1, &object);
}

VALUE
rb_ary_includes(VALUE array, VALUE value)
{
  return call_values(array, "include?", 1, &value);
}

VALUE
rb_big2str(VALUE integer, int base)
{
  return call_values(integer, "to_s", 1, &(VALUE){ INT2FIX(base) });
}

VALUE
rb_complex_new(VALUE real, VALUE imaginary)
{
  VALUE parts[2] = { real, imaginary };
  return call_values(rb_mKernel, "Complex", 2, parts);
}

int
rb_const_defined_at(VALUE module, ID name)
{
  VALUE arguments[2] = { ID2SYM(name), Qfalse };
  return RTEST(call_values(module, "const_defined?", 2, arguments));
}

void
rb_gc_unregister_address(VALUE *variable)
{
  for (size_t i = globals_length; i-- > 0;) {
    if (globals[i] != variable) continue;
    globals[i] = globals[--globals_length];
    if ((mrb_int)globals_length < RARRAY_LEN(kept_globals)) mrb_ary_set(state, kept_globals, (mrb_int)globals_length, mrb_nil_value());
    return;
  }
}

VALUE
rb_gc_disable(void)
{
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = TRUE;
  return disabled ? Qtrue : Qfalse;
}

VALUE
rb_gc_enable(void)
{
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = FALSE;
  return disabled ? Qtrue : Qfalse;
}

VALUE
rb_class_inherited_p(VALUE klass, VALUE other)
{
  return call_values(klass, "<=", 1, &other);
}

st_index_t
rb_ivar_count(VALUE object)
{
  return (st_index_t)cruby_api_array_length(call_values(object, "instance_variables", 0, NULL)) + (mrb_exception_p(from_value(object)) ? 2 : 0);
}

void
cruby_api_ivar_foreach(VALUE object, int (*function)(ID, VALUE, VALUE), VALUE argument)
{
  if (mrb_exception_p(from_value(object))) {
    if (function(rb_intern("mesg"), to_value(mrb_exc_mesg_get(state, mrb_exc_ptr(from_value(object)))), argument) == ST_STOP) return;
    if (function(rb_intern("bt"), to_value(mrb_exc_backtrace(state, from_value(object))), argument) == ST_STOP) return;
  }
  VALUE names = call_values(object, "instance_variables", 0, NULL);
  for (long i = 0; i < cruby_api_array_length(names); i++) {
    ID name = SYM2ID(rb_ary_entry(names, i));
    if (function(name, rb_ivar_get(object, name), argument) == ST_STOP) return;
  }
}

VALUE
rb_str_resize(VALUE string, long length)
{
  mrb_str_resize(state, from_value(string), (mrb_int)length);
  return string;
}

rb_encoding *
rb_enc_find(const char *name)
{
  return rb_enc_from_index(rb_enc_find_index(name));
}

rb_encoding *
rb_enc_from_index(int index)
{
  if (index < 0) return NULL;
  return index == rb_ascii8bit_encindex() ? rb_ascii8bit_encoding() : rb_utf8_encoding();
}

VALUE
rb_obj_encoding(VALUE string)
{
  return rb_enc_from_encoding(rb_enc_get(string));
}

VALUE
rb_hash_clear(VALUE hash)
{
  return to_value(mrb_hash_clear(state, from_value(hash)));
}

VALUE
rb_hash_dup(VALUE hash)
{
  return call_values(hash, "dup", 0, NULL);
}

VALUE
rb_struct_define(const char *name, ...)
{
  VALUE members[ARGUMENTS_MAX];
  int count = 0;
  if (name) members[count++] = rb_utf8_str_new_cstr(name);
  va_list list;
  va_start(list, name);
  for (const char *member; count < ARGUMENTS_MAX && (member = va_arg(list, const char *)); count++) members[count] = ID2SYM(rb_intern(member));
  va_end(list);
  return call_values(cruby_api_class("Struct"), "new", count, members);
}

VALUE
rb_struct_new(VALUE klass, ...)
{
  VALUE values[ARGUMENTS_MAX];
  long count = cruby_api_array_length(call_values(klass, "members", 0, NULL));
  if (count > ARGUMENTS_MAX) mrb_raise(state, ERROR_CLASS("ArgumentError"), "too many members for rb_struct_new");
  va_list list;
  va_start(list, klass);
  for (long i = 0; i < count; i++) values[i] = va_arg(list, VALUE);
  va_end(list);
  return call_values(klass, "new", (int)count, values);
}

VALUE
rb_struct_alloc_noinit(VALUE klass)
{
  VALUE structure = call_values(klass, "allocate", 0, NULL);
  VALUE initialize = call_values(cruby_api_class("Struct"), "instance_method", 1, &(VALUE){ ID2SYM(rb_intern("initialize")) });
  call_values(initialize, "bind_call", 1, &structure);
  return structure;
}

VALUE
rb_struct_aset(VALUE structure, VALUE member, VALUE value)
{
  VALUE arguments[2] = { member, value };
  return call_values(structure, "[]=", 2, arguments);
}

VALUE
rb_struct_size(VALUE structure)
{
  return call_values(structure, "size", 0, NULL);
}

VALUE
rb_range_new(VALUE first, VALUE last, int excludes_last)
{
  return to_value(mrb_range_new(state, from_value(first), from_value(last), excludes_last != 0));
}

int
rb_range_values(VALUE range, VALUE *first, VALUE *last, int *excludes_last)
{
  if (!mrb_range_p(from_value(range))) return FALSE;
  *first = call_values(range, "begin", 0, NULL);
  *last = call_values(range, "end", 0, NULL);
  *excludes_last = RTEST(call_values(range, "exclude_end?", 0, NULL));
  return TRUE;
}

VALUE
rb_time_nano_new(time_t seconds, long nanoseconds)
{
  VALUE arguments[3] = { LL2NUM(seconds), LONG2NUM(nanoseconds), ID2SYM(rb_intern("nsec")) };
  return call_values(rb_cTime, "at", 3, arguments);
}

struct timespec
rb_time_timespec(VALUE time)
{
  return (struct timespec){ .tv_sec = (time_t)NUM2LL(call_values(time, "to_i", 0, NULL)), .tv_nsec = NUM2LONG(call_values(time, "nsec", 0, NULL)) };
}

VALUE
rb_reg_new_str(VALUE source, int options)
{
  VALUE arguments[2] = { source, INT2FIX(options) };
  return call_values(cruby_api_class("Regexp"), "new", 2, arguments);
}

void
cruby_api_load(mrb_state *mrb, void (*init)(void))
{
  mrb_bool failed = FALSE;
  mrb_state *saved = state;
  state = mrb;
  mrb_value result = mrb_protect_error(mrb, init_body, &init, &failed);
  keep_globals();
  mrb_ary_clear(mrb, wrapped);
  state = saved;
  if (failed) mrb_exc_raise(mrb, result);
}

void
mrb_picoruby_cruby_api_gem_init(mrb_state *mrb)
{
  main_thread = pthread_self();
  errinfo = mrb_nil_value();
  jump = mrb_nil_value();
  wrapped = mrb_ary_new(mrb);
  mrb_gc_register(mrb, wrapped);
  kept_globals = mrb_ary_new(mrb);
  mrb_gc_register(mrb, kept_globals);
}

void
mrb_picoruby_cruby_api_gem_final(mrb_state *mrb)
{
}
