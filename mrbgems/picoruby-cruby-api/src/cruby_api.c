#include <fcntl.h>
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <setjmp.h>
#include <stdarg.h>

#include "cruby.h"
#include "cruby_api.h"

typedef struct call {
  void (*function)(void);
  int expected;
  int argc;
  const VALUE *argv;
  VALUE self;
  mrb_value block;
  mrb_sym name;
  bool keywords;
  struct RClass *owner;
  struct call *caller;
} call_t;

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

/* CRuby's GC finds the objects that C code holds in its variables by scanning the C stack. mruby's keeps whatever a C function
   made until it returns. So when a function has made many, its part of the arena becomes what the stack still names. */
#ifdef MRB_GC_STRESS
#define COLLECT_AFTER 0
#else
#define COLLECT_AFTER 4096
#endif
typedef struct {
  const char *stack;
  int arena, limit;
} scope_t;
static scope_t scope = { NULL, 0, INT_MAX };
static struct RClass *buffer_class;
static void collect(VALUE held_now);

static inline void
collect_when_many(VALUE held_now)
{
  if (state->gc.arena_idx > scope.limit) collect(held_now);
}

/* Runs C code of an extension; what the arena holds by then stays. `stack` is where the frames of the running call begin. */
static mrb_value
run_scoped(const char *stack, mrb_protect_error_func *body, void *data, mrb_bool *failed)
{
  scope_t saved = scope;
  int arena = mrb_gc_arena_save(state);
  scope = (scope_t){ stack ? stack : saved.stack, arena, arena + COLLECT_AFTER };
  mrb_value result = mrb_protect_error(state, body, data, failed);
  scope = saved;
  if (scope.limit < arena + COLLECT_AFTER) scope.limit = arena + COLLECT_AFTER;
  return result;
}

/* Runs a function for C code on another thread, whose stack collect does not see: what it makes stays until the call ends. */
void *
cruby_api_run_kept(void *(*function)(void *), void *argument)
{
  int limit = scope.limit;
  scope.limit = INT_MAX;
  void *result = function(argument);
  scope.limit = limit;
  scope.arena = mrb_gc_arena_save(state);
  return result;
}

static void free_typed_data(mrb_state *mrb, void *pointer);
static void free_boxed_number(mrb_state *mrb, void *pointer);
static const struct mrb_data_type typed_data_type = { "typed data", free_typed_data };
static const struct mrb_data_type boxed_number_type = { "number", free_boxed_number };

static bool
embedded(const typed_data_t *typed)
{
  return (typed->type & TYPED_DATA_EMBEDDED) != 0;
}

static const rb_data_type_t *
type_of(const typed_data_t *typed)
{
  return (const rb_data_type_t *)(typed->type & TYPED_DATA_PTR_MASK);
}

static void *
data_of(typed_data_t *typed)
{
  return embedded(typed) ? (void *)&typed->data : typed->data;
}

static void
free_typed_data(mrb_state *mrb, void *pointer)
{
  typed_data_t *typed = pointer;
  RUBY_DATA_FUNC function = type_of(typed)->function.dfree;
  void *data = data_of(typed);
  if (data && function == RUBY_TYPED_DEFAULT_FREE) {
    if (!embedded(typed)) free(data);
  }
  else if (data && function) {
    function(data);
  }
  free(typed);
}

static void
free_boxed_number(mrb_state *mrb, void *pointer)
{
  mrb_free(mrb, pointer);
}

/* An ID below 256 is the character of an operator, as in rb_funcall(a, '+', 1, b). Any other is a symbol of mruby moved up by ID_OFFSET. */
#define ID_OFFSET 256
static mrb_sym operators[256];

static mrb_sym
sym_of(ID id)
{
  if (id >= ID_OFFSET) return (mrb_sym)(id - ID_OFFSET);
  if (!operators[id]) operators[id] = mrb_intern(state, &(char){ (char)id }, 1);
  return operators[id];
}

static ID
id_of(mrb_sym symbol)
{
  return (ID)symbol + ID_OFFSET;
}

static mrb_sym
intern(const char *name)
{
  return mrb_intern_cstr(state, name);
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
integer(long long number)
{
  if (number > INTPTR_MAX >> 1 || number < INTPTR_MIN >> 1) return box_number(mrb_int_value(state, (mrb_int)number));
  return ((VALUE)(intptr_t)number << 1) | 1;
}

static VALUE
to_value(mrb_value value)
{
  if (mrb_nil_p(value)) return Qnil;
  switch (mrb_type(value)) {
    case MRB_TT_FALSE: return Qfalse;
    case MRB_TT_TRUE: return Qtrue;
    case MRB_TT_INTEGER: return integer(mrb_integer(value));
    case MRB_TT_SYMBOL: return rb_id2sym(id_of(mrb_symbol(value)));
    case MRB_TT_FLOAT: return rb_float_new(mrb_float(value));
    default: return (VALUE)mrb_ptr(value);
  }
}

static VALUE
held(mrb_value value)
{
  mrb_gc_protect(state, value);
  VALUE object = to_value(value);
  collect_when_many(object);
  return object;
}

/* A value from a function during which CRuby's GC could run too. Functions that only read an object do not come here, since C
   code calls them before the memory of a new object is filled in. */
static VALUE
made(mrb_value value)
{
  VALUE object = to_value(value);
  collect_when_many(object);
  return object;
}

static mrb_value
from_value(VALUE value)
{
  if (value == Qnil) return mrb_nil_value();
  if (value == Qfalse) return mrb_false_value();
  if (value == Qtrue) return mrb_true_value();
  if (value & 1) return mrb_int_value(state, (mrb_int)((intptr_t)value >> 1));
  if ((value & 3) == 2) return mrb_float_value(state, rb_num2dbl(value));
  if ((value & 0xff) == 0x0c) return mrb_symbol_value(sym_of(value >> 8));
  struct RData *data = (struct RData *)value;
  if (data->tt == MRB_TT_CDATA && data->type == &boxed_number_type) return *(mrb_value *)data->data;
  return mrb_obj_value((void *)value);
}

static VALUE class_named(const char *name);
static char *string_pointer(VALUE string);
static VALUE singleton_or_class(VALUE object);
static VALUE call_values(VALUE receiver, const char *name, int argc, const VALUE *argv);

static void
grow(void **items, size_t *capacity, size_t length, size_t size)
{
  if (length < *capacity) return;
  *capacity = *capacity ? *capacity * 2 : 64;
  *items = mrb_realloc(state, *items, *capacity * size);
}

static VALUE (*alloc_function(struct RClass *klass))(VALUE)
{
  mrb_sym name = intern("__alloc_function__");
  for (; klass; klass = klass->super) {
    if (klass->tt == MRB_TT_ICLASS) continue;
    mrb_value function = mrb_iv_get(state, mrb_obj_value(klass), name);
    if (mrb_cptr_p(function)) return (VALUE (*)(VALUE))mrb_cptr(function);
  }
  return NULL;
}

static uintptr_t serial;

/* Remembers that the C code of the running call has reached the object, whose marks may change until the call ends. */
static void
touch(mrb_value object, typed_data_t *typed)
{
  if (typed->fields_obj == serial) return;
  typed->fields_obj = serial;
  mrb_ary_push(state, wrapped, object);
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
  return name ? name : (name = intern("__marked_objects__"));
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
  const rb_data_type_t *type = type_of(typed);
  char *data = data_of(typed);
  typed->fields_obj = 0;
  if (!data || !type->function.dmark) return;
  marked_length = 0;
  if (type->flags & RUBY_TYPED_DECL_MARKING) {
    for (const size_t *offset = (const size_t *)(uintptr_t)type->function.dmark; *offset != RUBY_REF_END; offset++) rb_gc_mark(*(VALUE *)(data + *offset));
  }
  else {
    type->function.dmark(data);
  }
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
(rb_gc_mark)(VALUE object)
{
  if (object == Qfalse || (object & 7) != 0 || object == Qnil) return;
  grow((void **)&marked, &marked_capacity, marked_length, sizeof(VALUE));
  marked[marked_length++] = object;
}

void
(rb_gc_mark_locations)(const VALUE *start, const VALUE *end)
{
  while (start < end) rb_gc_mark(*start++);
}

void
(rb_global_variable)(VALUE *variable)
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

#ifndef MRB_HEAP_PAGE_SIZE
#define MRB_HEAP_PAGE_SIZE 1024
#endif

/* Keeps what the data that the running calls have reached hold in memory of their own, and answers how much that is */
static size_t
keep_wrapped(void)
{
  size_t work = 0;
  for (mrb_int i = 0; i < RARRAY_LEN(wrapped); i++) {
    mrb_value object = RARRAY_PTR(wrapped)[i];
    marked_length = 0;
    keep_marked_objects(object);
    if (mrb_data_p(object) && RDATA(object)->type == &typed_data_type) ((typed_data_t *)RDATA(object)->data)->fields_obj = serial;
    work += marked_length;
  }
  return work;
}

/* The layout of a page of mruby's heap, which gc.c keeps to itself */
typedef struct page {
  void *freelist;
  struct page *next, *free_next;
  mrb_bool old:1, region:1;
  void *objects[];
} page_t;

static const char **pages;
static size_t pages_length, pages_capacity;

static int
compare_pages(const void *a, const void *b)
{
  const char *x = *(const char *const *)a, *y = *(const char *const *)b;
  return x < y ? -1 : x > y;
}

/* The object of mruby that a word of the stack names, if it names one */
static struct RBasic *
object_at(uintptr_t word)
{
  if ((word & 7) || pages_length == 0) return NULL;
  size_t low = 0, high = pages_length;
  while (high - low > 1) {
    size_t middle = (low + high) / 2;
    if ((uintptr_t)pages[middle] <= word) low = middle;
    else high = middle;
  }
  size_t size = mrb_objspace_page_slot_size();
  uintptr_t offset = word - (uintptr_t)pages[low];
  if (word < (uintptr_t)pages[low] || offset >= MRB_HEAP_PAGE_SIZE * size || offset % size != 0) return NULL;
  struct RBasic *object = (struct RBasic *)word;
  int whites = 3;
  if (object->tt == MRB_TT_FREE || (object->gc_color & (state->gc.current_white_part ^ whites) & whites)) return NULL;
  return object;
}

static void
keep_named(const uintptr_t *from, const uintptr_t *to)
{
  for (; from < to; from++) {
    struct RBasic *object = object_at(*from);
    if (!object) continue;
    mrb_gc_protect(state, mrb_obj_value(object));
    if (object->tt == MRB_TT_STRING && object->c == buffer_class) {
      const struct RString *buffer = (const struct RString *)object;
      const uintptr_t *words = (const uintptr_t *)RSTR_PTR(buffer);
      for (mrb_int i = 0; i < RSTR_LEN(buffer) / (mrb_int)sizeof(uintptr_t); i++) {
        struct RBasic *inside = object_at(words[i]);
        if (inside) mrb_gc_protect(state, mrb_obj_value(inside));
      }
    }
  }
}

__attribute__((noinline, no_sanitize("address"))) static void
collect(VALUE held_now)
{
  volatile VALUE now = held_now;
  jmp_buf registers;
  const char *here = (const char *)&registers;
  if (!scope.stack || here > scope.stack || state->gc.iterating || state->gc.disabled) return;
  setjmp(registers);
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = TRUE;
  scope.limit = INT_MAX;
  size_t work = keep_wrapped();
  keep_globals();
  pages_length = 0;
  for (page_t *page = (page_t *)state->gc.heaps; page; page = page->next) {
    grow((void **)&pages, &pages_capacity, pages_length, sizeof(char *));
    pages[pages_length++] = (const char *)page->objects;
  }
  qsort(pages, pages_length, sizeof(char *), compare_pages);
  int before = state->gc.arena_idx;
  keep_named((const uintptr_t *)here, (const uintptr_t *)scope.stack);
  if (!RB_SPECIAL_CONST_P(now)) mrb_gc_protect(state, mrb_obj_value((void *)now));
  int found = state->gc.arena_idx - before;
  memmove(state->gc.arena + scope.arena, state->gc.arena + before, sizeof(state->gc.arena[0]) * (size_t)found);
  state->gc.arena_idx = scope.arena + found;
  scope.limit = state->gc.arena_idx + COLLECT_AFTER + (int)(work / 2);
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

VALUE rb_ll2inum(long long number) { return integer(number); }

static const char *
conversion_name(mrb_value value)
{
  if (mrb_nil_p(value)) return "nil";
  if (mrb_true_p(value)) return "true";
  if (mrb_false_p(value)) return "false";
  return mrb_obj_classname(state, value);
}

static long long
long_of(VALUE value)
{
  mrb_value number = from_value(value);
  if (mrb_integer_p(number)) return (long long)mrb_integer(number);
  if (mrb_bigint_p(number)) mrb_raise(state, ERROR_CLASS("RangeError"), "bignum too big to convert into 'long'");
  if (mrb_float_p(number)) {
    double real = mrb_float(number);
    if (real > -9223372036854777856.0 && real < 9223372036854775808.0) return (long long)real;
    rb_raise(rb_eRangeError, "float %-.10g out of range of integer", real);
  }
  if (!mrb_respond_to(state, number, intern("to_int"))) {
    mrb_raisef(state, ERROR_CLASS("TypeError"), "no implicit conversion of %s into Integer", conversion_name(number));
  }
  return (long long)mrb_as_int(state, mrb_funcall_argv(state, number, intern("to_int"), 0, NULL));
}

static VALUE
unsigned_integer(unsigned long long number)
{
  if (number <= INT64_MAX) return integer((long long)number);
  VALUE high = rb_funcall(integer((long long)(number >> 32)), rb_intern("<<"), 1, integer(32));
  return rb_funcall(high, rb_intern("|"), 1, integer((long long)(number & UINT32_MAX)));
}

static unsigned long long
unsigned_long(VALUE value)
{
  if (!mrb_bigint_p(from_value(value))) return (unsigned long long)long_of(value);
  if (NUM2INT(rb_funcall(value, rb_intern("bit_length"), 0)) > 64) {
    mrb_raise(state, ERROR_CLASS("RangeError"), "bignum too big to convert into 'unsigned long'");
  }
  VALUE low = rb_funcall(value, rb_intern("&"), 1, integer(UINT32_MAX));
  VALUE high = rb_funcall(rb_funcall(value, rb_intern(">>"), 1, integer(32)), rb_intern("&"), 1, integer(UINT32_MAX));
  return (unsigned long long)long_of(high) << 32 | (unsigned long long)long_of(low);
}

static int
int_of(VALUE value)
{
  long long number = long_of(value);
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
(rb_float_new)(double number)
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
(rb_num2dbl)(VALUE value)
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
(rb_Integer)(VALUE value)
{
  return rb_funcall(class_named("Kernel"), rb_intern("Integer"), 1, value);
}

VALUE
(rb_to_int)(VALUE value)
{
  mrb_value number = from_value(value);
  return mrb_integer_p(number) || mrb_bigint_p(number) ? value : integer(long_of(value));
}

ID
(rb_intern)(const char *name)
{
  return id_of(intern(name));
}

const char *
(rb_id2name)(ID id)
{
  return mrb_sym_name(state, sym_of(id));
}

VALUE
(rb_id2sym)(ID id)
{
  return ((VALUE)id << 8) | 0x0c;
}

static VALUE
class_named(const char *name)
{
  return (VALUE)mrb_class_ptr(mrb_const_get(state, mrb_obj_value(state->object_class), intern(name)));
}

static int
(ruby_type_of)(VALUE value)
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
    case MRB_TT_CDATA:
      if (RDATA(object)->type == &typed_data_type || RDATA(object)->type == NULL) return T_DATA;
      if (mrb_obj_is_kind_of(state, object, class_ptr(rb_cRegexp))) return T_REGEXP;
      if (mrb_obj_is_kind_of(state, object, class_ptr(rb_cIO))) return T_FILE;
      return mrb_obj_is_kind_of(state, object, class_ptr(rb_cMatch)) ? T_MATCH : T_DATA;
    case MRB_TT_RATIONAL: return T_RATIONAL;
    case MRB_TT_COMPLEX: return T_COMPLEX;
    case MRB_TT_RANGE:
    case MRB_TT_STRUCT: return T_STRUCT;
    default: return T_OBJECT;
  }
}

void
(rb_check_type)(VALUE value, int type)
{
  static const type_name_t names[] = {
    { "Object", T_OBJECT }, { "Class", T_CLASS }, { "Module", T_MODULE }, { "Float", T_FLOAT }, { "String", T_STRING },
    { "Array", T_ARRAY }, { "Hash", T_HASH }, { "Integer", T_FIXNUM }, { "Symbol", T_SYMBOL }, { "Data", T_DATA }
  };
  if (ruby_type_of(value) == type) return;
  const char *expected = "Object";
  for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
    if (names[i].type == type) expected = names[i].name;
  }
  mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected %s)", conversion_name(from_value(value)), expected);
}

static VALUE
string_value(volatile VALUE *value)
{
  mrb_value object = from_value(*value);
  if (mrb_string_p(object)) return *value;
  if (!mrb_respond_to(state, object, intern("to_str"))) {
    mrb_raisef(state, ERROR_CLASS("TypeError"), "no implicit conversion of %s into String", conversion_name(object));
  }
  *value = made(mrb_funcall_argv(state, object, intern("to_str"), 0, NULL));
  rb_check_type(*value, T_STRING);
  return *value;
}

char *
(rb_string_value_ptr)(volatile VALUE *value)
{
  return string_pointer(string_value(value));
}

char *
(rb_string_value_cstr)(volatile VALUE *value)
{
  mrb_value string = from_value(string_value(value));
  int width = memchr(RSTRING_PTR(string), 0, RSTRING_LEN(string)) ? rb_enc_mbminlen(rb_enc_get(*value)) : 1;
  if (width > 1) {
    /* The end of a string of wide characters is a wide one */
    static const char end[4];
    for (mrb_int i = 0; i + width <= RSTRING_LEN(string); i += width) {
      if (memcmp(RSTRING_PTR(string) + i, end, (size_t)width) == 0) mrb_raise(state, ERROR_CLASS("ArgumentError"), "string contains null char");
    }
    mrb_int length = RSTRING_LEN(string);
    string = mrb_str_new(state, NULL, length + width);
    memcpy(RSTRING_PTR(string), RSTRING_PTR(from_value(*value)), (size_t)length);
    memset(RSTRING_PTR(string) + length, 0, (size_t)width);
    mrb_ary_push(state, wrapped, string);
    return RSTRING_PTR(string);
  }
  if (memchr(RSTRING_PTR(string), 0, RSTRING_LEN(string))) mrb_raise(state, ERROR_CLASS("ArgumentError"), "string contains null byte");
  return (char *)mrb_string_cstr(state, string);
}

static char *
string_pointer(VALUE string)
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

static long
string_length(VALUE string)
{
  return (long)RSTR_LEN(mrb_str_ptr(from_value(string)));
}

static long
array_length(VALUE array)
{
  return (long)ARY_LEN(mrb_ary_ptr(from_value(array)));
}

const VALUE *
picoruby_array_values(VALUE array)
{
  long length = array_length(array);
  VALUE *values = (VALUE *)string_pointer(rb_str_new(NULL, (long)sizeof(VALUE) * (length + 1)));
  for (long i = 0; i < length; i++) values[i] = rb_ary_entry(array, i);
  return values;
}

VALUE
(rb_check_string_type)(VALUE value)
{
  if (RB_TYPE_P(value, T_STRING)) return value;
  VALUE string = rb_check_funcall(value, rb_intern("to_str"), 0, NULL);
  return string == Qundef ? Qnil : string;
}

VALUE
(rb_string_value)(volatile VALUE *value)
{
  return string_value(value);
}

VALUE
(rb_define_module)(const char *name)
{
  return (VALUE)mrb_define_module(state, name);
}

VALUE
(rb_define_module_under)(VALUE outer, const char *name)
{
  return (VALUE)mrb_define_module_under(state, class_ptr(outer), name);
}

VALUE
(rb_define_class_under)(VALUE outer, const char *name, VALUE super)
{
  return (VALUE)mrb_define_class_under(state, class_ptr(outer), name, class_ptr(super));
}

static mrb_value
call_body(mrb_state *mrb, void *data)
{
  call_t *call = data;
  const VALUE *v = call->argv;
  VALUE self = call->self;
  void (*function)(void) = call->function;
#define V VALUE
  switch (call->expected) {
    case -2: return from_value(((V (*)(V, V))function)(self, rb_ary_new_from_values(call->argc, v)));
    case -1: return from_value(((V (*)(int, const V *, V))function)(call->argc, v, self));
    case 0: return from_value(((V (*)(V))function)(self));
    case 1: return from_value(((V (*)(V, V))function)(self, v[0]));
    case 2: return from_value(((V (*)(V, V, V))function)(self, v[0], v[1]));
    case 3: return from_value(((V (*)(V, V, V, V))function)(self, v[0], v[1], v[2]));
    case 4: return from_value(((V (*)(V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3]));
    case 5: return from_value(((V (*)(V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4]));
    case 6: return from_value(((V (*)(V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5]));
    case 7: return from_value(((V (*)(V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6]));
    case 8: return from_value(((V (*)(V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7]));
    case 9: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8]));
    case 10: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9]));
    case 11: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10]));
    case 12: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11]));
    case 13: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12]));
    case 14: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12], v[13]));
    case 15: return from_value(((V (*)(V, V, V, V, V, V, V, V, V, V, V, V, V, V, V, V))function)(self, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12], v[13], v[14]));
    default: mrb_raise(mrb, ERROR_CLASS("ArgumentError"), "C function of too many arguments");
  }
#undef V
}

static uintptr_t last_serial;

static mrb_value
call_function(mrb_state *mrb, mrb_value self)
{
  const mrb_value *argv;
  mrb_int argc;
  call_t call;
  bool keywords = mrb->c->ci->kw;
  mrb_get_args(mrb, "*&", &argv, &argc, &call.block);
  /* mruby moves keywords into the arguments when there are any */
  call.keywords = keywords && !mrb->c->ci->kw;
  call.name = mrb->c->ci->mid;
  call.owner = mrb->c->ci->u.target_class;
  call.caller = current_call;
  call.function = (void (*)(void))mrb_cptr(mrb_proc_cfunc_env_get(mrb, 0));
  call.expected = (int)mrb_integer(mrb_proc_cfunc_env_get(mrb, 1));
  if (call.expected >= 0 && argc != call.expected) mrb_argnum_error(mrb, argc, call.expected, call.expected);

  mrb_state *saved_state = state;
  mrb_state *saved_global = global_mrb;
  uintptr_t saved_serial = serial;
  state = mrb;
  global_mrb = mrb;
  serial = ++last_serial;
  VALUE *values = argc > 1024 ? (VALUE *)RSTRING_PTR(mrb_str_new(mrb, NULL, argc * (mrb_int)sizeof(VALUE))) : alloca(sizeof(VALUE) * (size_t)(argc + 1));
  for (mrb_int i = 0; i < argc; i++) values[i] = to_value(argv[i]);
  call.argc = (int)argc;
  call.argv = values;
  call.self = to_value(self);
  protect_marked_objects(self);
  for (mrb_int i = 0; i < argc; i++) protect_marked_objects(argv[i]);
  mrb_int wrapped_start = RARRAY_LEN(wrapped);
  current_call = &call;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(__builtin_frame_address(0), call_body, &call, &failed);
  current_call = call.caller;
  while (RARRAY_LEN(wrapped) > wrapped_start) keep_marked_objects(mrb_ary_pop(mrb, wrapped));
  keep_globals();
  serial = saved_serial;
  global_mrb = saved_global;
  state = saved_state;
  if (failed) mrb_exc_raise(mrb, result);
  return result;
}

static void
define_method(struct RClass *klass, mrb_sym name, VALUE (*function)(ANYARGS), int argc, const char *visibility)
{
  mrb_value environment[2] = { mrb_cptr_value(state, (void *)function), mrb_int_value(state, argc) };
  struct RProc *proc = mrb_proc_new_cfunc_with_env(state, call_function, 2, environment);
  mrb_method_t method;
  MRB_METHOD_FROM_PROC(method, proc);
  mrb_define_method_raw(state, klass, name, method);
  if (!visibility) return;
  mrb_value symbol = mrb_symbol_value(name);
  mrb_funcall_argv(state, mrb_obj_value(klass), intern(visibility), 1, &symbol);
}

void
(rb_define_method)(VALUE klass, const char *name, VALUE (*function)(ANYARGS), int argc)
{
  define_method(class_ptr(klass), intern(name), function, argc, NULL);
}

void
(rb_define_method_id)(VALUE klass, ID name, VALUE (*function)(ANYARGS), int argc)
{
  define_method(class_ptr(klass), sym_of(name), function, argc, NULL);
}

void
(rb_define_private_method)(VALUE klass, const char *name, VALUE (*function)(ANYARGS), int argc)
{
  define_method(class_ptr(klass), intern(name), function, argc, "private");
}

void
(rb_define_protected_method)(VALUE klass, const char *name, VALUE (*function)(ANYARGS), int argc)
{
  define_method(class_ptr(klass), intern(name), function, argc, "protected");
}

void
(rb_define_singleton_method)(VALUE object, const char *name, VALUE (*function)(ANYARGS), int argc)
{
  define_method(mrb_singleton_class_ptr(state, from_value(object)), intern(name), function, argc, NULL);
}

void
(rb_define_module_function)(VALUE module, const char *name, VALUE (*function)(ANYARGS), int argc)
{
  define_method(class_ptr(module), intern(name), function, argc, "private");
  define_method(mrb_singleton_class_ptr(state, from_value(module)), intern(name), function, argc, NULL);
}

void
(rb_define_global_function)(const char *name, VALUE (*function)(ANYARGS), int argc)
{
  rb_define_module_function(rb_mKernel, name, function, argc);
}

VALUE
(rb_define_class)(const char *name, VALUE super)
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
(rb_define_alloc_func)(VALUE klass, VALUE (*function)(VALUE))
{
  define_method(mrb_singleton_class_ptr(state, from_value(klass)), intern("allocate"), (VALUE (*)(ANYARGS))allocate_instance, 0, NULL);
  rb_funcall(klass, rb_intern("extend"), 1, class_named("CRubyApiAllocation"));
  mrb_iv_set(state, from_value(klass), intern("__alloc_function__"), mrb_cptr_value(state, (void *)function));
  instances_hold_data(from_value(klass));
}

void
(rb_undef_alloc_func)(VALUE klass)
{
  MRB_UNDEF_ALLOCATOR(class_ptr(klass));
}

void
(rb_undef_method)(VALUE klass, const char *name)
{
  mrb_undef_method(state, class_ptr(klass), name);
}

void
(rb_const_set)(VALUE module, ID name, VALUE value)
{
  mrb_const_set(state, from_value(module), sym_of(name), from_value(value));
}

void
(rb_define_const)(VALUE module, const char *name, VALUE value)
{
  rb_const_set(module, rb_intern(name), value);
}

int
(rb_const_defined)(VALUE module, ID name)
{
  return mrb_const_defined(state, from_value(module), sym_of(name));
}

VALUE
(rb_const_remove)(VALUE module, ID name)
{
  return rb_funcall(module, rb_intern("remove_const"), 1, ID2SYM(name));
}

VALUE
(rb_const_get_at)(VALUE module, ID name)
{
  if (!mrb_const_defined_at(state, from_value(module), sym_of(name))) {
    mrb_name_error(state, sym_of(name), "uninitialized constant %v::%n", from_value(module), sym_of(name));
  }
  return rb_const_get(module, name);
}

static VALUE
wrap(VALUE klass, typed_data_t *typed)
{
  struct RClass *pointer = klass ? class_ptr(klass) : state->object_class;
  if (pointer != state->object_class && MRB_INSTANCE_TT(pointer) != MRB_TT_CDATA) MRB_SET_INSTANCE_TT(pointer, MRB_TT_CDATA);
  mrb_value object = mrb_obj_value(mrb_data_object_alloc(state, pointer, typed, &typed_data_type));
  typed->basic.flags = T_DATA;
  *(VALUE *)&typed->basic.klass = (VALUE)pointer;
  touch(object, typed);
  return (VALUE)mrb_ptr(object);
}

VALUE
(rb_data_typed_object_wrap)(VALUE klass, void *data, const rb_data_type_t *type)
{
  collect_when_many(klass);
  typed_data_t *typed = ruby_xcalloc(1, sizeof(typed_data_t));
  *(VALUE *)&typed->type = (VALUE)type;
  typed->data = data;
  return wrap(klass, typed);
}

VALUE
(rb_data_typed_object_zalloc)(VALUE klass, size_t size, const rb_data_type_t *type)
{
  if (!(type->flags & RUBY_TYPED_EMBEDDABLE)) return rb_data_typed_object_wrap(klass, ruby_xcalloc(1, size), type);
  collect_when_many(klass);
  typed_data_t *typed = ruby_xcalloc(1, sizeof(typed_data_t) + size);
  *(VALUE *)&typed->type = (VALUE)type | TYPED_DATA_EMBEDDED;
  return wrap(klass, typed);
}

void
(rb_unexpected_object_type)(VALUE object, const char *expected)
{
  mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected %s)", conversion_name(from_value(object)), expected);
}

void
(rb_unexpected_typeddata)(const rb_data_type_t *actual, const rb_data_type_t *expected)
{
  mrb_raisef(state, ERROR_CLASS("TypeError"), "wrong argument type %s (expected %s)", actual->wrap_struct_name, expected->wrap_struct_name);
}

void *
(rb_check_typeddata)(VALUE object, const rb_data_type_t *type)
{
  typed_data_t *typed = RB_SPECIAL_CONST_P(object) ? NULL : typed_data(from_value(object));
  if (!typed) rb_unexpected_object_type(object, type->wrap_struct_name);
  if (!rb_typeddata_inherited_p(type_of(typed), type)) rb_unexpected_typeddata(type_of(typed), type);
  touch(from_value(object), typed);
  return data_of(typed);
}

int
(rb_typeddata_inherited_p)(const rb_data_type_t *child, const rb_data_type_t *parent)
{
  return rbimpl_typeddata_inherited_p_inline(child, parent);
}

int
(rb_typeddata_is_kind_of)(VALUE object, const rb_data_type_t *type)
{
  typed_data_t *typed = RB_SPECIAL_CONST_P(object) ? NULL : typed_data(from_value(object));
  return typed && rb_typeddata_inherited_p(type_of(typed), type);
}

/* What RTYPEDDATA(object) and the like read. Those of an object with typed data are its own memory, the others a copy made for the reading. */
#define VIEWS 16
#define NEXT_VIEW(views) (memset(&views[(index = (index + 1) % VIEWS)], 0, sizeof(views[0])), &views[index])

static VALUE
flags_of(VALUE object, int type)
{
  VALUE flags = (VALUE)type;
  mrb_value value = from_value(object);
  if (mrb_immediate_p(value)) return flags | RUBY_FL_FREEZE;
  struct RBasic *basic = mrb_basic_ptr(value);
  if (basic->frozen) flags |= RUBY_FL_FREEZE;
  if (basic->tt == MRB_TT_SCLASS) flags |= RUBY_FL_SINGLETON;
  return flags;
}

struct RTypedData *
picoruby_rtypeddata(VALUE object)
{
  mrb_value value = from_value(object);
  typed_data_t *typed = typed_data(value);
  if (!typed) {
    static const rb_data_type_t other = { "Data of PicoRuby" };
    static struct RTypedData none;
    memset(&none, 0, sizeof(none));
    *(VALUE *)&none.type = (VALUE)&other;
    return &none;
  }
  touch(value, typed);
  return typed;
}

struct CRubyBasic *
picoruby_rbasic(VALUE object)
{
  static struct CRubyBasic views[VIEWS];
  static size_t index;
  int type = ruby_type_of(object);
  struct CRubyBasic *view;
  if (type == T_DATA) {
    typed_data_t *typed = typed_data(from_value(object));
    view = typed ? &typed->basic : NEXT_VIEW(views);
    view->flags = (view->flags & ~(VALUE)(T_MASK | RUBY_FL_FREEZE)) | flags_of(object, type);
  }
  else {
    view = NEXT_VIEW(views);
    view->flags = flags_of(object, type);
    if (type == T_STRING) view->flags |= picoruby_rstring(object)->basic.flags;
  }
  *(VALUE *)&view->klass = singleton_or_class(object);
  return view;
}

struct CRubyString *
picoruby_rstring(VALUE object)
{
  static struct CRubyString views[VIEWS];
  static size_t index;
  struct CRubyString *view = NEXT_VIEW(views);
  int encoding = rb_enc_get_index(object);
  view->basic.flags = flags_of(object, T_STRING) | RSTRING_NOEMBED | (VALUE)(encoding > RUBY_ENCODING_INLINE_MAX ? RUBY_ENCODING_INLINE_MAX : encoding) << RUBY_ENCODING_SHIFT;
  view->len = string_length(object);
  view->as.heap.ptr = string_pointer(object);
  return view;
}

struct CRubyArray *
picoruby_rarray(VALUE object)
{
  static struct CRubyArray views[VIEWS];
  static size_t index;
  struct CRubyArray *view = NEXT_VIEW(views);
  view->basic.flags = flags_of(object, T_ARRAY);
  view->as.heap.len = array_length(object);
  return view;
}

struct CRubyObject *
picoruby_robject(VALUE object)
{
  static struct CRubyObject views[VIEWS];
  static size_t index;
  struct CRubyObject *view = NEXT_VIEW(views);
  memcpy(&view->basic, picoruby_rbasic(object), sizeof(view->basic));
  return view;
}

struct RRegexp *
picoruby_rregexp(VALUE object)
{
  static struct RRegexp views[VIEWS];
  static size_t index;
  struct RRegexp *view = NEXT_VIEW(views);
  memcpy(&view->basic, picoruby_rbasic(object), sizeof(view->basic));
  *(VALUE *)&view->src = call_values(object, "source", 0, NULL);
  return view;
}

struct RMatch *
picoruby_rmatch(VALUE object)
{
  (void)object;
  rb_raise(rb_eNotImpError, "PicoRuby has no registers of a MatchData for C code");
}

struct RFile *
picoruby_rfile(VALUE object)
{
  static struct RFile views[VIEWS];
  static struct rb_io files[VIEWS];
  static size_t index;
  struct RFile *view = NEXT_VIEW(views);
  memcpy(&view->basic, picoruby_rbasic(object), sizeof(view->basic));
  if (RTEST(call_values(object, "closed?", 0, NULL))) return view;
  view->fptr = &files[index];
  memset(view->fptr, 0, sizeof(files[0]));
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wdeprecated-declarations"
  view->fptr->self = object;
  view->fptr->fd = rb_io_descriptor(object);
  view->fptr->mode = rb_io_mode(object);
  view->fptr->pathv = Qnil;
#pragma GCC diagnostic pop
  return view;
}

void *
(ruby_xmalloc)(size_t size)
{
  void *pointer = malloc(size ? size : 1);
  if (!pointer) mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
  return pointer;
}

void *
(ruby_xcalloc)(size_t count, size_t size)
{
  void *pointer = calloc(count ? count : 1, size ? size : 1);
  if (!pointer) mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
  return pointer;
}

void *
(ruby_xrealloc)(void *pointer, size_t size)
{
  void *resized = realloc(pointer, size ? size : 1);
  if (!resized) mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
  return resized;
}

void
(ruby_xfree)(void *pointer)
{
  free(pointer);
}

char *
(ruby_strdup)(const char *text)
{
  size_t size = strlen(text) + 1;
  return memcpy(ruby_xmalloc(size), text, size);
}

void *
rb_alloc_tmp_buffer(volatile VALUE *holder, long size, bool values)
{
  mrb_value buffer = mrb_str_new(state, NULL, size);
  if (values) mrb_basic_ptr(buffer)->c = buffer_class;
  *holder = held(buffer);
  return string_pointer(*holder);
}

void
(rb_free_tmp_buffer)(volatile VALUE *holder)
{
  *holder = Qnil;
}

VALUE
(rb_const_get)(VALUE module, ID name)
{
  return to_value(mrb_const_get(state, from_value(module), sym_of(name)));
}

void
(rb_gc_register_mark_object)(VALUE object)
{
  mrb_gc_register(state, from_value(object));
}

VALUE
(rb_obj_alloc)(VALUE klass)
{
  struct RClass *pointer = class_ptr(klass);
  enum mrb_vtype type = MRB_INSTANCE_TT(pointer);
  return (VALUE)mrb_obj_alloc(state, type == MRB_TT_FALSE ? MRB_TT_OBJECT : type, pointer);
}

VALUE
(rb_obj_class)(VALUE object)
{
  return (VALUE)mrb_obj_class(state, from_value(object));
}

VALUE
(rb_class_new_instance)(int argc, const VALUE *argv, VALUE klass)
{
  mrb_value *values = alloca(sizeof(mrb_value) * (size_t)(argc + 1));
  copy_arguments(values, argc, argv);
  return made(mrb_obj_new(state, class_ptr(klass), argc, values));
}

VALUE
(rb_class_new_instance_kw)(int argc, const VALUE *argv, VALUE klass, int keywords)
{
  if (keywords == RB_NO_KEYWORDS || argc == 0) return rb_class_new_instance(argc, argv, klass);
  mrb_value arguments[3] = { from_value(klass), from_value(rb_ary_new_from_values(argc - 1, argv)), from_value(argv[argc - 1]) };
  mrb_value module = mrb_const_get(state, mrb_obj_value(state->object_class), intern("CRubyApi"));
  return made(mrb_funcall_argv(state, module, intern("new_with_keywords"), 3, arguments));
}

ID
(rb_to_id)(VALUE name)
{
  return id_of(mrb_obj_to_sym(state, from_value(name)));
}

const char *
(rb_obj_classname)(VALUE object)
{
  return mrb_obj_classname(state, from_value(object));
}

void
(rb_obj_call_init)(VALUE object, int argc, const VALUE *argv)
{
  mrb_value *values = alloca(sizeof(mrb_value) * (size_t)(argc + 1));
  copy_arguments(values, argc, argv);
  mrb_value block = current_call ? current_call->block : mrb_nil_value();
  mrb_funcall_with_block(state, from_value(object), intern("initialize"), argc, values, block);
}

VALUE
(rb_obj_is_kind_of)(VALUE object, VALUE klass)
{
  return mrb_obj_is_kind_of(state, from_value(object), class_ptr(klass)) ? Qtrue : Qfalse;
}

VALUE
(rb_obj_as_string)(VALUE object)
{
  return made(mrb_obj_as_string(state, from_value(object)));
}

int
(rb_respond_to)(VALUE object, ID name)
{
  return RTEST(rb_funcall(object, rb_intern("respond_to?"), 1, ID2SYM(name)));
}

VALUE
(rb_iv_set)(VALUE object, const char *name, VALUE value)
{
  return rb_ivar_set(object, rb_intern(name), value);
}

VALUE
(rb_iv_get)(VALUE object, const char *name)
{
  return rb_ivar_get(object, rb_intern(name));
}

VALUE
(rb_ivar_get)(VALUE object, ID name)
{
  return held(mrb_iv_get(state, from_value(object), sym_of(name)));
}

VALUE
(rb_ivar_set)(VALUE object, ID name, VALUE value)
{
  mrb_value owner = from_value(object);
  if (mrb_exception_p(owner) && name == rb_intern("mesg")) mrb_exc_mesg_set(state, mrb_exc_ptr(owner), mrb_obj_as_string(state, from_value(value)));
  else if (mrb_exception_p(owner) && name == rb_intern("bt")) call_values(object, "set_backtrace", 1, &value);
  else mrb_iv_set(state, owner, sym_of(name), from_value(value));
  return value;
}

VALUE
(rb_funcall)(VALUE receiver, ID name, int argc, ...)
{
  mrb_value *values = alloca(sizeof(mrb_value) * (size_t)(argc + 1));
  va_list list;
  va_start(list, argc);
  for (int i = 0; i < argc; i++) values[i] = from_value(va_arg(list, VALUE));
  va_end(list);
  return made(mrb_funcall_argv(state, from_value(receiver), sym_of(name), argc, values));
}

VALUE
(rb_funcallv)(VALUE receiver, ID name, int argc, const VALUE *argv)
{
  mrb_value arguments = mrb_ary_new_capa(state, argc);
  for (int i = 0; i < argc; i++) mrb_ary_push(state, arguments, from_value(argv[i]));
  return made(mrb_funcall_argv(state, from_value(receiver), sym_of(name), argc, RARRAY_PTR(arguments)));
}

VALUE
(rb_require)(const char *feature)
{
  return rb_funcall(class_named("Kernel"), rb_intern("require"), 1, rb_utf8_str_new_cstr(feature));
}

VALUE
(rb_path_to_class)(VALUE path)
{
  return rb_funcall(class_named("CRubyApi"), rb_intern("path_to_class"), 1, path);
}

VALUE
(rb_check_funcall)(VALUE receiver, ID name, int argc, const VALUE *argv)
{
  return rb_respond_to(receiver, name) ? rb_funcallv(receiver, name, argc, argv) : Qundef;
}

VALUE
(rb_call_super)(int argc, const VALUE *argv)
{
  struct RClass *owner = current_call->owner->super;
  mrb_value *values = alloca(sizeof(mrb_value) * (size_t)(argc + 1));
  mrb_method_t method = mrb_method_search_vm(state, &owner, current_call->name);
  if (MRB_METHOD_UNDEF_P(method)) {
    mrb_no_method_error(state, current_call->name, mrb_nil_value(), "super: no superclass method '%n'", current_call->name);
  }
  copy_arguments(values, argc, argv);
  if (!MRB_METHOD_PROC_P(method)) mrb_raise(state, ERROR_CLASS("NotImplementedError"), "super into a C function of PicoRuby");
  const struct RProc *proc = MRB_METHOD_PROC(method);
  if (!MRB_PROC_CFUNC_P(proc) || MRB_PROC_CFUNC(proc) != call_function) {
    return made(mrb_yield_with_class(state, mrb_obj_value((void *)proc), argc, values, from_value(current_call->self), owner));
  }
  struct REnv *environment = MRB_PROC_ENV(proc);
  call_t call = *current_call;
  call.function = (void (*)(void))mrb_cptr(environment->stack[0]);
  call.expected = (int)mrb_integer(environment->stack[1]);
  if (call.expected >= 0 && argc != call.expected) mrb_argnum_error(state, argc, call.expected, call.expected);
  call.argc = argc;
  call.argv = argv;
  call.owner = owner;
  call.caller = current_call;
  current_call = &call;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(NULL, call_body, &call, &failed);
  current_call = call.caller;
  if (failed) mrb_exc_raise(state, result);
  return to_value(result);
}

int
(rb_block_given_p)(void)
{
  return current_call && !mrb_nil_p(current_call->block);
}

void
(rb_need_block)(void)
{
  if (!rb_block_given_p()) mrb_raise(state, ERROR_CLASS("LocalJumpError"), "no block given (yield)");
}

VALUE
(rb_block_proc)(void)
{
  if (!rb_block_given_p()) mrb_raise(state, ERROR_CLASS("ArgumentError"), "tried to create Proc object without a block");
  return to_value(current_call->block);
}

VALUE
(rb_yield)(VALUE value)
{
  rb_need_block();
  return made(mrb_yield(state, current_call->block, from_value(value)));
}

typedef struct {
  rb_block_call_func_t function;
  VALUE data, block;
  int argc;
  const VALUE *argv;
} block_body_t;

static mrb_value
block_body(mrb_state *mrb, void *data)
{
  block_body_t *body = data;
  return from_value(body->function(body->argc > 0 ? body->argv[0] : Qnil, body->data, body->argc, body->argv, body->block));
}

static mrb_value
call_block(mrb_state *mrb, mrb_value self)
{
  const mrb_value *argv;
  mrb_value block;
  mrb_int argc;
  mrb_get_args(mrb, "*&", &argv, &argc, &block);
  /* The function that made the block may be long gone */
  mrb_state *saved_state = state;
  mrb_state *saved_global = global_mrb;
  state = mrb;
  global_mrb = mrb;
  VALUE *values = alloca(sizeof(VALUE) * (size_t)(argc + 1));
  for (mrb_int i = 0; i < argc; i++) values[i] = to_value(argv[i]);
  block_body_t body = { (rb_block_call_func_t)mrb_cptr(mrb_proc_cfunc_env_get(mrb, 0)), to_value(mrb_proc_cfunc_env_get(mrb, 1)), to_value(block), (int)argc, values };
  uintptr_t saved_serial = serial;
  mrb_int wrapped_start = RARRAY_LEN(wrapped);
  serial = ++last_serial;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(__builtin_frame_address(0), block_body, &body, &failed);
  while (RARRAY_LEN(wrapped) > wrapped_start) keep_marked_objects(mrb_ary_pop(mrb, wrapped));
  /* The block may have been given a pointer to the data of the function that made it */
  keep_wrapped();
  keep_globals();
  serial = saved_serial;
  global_mrb = saved_global;
  state = saved_state;
  if (failed) mrb_exc_raise(mrb, result);
  mrb_gc_protect(mrb, result);
  return result;
}

static mrb_value
block_of(rb_block_call_func_t function, VALUE data)
{
  mrb_value environment[2] = { mrb_cptr_value(state, (void *)function), from_value(data) };
  return mrb_obj_value(mrb_proc_new_cfunc_with_env(state, call_block, 2, environment));
}

typedef struct {
  mrb_value receiver, block;
  mrb_sym name;
  int argc;
  mrb_value *argv;
} block_call_t;

static mrb_value
block_call_body(mrb_state *mrb, void *data)
{
  block_call_t *call = data;
  return mrb_funcall_with_block(mrb, call->receiver, call->name, call->argc, call->argv, call->block);
}

VALUE
(rb_block_call)(VALUE receiver, ID name, int argc, const VALUE *argv, rb_block_call_func_t function, VALUE data)
{
  block_call_t body = { from_value(receiver), block_of(function, data), sym_of(name), argc, alloca(sizeof(mrb_value) * (size_t)(argc + 1)) };
  copy_arguments(body.argv, argc, argv);
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(NULL, block_call_body, &body, &failed);
  current_call = call;
  if (!failed) return to_value(result);
  if (mrb_exception_p(result) && mrb_obj_ptr(result)->c == state->eException_class && mrb_true_p(mrb_iv_get(state, result, intern("__iter_break__")))) return Qnil;
  mrb_exc_raise(state, result);
}

void
(rb_iter_break)(void)
{
  mrb_value stop = mrb_exc_new_lit(state, state->eException_class, "break");
  mrb_iv_set(state, stop, intern("__iter_break__"), mrb_true_value());
  mrb_exc_raise(state, stop);
}

VALUE
(rb_catch)(const char *tag, rb_block_call_func_t function, VALUE data)
{
  mrb_value name = mrb_symbol_value(intern(tag));
  return made(mrb_funcall_with_block(state, mrb_obj_value(state->kernel_module), intern("catch"), 1, &name, block_of(function, data)));
}

static VALUE
binary(mrb_value string)
{
  RSTR_ENCODING_SET(mrb_str_ptr(string), MRB_STR_ENCODING_BINARY);
  return to_value(string);
}

VALUE
(rb_str_new)(const char *bytes, long length)
{
  return binary(mrb_str_new(state, bytes, length));
}

VALUE
(rb_utf8_str_new)(const char *bytes, long length)
{
  return made(mrb_str_new(state, bytes, length));
}

VALUE
(rb_utf8_str_new_cstr)(const char *text)
{
  return rb_utf8_str_new(text, (long)strlen(text));
}

VALUE
(rb_str_new_cstr)(const char *text)
{
  return rb_str_new(text, (long)strlen(text));
}

VALUE
(rb_str_new_frozen)(VALUE string)
{
  mrb_value object = from_value(string);
  return mrb_frozen_p(mrb_basic_ptr(object)) ? string : rb_str_freeze(made(mrb_str_dup(state, object)));
}

VALUE
(rb_str_buf_new)(long capacity)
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
(rb_str_concat)(VALUE string, VALUE other)
{
  mrb_value added = from_value(other);
  if (mrb_string_p(added)) take_encoding(from_value(string), RSTRING_PTR(added), RSTRING_LEN(added), RSTR_BINARY_P(mrb_str_ptr(added)));
  mrb_str_append(state, from_value(string), from_value(other));
  return string;
}

VALUE
(rb_str_cat)(VALUE string, const char *bytes, long length)
{
  mrb_str_cat(state, from_value(string), bytes, length);
  return string;
}

VALUE
(rb_str_cat_cstr)(VALUE string, const char *text)
{
  return rb_str_cat(string, text, (long)strlen(text));
}

VALUE
(rb_str_split)(VALUE string, const char *separator)
{
  return rb_funcall(string, rb_intern("split"), 1, rb_utf8_str_new_cstr(separator));
}

VALUE
(rb_str_freeze)(VALUE string)
{
  return to_value(mrb_obj_freeze(state, from_value(string)));
}

VALUE
(rb_str_export_to_enc)(VALUE string, rb_encoding *encoding)
{
  return string;
}

VALUE
(rb_enc_str_new)(const char *bytes, long length, rb_encoding *encoding)
{
  return !encoding || encoding == rb_utf8_encoding() ? rb_utf8_str_new(bytes, length) : rb_enc_associate(rb_str_new(bytes, length), encoding);
}

VALUE
(rb_enc_str_new_cstr)(const char *text, rb_encoding *encoding)
{
  return rb_enc_str_new(text, (long)strlen(text), encoding);
}

VALUE
(rb_external_str_new_with_enc)(const char *bytes, long length, rb_encoding *encoding)
{
  return rb_enc_str_new(bytes, length, encoding);
}

VALUE
(rb_enc_str_buf_cat)(VALUE string, const char *bytes, long length, rb_encoding *encoding)
{
  take_encoding(from_value(string), bytes, length, encoding == rb_ascii8bit_encoding());
  return rb_str_cat(string, bytes, length);
}

VALUE
(rb_str_conv_enc)(VALUE string, rb_encoding *from, rb_encoding *to)
{
  if (!to || to == from) return string;
  return rb_funcall(string, rb_intern("encode"), 1, rb_utf8_str_new_cstr(to->name));
}

VALUE
(rb_enc_interned_str)(const char *bytes, long length, rb_encoding *encoding)
{
  return rb_str_freeze(rb_enc_str_new(bytes, length, encoding));
}

VALUE
(rb_ary_new)(void)
{
  return made(mrb_ary_new(state));
}

VALUE
(rb_ary_new_capa)(long capacity)
{
  return made(mrb_ary_new_capa(state, capacity));
}

VALUE
(rb_ary_new_from_args)(long count, ...)
{
  VALUE array = rb_ary_new_capa(count);
  va_list list;
  va_start(list, count);
  for (long i = 0; i < count; i++) rb_ary_push(array, va_arg(list, VALUE));
  va_end(list);
  return array;
}

VALUE
(rb_ary_new_from_values)(long count, const VALUE *values)
{
  VALUE array = rb_ary_new_capa(count);
  for (long i = 0; i < count; i++) rb_ary_push(array, values[i]);
  return array;
}

VALUE
(rb_assoc_new)(VALUE first, VALUE second)
{
  return rb_ary_new_from_args(2, first, second);
}

VALUE
(rb_ary_delete_at)(VALUE array, long index)
{
  return rb_funcall(array, rb_intern("delete_at"), 1, integer(index));
}

VALUE
(rb_range_beg_len)(VALUE range, long *begin, long *length, long size, int raise)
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
(rb_ary_push)(VALUE array, VALUE value)
{
  mrb_ary_push(state, from_value(array), from_value(value));
  return array;
}

VALUE
(rb_ary_pop)(VALUE array)
{
  return held(mrb_ary_pop(state, from_value(array)));
}

void
(rb_ary_store)(VALUE array, long index, VALUE value)
{
  mrb_ary_set(state, from_value(array), index, from_value(value));
}

VALUE
(rb_ary_subseq)(VALUE array, long begin, long length)
{
  return made(mrb_ary_new_from_values(state, length, RARRAY_PTR(from_value(array)) + begin));
}

VALUE
(rb_ary_entry)(VALUE array, long index)
{
  return held(mrb_ary_entry(from_value(array), index));
}

VALUE
(rb_hash_new)(void)
{
  return made(mrb_hash_new(state));
}

VALUE
(rb_hash_aset)(VALUE hash, VALUE key, VALUE value)
{
  mrb_hash_set(state, from_value(hash), from_value(key), from_value(value));
  return value;
}

VALUE
(rb_hash_aref)(VALUE hash, VALUE key)
{
  return held(mrb_hash_get(state, from_value(hash), from_value(key)));
}

VALUE
(rb_hash_lookup)(VALUE hash, VALUE key)
{
  return rb_hash_lookup2(hash, key, Qnil);
}

VALUE
(rb_hash_lookup2)(VALUE hash, VALUE key, VALUE fallback)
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
(rb_scan_args)(int argc, const VALUE *argv, const char *format, ...)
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
(rb_get_kwargs)(VALUE hash, const ID *names, int required, int optional, VALUE *values)
{
  bool open = optional < 0;
  int count = required + (open ? -optional - 1 : optional);
  int found = 0;
  mrb_value missing = mrb_ary_new(state);
  mrb_value rest = NIL_P(hash) ? mrb_hash_new(state) : mrb_hash_dup(state, from_value(hash));
  for (int i = 0; i < count; i++) {
    mrb_value key = mrb_symbol_value(sym_of(names[i]));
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
    if (*format == 'i' && format[1] == '\v') {
      format++;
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
(rb_vsprintf)(const char *format, va_list list)
{
  va_list copy;
  va_copy(copy, list);
  mrb_value text = format_text(format, copy);
  va_end(copy);
  return to_value(text);
}

VALUE
(rb_sprintf)(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  mrb_value text = format_text(format, list);
  va_end(list);
  return to_value(text);
}

void
(rb_raise)(VALUE klass, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  mrb_value text = format_text(format, list);
  va_end(list);
  mrb_exc_raise(state, mrb_exc_new_str(state, class_ptr(klass), text));
}

void
(rb_error_arity)(int argc, int min, int max)
{
  mrb_argnum_error(state, argc, min, max);
}

void
(rb_bug)(const char *format, ...)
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
(rb_ensure)(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*cleanup)(VALUE), VALUE cleanup_argument)
{
  body_t data = { body, body_argument };
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(NULL, ensure_body, &data, &failed);
  cleanup(cleanup_argument);
  if (failed) mrb_exc_raise(state, result);
  return to_value(result);
}

void
(rb_memerror)(void)
{
  mrb_raise(state, ERROR_CLASS("NoMemoryError"), "failed to allocate memory");
}

void
(rb_exc_raise)(VALUE exception)
{
  mrb_exc_raise(state, from_value(exception));
}

VALUE
(rb_exc_new_cstr)(VALUE klass, const char *message)
{
  return rb_exc_new_str(klass, rb_utf8_str_new_cstr(message));
}

VALUE
(rb_exc_new_str)(VALUE klass, VALUE message)
{
  return made(mrb_exc_new_str(state, class_ptr(klass), from_value(message)));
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
(rb_errinfo)(void)
{
  return mrb_exception_p(errinfo) ? to_value(errinfo) : Qnil;
}

void
(rb_set_errinfo)(VALUE exception)
{
  keep(&errinfo, from_value(exception));
}

VALUE
(rb_protect)(VALUE (*body)(VALUE), VALUE argument, int *tag)
{
  body_t data = { body, argument };
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(NULL, ensure_body, &data, &failed);
  current_call = call;
  if (tag) *tag = failed ? TAG_RAISE : 0;
  if (!failed) return to_value(result);
  keep(&errinfo, result);
  keep(&jump, result);
  return Qnil;
}

void
(rb_jump_tag)(int tag)
{
  mrb_value raised = mrb_nil_p(errinfo) ? jump : errinfo;
  mrb_gc_protect(state, raised);
  keep(&errinfo, mrb_nil_value());
  keep(&jump, mrb_nil_value());
  mrb_exc_raise(state, raised);
}

VALUE
(rb_rescue)(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*rescue)(VALUE, VALUE), VALUE rescue_argument)
{
  body_t data = { body, body_argument };
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(NULL, ensure_body, &data, &failed);
  current_call = call;
  if (!failed) return to_value(result);
  if (mrb_break_p(result) || !mrb_obj_is_kind_of(state, result, ERROR_CLASS("StandardError"))) mrb_exc_raise(state, result);
  return rescue ? rescue(rescue_argument, to_value(result)) : Qnil;
}

VALUE
(rb_rescue2)(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*rescue)(VALUE, VALUE), VALUE rescue_argument, ...)
{
  body_t data = { body, body_argument };
  call_t *call = current_call;
  mrb_bool failed = FALSE;
  mrb_value result = run_scoped(NULL, ensure_body, &data, &failed);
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
(rb_thread_create)(VALUE (*function)(void *), void *argument)
{
  return rb_funcall((VALUE)mrb_ptr(mrb_const_get(state, mrb_obj_value(state->object_class), mrb_intern_lit(state, "CRubyApi"))), rb_intern("ended_thread"), 0);
}

static pthread_t main_thread;

int
(ruby_native_thread_p)(void)
{
  if (pthread_equal(main_thread, pthread_self())) return 1;
  fputs("PicoRuby cannot run a callback of ffi on a thread that a C library started\n", stderr);
  abort();
}

VALUE
(rb_obj_is_instance_of)(VALUE object, VALUE klass)
{
  return mrb_obj_is_instance_of(state, from_value(object), class_ptr(klass)) ? Qtrue : Qfalse;
}

VALUE
(rb_obj_dup)(VALUE object)
{
  return made(mrb_obj_dup(state, from_value(object)));
}

VALUE
(rb_ary_dup)(VALUE array)
{
  return rb_obj_dup(array);
}

VALUE
(rb_str_to_str)(VALUE object)
{
  return to_value(mrb_ensure_string_type(state, from_value(object)));
}

void
(rb_define_attr)(VALUE klass, const char *name, int read, int write)
{
  VALUE symbol = ID2SYM(rb_intern(name));
  if (read) rb_funcall(klass, rb_intern("attr_reader"), 1, symbol);
  if (write) rb_funcall(klass, rb_intern("attr_writer"), 1, symbol);
}

VALUE
(rb_thread_current)(void)
{
  return rb_funcall(class_named("Thread"), rb_intern("current"), 0);
}

VALUE
(rb_thread_local_aref)(VALUE thread, ID name)
{
  return rb_funcall(thread, rb_intern("[]"), 1, ID2SYM(name));
}

VALUE
(rb_thread_local_aset)(VALUE thread, ID name, VALUE value)
{
  return rb_funcall(thread, rb_intern("[]="), 2, ID2SYM(name), value);
}

static void
warn(VALUE category, const char *format, va_list list)
{
  rb_funcall(class_named("CRubyApi"), rb_intern("warning"), 2, rb_vsprintf(format, list), category);
}

void
(rb_warning)(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  warn(Qnil, format, list);
  va_end(list);
}

void
(rb_category_warning)(rb_warning_category_t category, const char *format, ...)
{
  va_list list;
  VALUE name = category == RB_WARN_CATEGORY_NONE ? Qnil : ID2SYM(rb_intern(category == RB_WARN_CATEGORY_DEPRECATED ? "deprecated" : "experimental"));
  va_start(list, format);
  warn(name, format, list);
  va_end(list);
}

static VALUE
call_values(VALUE receiver, const char *name, int argc, const VALUE *argv)
{
  return rb_funcallv(receiver, rb_intern(name), argc, argv);
}

ID
(rb_frame_this_func)(void)
{
  return current_call ? id_of(current_call->name) : 0;
}

int
(rb_keyword_given_p)(void)
{
  return current_call && current_call->keywords;
}

VALUE
(rb_enumeratorize)(VALUE object, VALUE name, int argc, const VALUE *argv)
{
  VALUE *arguments = alloca(sizeof(VALUE) * (size_t)(argc + 1));
  arguments[0] = name;
  memcpy(arguments + 1, argv, sizeof(VALUE) * (size_t)argc);
  return call_values(object, "to_enum", argc + 1, arguments);
}

VALUE
(rb_apply)(VALUE receiver, ID name, VALUE arguments)
{
  mrb_value values = mrb_ary_dup(state, from_value(arguments));
  return made(mrb_funcall_argv(state, from_value(receiver), sym_of(name), RARRAY_LEN(values), RARRAY_PTR(values)));
}

VALUE
(rb_singleton_class)(VALUE object)
{
  return (VALUE)mrb_singleton_class_ptr(state, from_value(object));
}

static VALUE
singleton_or_class(VALUE object)
{
  mrb_value value = from_value(object);
  return mrb_class_p(value) || mrb_module_p(value) ? rb_singleton_class(object) : (VALUE)mrb_class(state, value);
}

VALUE
(rb_class_new)(VALUE super)
{
  return call_values(class_named("Class"), "new", 1, &super);
}

const char *
(rb_class2name)(VALUE klass)
{
  return mrb_class_name(state, class_ptr(klass));
}

VALUE
(rb_path2class)(const char *path)
{
  return rb_path_to_class(rb_utf8_str_new_cstr(path));
}

VALUE
(rb_rational_new)(VALUE numerator, VALUE denominator)
{
  VALUE parts[2] = { numerator, denominator };
  return call_values(rb_mKernel, "Rational", 2, parts);
}

VALUE
(rb_rational_num)(VALUE rational)
{
  return call_values(rational, "numerator", 0, NULL);
}

VALUE
(rb_rational_den)(VALUE rational)
{
  return call_values(rational, "denominator", 0, NULL);
}

VALUE
(rb_int_positive_pow)(long base, unsigned long exponent)
{
  VALUE power = ULONG2NUM(exponent);
  return call_values(LONG2NUM(base), "**", 1, &power);
}

unsigned long
(ruby_scan_digits)(const char *text, ssize_t length, int base, size_t *read, int *overflow)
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
(rb_str_to_inum)(VALUE string, int base, int strict)
{
  VALUE arguments[2] = { string, INT2FIX(base) };
  return strict ? call_values(rb_mKernel, "Integer", 2, arguments) : call_values(string, "to_i", 1, arguments + 1);
}

VALUE
(rb_cstr_to_inum)(const char *text, int base, int strict)
{
  return rb_str_to_inum(rb_utf8_str_new_cstr(text), base, strict);
}

VALUE
(rb_num_coerce_cmp)(VALUE left, VALUE right, ID name)
{
  VALUE arguments[3] = { left, right, ID2SYM(name) };
  return call_values(class_named("CRubyApi"), "coerce_compare", 3, arguments);
}

int
(rb_cmpint)(VALUE order, VALUE left, VALUE right)
{
  if (NIL_P(order)) {
    mrb_value other = from_value(right);
    mrb_value shown = mrb_immediate_p(other) || mrb_float_p(other) ? mrb_inspect(state, other) : mrb_str_new_cstr(state, mrb_obj_classname(state, other));
    mrb_raisef(state, ERROR_CLASS("ArgumentError"), "comparison of %s with %v failed: comparator returned nil", rb_obj_classname(left), shown);
  }
  long long number = long_of(order);
  return number > 0 ? 1 : number < 0 ? -1 : 0;
}

VALUE
(rb_hash)(VALUE object)
{
  return call_values(object, "hash", 0, NULL);
}

st_index_t
(rb_memhash)(const void *bytes, long length)
{
  st_index_t hash = (st_index_t)14695981039346656037ull;
  for (long i = 0; i < length; i++) hash = (hash ^ ((const unsigned char *)bytes)[i]) * (st_index_t)1099511628211ull;
  return hash;
}

int
(rb_integer_pack)(VALUE integer, void *words, size_t count, size_t size, size_t nails, int flags)
{
  if (count != 1 || size != sizeof(long long)) mrb_raise(state, ERROR_CLASS("NotImplementedError"), "rb_integer_pack packs one word of 64 bits");
  int sign = long_of(call_values(integer, "<=>", 1, &(VALUE){ INT2FIX(0) })) < 0 ? -1 : long_of(call_values(integer, "<=>", 1, &(VALUE){ INT2FIX(0) })) > 0 ? 1 : 0;
  int bits = int_of(call_values(integer, "bit_length", 0, NULL));
  if (bits > 64) {
    memset(words, 0, size);
    return sign * 2;
  }
  VALUE mask = unsigned_integer(UINT64_MAX);
  unsigned long long number = unsigned_long(call_values(integer, "&", 1, &mask));
  memcpy(words, &number, size);
  return bits == 64 && sign < 0 && number != 0 ? -2 : sign;
}

void
(rb_include_module)(VALUE module, VALUE included)
{
  mrb_include_module(state, class_ptr(module), class_ptr(included));
}

void
(rb_extend_object)(VALUE object, VALUE module)
{
  call_values(object, "extend", 1, &module);
}

void
(rb_define_alias)(VALUE klass, const char *name, const char *original)
{
  mrb_define_alias(state, class_ptr(klass), name, original);
}

VALUE
(rb_ivar_defined)(VALUE object, ID name)
{
  return mrb_iv_defined(state, from_value(object), sym_of(name)) ? Qtrue : Qfalse;
}

void
(rb_check_frozen)(VALUE object)
{
  mrb_check_frozen_value(state, from_value(object));
}

VALUE
(rb_str_dup)(VALUE string)
{
  return made(mrb_str_dup(state, from_value(string)));
}

VALUE
(rb_str_plus)(VALUE left, VALUE right)
{
  return made(mrb_str_plus(state, from_value(left), from_value(right)));
}

VALUE
(rb_str_subseq)(VALUE string, long begin, long length)
{
  VALUE arguments[2] = { LONG2NUM(begin), LONG2NUM(length) };
  return call_values(string, "byteslice", 2, arguments);
}

VALUE
(rb_f_sprintf)(int argc, const VALUE *argv)
{
  return call_values(rb_mKernel, "format", argc, argv);
}

VALUE
(rb_str_format)(int argc, const VALUE *argv, VALUE format)
{
  VALUE *arguments = alloca(sizeof(VALUE) * (size_t)(argc + 1));
  arguments[0] = format;
  memcpy(arguments + 1, argv, sizeof(VALUE) * (size_t)argc);
  return rb_f_sprintf(argc + 1, arguments);
}

VALUE
(rb_str_encode)(VALUE string, VALUE encoding, int flags, VALUE options)
{
  return call_values(string, "encode", 1, &encoding);
}

VALUE
(rb_sym2str)(VALUE symbol)
{
  return to_value(mrb_sym_str(state, mrb_symbol(from_value(symbol))));
}

int
(rb_enc_str_asciionly_p)(VALUE string)
{
  return RTEST(call_values(string, "ascii_only?", 0, NULL));
}

VALUE
(rb_hash_delete)(VALUE hash, VALUE key)
{
  return held(mrb_hash_delete_key(state, from_value(hash), from_value(key)));
}

void
(rb_hash_foreach)(VALUE hash, int (*function)(VALUE, VALUE, VALUE), VALUE argument)
{
  mrb_value table = from_value(hash);
  mrb_value keys = mrb_hash_keys(state, table);
  for (mrb_int i = 0; i < RARRAY_LEN(keys); i++) {
    mrb_value key = RARRAY_PTR(keys)[i];
    int next = function(to_value(key), to_value(mrb_hash_get(state, table, key)), argument);
    if (next == ST_DELETE) mrb_hash_delete_key(state, table, key);
    if (next == ST_STOP) break;
  }
}

void
(rb_sys_fail)(const char *message)
{
  mrb_sys_fail(state, message);
  abort();
}

static void
warn_always(const char *format, va_list list, VALUE category)
{
  VALUE arguments[2] = { rb_vsprintf(format, list), category };
  call_values(class_named("CRubyApi"), "warn_always", 2, arguments);
}

void
(rb_warn)(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  warn_always(format, list, Qnil);
  va_end(list);
}

void
(rb_category_warn)(rb_warning_category_t category, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  warn_always(format, list, category == RB_WARN_CATEGORY_DEPRECATED ? ID2SYM(rb_intern("deprecated")) : category == RB_WARN_CATEGORY_EXPERIMENTAL ? ID2SYM(rb_intern("experimental")) : Qnil);
  va_end(list);
}

VALUE
(rb_marshal_load)(VALUE source)
{
  return call_values(class_named("Marshal"), "load", 1, &source);
}

VALUE
(rb_gv_get)(const char *name)
{
  return held(mrb_gv_get(state, *name == '$' ? intern(name) : mrb_intern_str(state, mrb_format(state, "$%s", name))));
}

int
(rb_proc_arity)(VALUE proc)
{
  return int_of(call_values(proc, "arity", 0, NULL));
}

VALUE
(rb_reg_new)(const char *source, long length, int options)
{
  VALUE arguments[2] = { rb_str_new(source, length), INT2FIX(options) };
  return call_values(class_named("Regexp"), "new", 2, arguments);
}

VALUE
(rb_reg_nth_match)(int number, VALUE match)
{
  return NIL_P(match) ? Qnil : call_values(match, "[]", 1, &(VALUE){ INT2FIX(number) });
}

VALUE
(rb_backref_get)(void)
{
  return held(mrb_gv_get(state, intern("$~")));
}

void
(rb_backref_set)(VALUE match)
{
  mrb_gv_set(state, intern("$~"), from_value(match));
}

int
frozen(VALUE object)
{
  mrb_value value = from_value(object);
  return mrb_immediate_p(value) || mrb_frozen_p(mrb_basic_ptr(value));
}

VALUE
(rb_inspect)(VALUE object)
{
  return made(mrb_inspect(state, from_value(object)));
}

VALUE
(rb_str_tmp_new)(long length)
{
  return binary(mrb_str_new(state, NULL, length));
}

VALUE
(rb_str_new_shared)(VALUE string)
{
  return rb_str_dup(string);
}

VALUE
(rb_str_replace)(VALUE string, VALUE other)
{
  return call_values(string, "replace", 1, &other);
}

void
(rb_str_modify)(VALUE string)
{
  mrb_str_modify(state, mrb_str_ptr(from_value(string)));
}

void
(rb_str_set_len)(VALUE string, long length)
{
  struct RString *pointer = mrb_str_ptr(from_value(string));
  mrb_str_modify(state, pointer);
  RSTR_SET_LEN(pointer, length);
  RSTR_PTR(pointer)[length] = '\0';
}

VALUE
(rb_str_substr)(VALUE string, long begin, long length)
{
  VALUE arguments[2] = { LONG2NUM(begin), LONG2NUM(length) };
  return call_values(string, "[]", 2, arguments);
}

VALUE
(rb_str_intern)(VALUE string)
{
  return made(mrb_str_intern(state, from_value(string)));
}

VALUE
(rb_str_catf)(VALUE string, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  mrb_value text = format_text(format, list);
  va_end(list);
  mrb_str_append(state, from_value(string), text);
  return string;
}

VALUE
(rb_convert_type)(VALUE value, int type, const char *name, const char *method)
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
(rb_cstr_to_dbl)(const char *text, int strict)
{
  char *end;
  double number = strtod(text, &end);
  if (strict && (end == text || *end)) rb_raise(rb_eArgError, "invalid value for Float(): \"%s\"", text);
  return number;
}

VALUE
(rb_class_name)(VALUE klass)
{
  return call_values(klass, "name", 0, NULL);
}

VALUE
(rb_io_write)(VALUE io, VALUE string)
{
  return call_values(io, "write", 1, &string);
}

VALUE
(rb_io_flush)(VALUE io)
{
  return call_values(io, "flush", 0, NULL);
}

VALUE
(rb_obj_is_proc)(VALUE object)
{
  return mrb_proc_p(from_value(object)) ? Qtrue : Qfalse;
}

VALUE
(rb_proc_call_with_block)(VALUE proc, int argc, const VALUE *argv, VALUE block)
{
  if (!NIL_P(block)) mrb_raise(state, ERROR_CLASS("NotImplementedError"), "rb_proc_call_with_block does not pass a block");
  return call_values(proc, "call", argc, argv);
}

VALUE
struct_get(VALUE structure, long index)
{
  return call_values(structure, "[]", 1, &(VALUE){ LONG2NUM(index) });
}

size_t
(rb_hash_size_num)(VALUE hash)
{
  return (size_t)mrb_hash_size(state, from_value(hash));
}

VALUE
(rb_ary_join)(VALUE array, VALUE separator)
{
  return made(mrb_ary_join(state, from_value(array), from_value(separator)));
}

VALUE
(rb_catch_obj)(VALUE tag, rb_block_call_func_t function, VALUE data)
{
  mrb_value label = from_value(tag);
  return made(mrb_funcall_with_block(state, mrb_obj_value(state->kernel_module), intern("catch"), 1, &label, block_of(function, data)));
}

void
(rb_throw_obj)(VALUE tag, VALUE value)
{
  VALUE arguments[2] = { tag, value };
  call_values(rb_mKernel, "throw", 2, arguments);
  abort();
}

FILE *
(rb_io_stdio_file)(rb_io_t *file)
{
  int flags = fcntl(file->fd, F_GETFL);
  int access = flags & O_ACCMODE;
  return fdopen(file->fd, access == O_RDONLY ? "r" : access == O_WRONLY ? "w" : "r+");
}

VALUE rb_ull2inum(unsigned long long number) { return unsigned_integer(number); }
long long rb_num2ll(VALUE value) { return long_of(value); }
unsigned long long rb_num2ull(VALUE value) { return unsigned_long(value); }

void
rb_gc_writebarrier(VALUE owner, VALUE value)
{
  (void)value;
  mrb_value object = from_value(owner);
  if (mrb_data_p(object) && RDATA(object)->type == &typed_data_type) touch(object, RDATA(object)->data);
}

void rb_gc_writebarrier_unprotect(VALUE object) { rb_gc_writebarrier(object, Qnil); }

VALUE
rb_yield_values2(int argc, const VALUE *argv)
{
  rb_need_block();
  mrb_value *values = alloca(sizeof(mrb_value) * (size_t)(argc + 1));
  copy_arguments(values, argc, argv);
  return made(mrb_yield_argv(state, current_call->block, argc, values));
}

size_t rb_str_capacity(VALUE string) { return (size_t)RSTR_CAPA(mrb_str_ptr(from_value(string))); }

void
rb_str_modify_expand(VALUE string, long expand)
{
  struct RString *text = mrb_str_ptr(from_value(string));
  if (expand < 0) rb_raise(rb_eArgError, "negative expanding string size");
  mrb_int length = RSTR_LEN(text);
  mrb_str_modify(state, text);
  if (RSTR_CAPA(text) >= length + expand) return;
  mrb_str_resize(state, from_value(string), length + expand);
  RSTR_SET_LEN(text, length);
}

VALUE
rb_ary_resize(VALUE array, long length)
{
  mrb_ary_resize(state, from_value(array), length);
  return array;
}

int rbimpl_enc_str_coderange_scan(VALUE string) { return rb_enc_str_coderange(string); }
void rb_match_busy(VALUE match) { }

VALUE rb_stdin, rb_stdout, rb_stderr, rb_output_fs, rb_rs, rb_default_rs, rb_output_rs;

static void
set_variables(void)
{
  for (const cruby_api_class_t *entry = cruby_api_classes; entry->variable; entry++) {
    if (*entry->variable) continue;
    VALUE found = Qnil;
    char name[64];
    snprintf(name, sizeof(name), "%s", entry->name);
    mrb_value module = mrb_obj_value(state->object_class);
    for (char *part = name, *next; part; part = next) {
      next = strstr(part, "::");
      if (next) *next = '\0', next += 2;
      if (!mrb_const_defined(state, module, intern(part))) break;
      module = mrb_const_get(state, module, intern(part));
      if (!next) found = to_value(module);
    }
    if (!NIL_P(found)) *entry->variable = found;
  }
  rb_stdin = rb_gv_get("$stdin");
  rb_stdout = rb_gv_get("$stdout");
  rb_stderr = rb_gv_get("$stderr");
  rb_rs = rb_default_rs = rb_gv_get("$/");
}

static mrb_value
init_body(mrb_state *mrb, void *data)
{
  (*(void (**)(void))data)();
  return mrb_true_value();
}

ID
(rb_intern3)(const char *name, long length, rb_encoding *encoding)
{
  (void)encoding;
  return id_of(mrb_intern(state, name, (size_t)length));
}

int
(rb_big_sign)(VALUE integer)
{
  return long_of(call_values(integer, "<=>", 1, &(VALUE){ INT2FIX(0) })) >= 0;
}

size_t
(rb_absint_size)(VALUE integer, int *leading_zero_bits)
{
  size_t bits = NUM2SIZET(call_values(call_values(integer, "abs", 0, NULL), "bit_length", 0, NULL));
  size_t bytes = (bits + 7) / 8;
  if (leading_zero_bits) *leading_zero_bits = (int)(bytes * 8 - bits);
  return bytes;
}

VALUE
(rb_obj_clone)(VALUE object)
{
  return call_values(object, "clone", 0, NULL);
}

VALUE
(rb_String)(VALUE object)
{
  return call_values(rb_mKernel, "String", 1, &object);
}

VALUE
(rb_ary_includes)(VALUE array, VALUE value)
{
  return call_values(array, "include?", 1, &value);
}

VALUE
(rb_big2str)(VALUE integer, int base)
{
  return call_values(integer, "to_s", 1, &(VALUE){ INT2FIX(base) });
}

VALUE
(rb_complex_new)(VALUE real, VALUE imaginary)
{
  VALUE parts[2] = { real, imaginary };
  return call_values(rb_mKernel, "Complex", 2, parts);
}

int
(rb_const_defined_at)(VALUE module, ID name)
{
  VALUE arguments[2] = { ID2SYM(name), Qfalse };
  return RTEST(call_values(module, "const_defined?", 2, arguments));
}

void
(rb_gc_unregister_address)(VALUE *variable)
{
  for (size_t i = globals_length; i-- > 0;) {
    if (globals[i] != variable) continue;
    globals[i] = globals[--globals_length];
    if ((mrb_int)globals_length < RARRAY_LEN(kept_globals)) mrb_ary_set(state, kept_globals, (mrb_int)globals_length, mrb_nil_value());
    return;
  }
}

VALUE
(rb_gc_disable)(void)
{
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = TRUE;
  return disabled ? Qtrue : Qfalse;
}

VALUE
(rb_gc_enable)(void)
{
  mrb_bool disabled = state->gc.disabled;
  state->gc.disabled = FALSE;
  return disabled ? Qtrue : Qfalse;
}

VALUE
(rb_class_inherited_p)(VALUE klass, VALUE other)
{
  return call_values(klass, "<=", 1, &other);
}

st_index_t
(rb_ivar_count)(VALUE object)
{
  return (st_index_t)array_length(call_values(object, "instance_variables", 0, NULL)) + (mrb_exception_p(from_value(object)) ? 2 : 0);
}

void
(rb_ivar_foreach)(VALUE object, int (*function)(ID, VALUE, st_data_t), st_data_t argument)
{
  if (mrb_exception_p(from_value(object))) {
    if (function(rb_intern("mesg"), to_value(mrb_exc_mesg_get(state, mrb_exc_ptr(from_value(object)))), argument) == ST_STOP) return;
    if (function(rb_intern("bt"), to_value(mrb_exc_backtrace(state, from_value(object))), argument) == ST_STOP) return;
  }
  VALUE names = call_values(object, "instance_variables", 0, NULL);
  for (long i = 0; i < array_length(names); i++) {
    ID name = SYM2ID(rb_ary_entry(names, i));
    if (function(name, rb_ivar_get(object, name), argument) == ST_STOP) return;
  }
}

VALUE
(rb_str_resize)(VALUE string, long length)
{
  mrb_str_resize(state, from_value(string), (mrb_int)length);
  return string;
}

VALUE
(rb_hash_clear)(VALUE hash)
{
  return to_value(mrb_hash_clear(state, from_value(hash)));
}

VALUE
(rb_hash_dup)(VALUE hash)
{
  return call_values(hash, "dup", 0, NULL);
}

VALUE
(rb_struct_define)(const char *name, ...)
{
  VALUE members[1024];
  int count = 0;
  if (name) members[count++] = rb_utf8_str_new_cstr(name);
  va_list list;
  va_start(list, name);
  for (const char *member; count < 1024 && (member = va_arg(list, const char *)); count++) members[count] = ID2SYM(rb_intern(member));
  va_end(list);
  return call_values(class_named("Struct"), "new", count, members);
}

VALUE
(rb_struct_new)(VALUE klass, ...)
{
  long count = array_length(call_values(klass, "members", 0, NULL));
  VALUE *values = alloca(sizeof(VALUE) * (size_t)(count + 1));
  va_list list;
  va_start(list, klass);
  for (long i = 0; i < count; i++) values[i] = va_arg(list, VALUE);
  va_end(list);
  return call_values(klass, "new", (int)count, values);
}

VALUE
(rb_struct_alloc_noinit)(VALUE klass)
{
  VALUE structure = call_values(klass, "allocate", 0, NULL);
  VALUE initialize = call_values(class_named("Struct"), "instance_method", 1, &(VALUE){ ID2SYM(rb_intern("initialize")) });
  call_values(initialize, "bind_call", 1, &structure);
  return structure;
}

VALUE
(rb_struct_aset)(VALUE structure, VALUE member, VALUE value)
{
  VALUE arguments[2] = { member, value };
  return call_values(structure, "[]=", 2, arguments);
}

VALUE
(rb_struct_size)(VALUE structure)
{
  return call_values(structure, "size", 0, NULL);
}

VALUE
(rb_range_new)(VALUE first, VALUE last, int excludes_last)
{
  return made(mrb_range_new(state, from_value(first), from_value(last), excludes_last != 0));
}

int
(rb_range_values)(VALUE range, VALUE *first, VALUE *last, int *excludes_last)
{
  if (!mrb_range_p(from_value(range))) return FALSE;
  *first = call_values(range, "begin", 0, NULL);
  *last = call_values(range, "end", 0, NULL);
  *excludes_last = RTEST(call_values(range, "exclude_end?", 0, NULL));
  return TRUE;
}

VALUE
(rb_time_nano_new)(time_t seconds, long nanoseconds)
{
  VALUE arguments[3] = { LL2NUM(seconds), LONG2NUM(nanoseconds), ID2SYM(rb_intern("nsec")) };
  return call_values(rb_cTime, "at", 3, arguments);
}

struct timespec
(rb_time_timespec)(VALUE time)
{
  return (struct timespec){ .tv_sec = (time_t)NUM2LL(call_values(time, "to_i", 0, NULL)), .tv_nsec = NUM2LONG(call_values(time, "nsec", 0, NULL)) };
}

VALUE
(rb_reg_new_str)(VALUE source, int options)
{
  VALUE arguments[2] = { source, INT2FIX(options) };
  return call_values(class_named("Regexp"), "new", 2, arguments);
}

void
cruby_api_load(mrb_state *mrb, void (*init)(void))
{
  mrb_bool failed = FALSE;
  mrb_state *saved = state;
  state = mrb;
  set_variables();
  mrb_int wrapped_start = RARRAY_LEN(wrapped);
  mrb_value result = run_scoped(__builtin_frame_address(0), init_body, &init, &failed);
  while (RARRAY_LEN(wrapped) > wrapped_start) keep_marked_objects(mrb_ary_pop(mrb, wrapped));
  keep_globals();
  state = saved;
  if (failed) mrb_exc_raise(mrb, result);
}

void
mrb_picoruby_cruby_api_gem_init(mrb_state *mrb)
{
  cruby_api_load_init(mrb);
  main_thread = pthread_self();
  errinfo = mrb_nil_value();
  jump = mrb_nil_value();
  buffer_class = mrb_define_class_under(mrb, mrb_define_module(mrb, "CRubyApi"), "Buffer", mrb->string_class);
  wrapped = mrb_ary_new(mrb);
  mrb_gc_register(mrb, wrapped);
  kept_globals = mrb_ary_new(mrb);
  mrb_gc_register(mrb, kept_globals);
}

void
mrb_picoruby_cruby_api_gem_final(mrb_state *mrb)
{
}
