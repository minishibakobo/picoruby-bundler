#include <dlfcn.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <sys/stat.h>

#include "cruby.h"
#include <ruby/ractor.h>
#include <ruby/thread_native.h>
#include <ruby/vm.h>

VALUE (rb_int2big)(intptr_t number) { return rb_ll2inum(number); }
VALUE (rb_int2inum)(intptr_t number) { return rb_ll2inum(number); }
VALUE (rb_uint2big)(uintptr_t number) { return rb_ull2inum(number); }
VALUE (rb_uint2inum)(uintptr_t number) { return rb_ull2inum(number); }
long (rb_num2long)(VALUE value) { return (long)rb_num2ll(value); }
unsigned long (rb_num2ulong)(VALUE value) { return (unsigned long)rb_num2ull(value); }

void
(rb_out_of_int)(long number)
{
  rb_raise(rb_eRangeError, "integer %ld too %s to convert to 'int'", number, number < 0 ? "small" : "big");
}

long
(rb_num2int)(VALUE value)
{
  long number = rb_num2long(value);
  if (number != (int)number) rb_out_of_int(number);
  return number;
}

long (rb_fix2int)(VALUE value) { return rb_num2int(value); }

unsigned long
(rb_num2uint)(VALUE value)
{
  long number = rb_num2long(value);
  if (number < INT_MIN || number > (long)UINT_MAX) rb_raise(rb_eRangeError, "integer %ld too %s to convert to 'unsigned int'", number, number < 0 ? "small" : "big");
  return (unsigned long)number;
}

unsigned long (rb_fix2uint)(VALUE value) { return rb_num2uint(value); }

static long
within(VALUE value, long least, long most, const char *type)
{
  long number = rb_num2long(value);
  if (number < least || number > most) rb_raise(rb_eRangeError, "integer %ld too %s to convert to '%s'", number, number < least ? "small" : "big", type);
  return number;
}

short (rb_num2short)(VALUE value) { return (short)within(value, SHRT_MIN, SHRT_MAX, "short"); }
short (rb_fix2short)(VALUE value) { return rb_num2short(value); }
unsigned short (rb_num2ushort)(VALUE value) { return (unsigned short)within(value, SHRT_MIN, USHRT_MAX, "unsigned short"); }
unsigned short (rb_fix2ushort)(VALUE value) { return rb_num2ushort(value); }
double (rb_float_value)(VALUE value) { return rb_num2dbl(value); }
VALUE (rb_float_new_in_heap)(double number) { return rb_float_new(number); }
long long (rb_big2ll)(VALUE value) { return rb_num2ll(value); }
unsigned long long (rb_big2ull)(VALUE value) { return rb_num2ull(value); }
long (rb_big2long)(VALUE value) { return rb_num2long(value); }
unsigned long (rb_big2ulong)(VALUE value) { return rb_num2ulong(value); }
VALUE (rb_big_norm)(VALUE value) { return value; }
VALUE (rb_cstr2inum)(const char *text, int base) { return rb_cstr_to_inum(text, base, base == 2); }
VALUE (rb_str2inum)(VALUE text, int base) { return rb_str_to_inum(text, base, base == 2); }
double (rb_str_to_dbl)(VALUE text, int strict) { return rb_cstr_to_dbl(StringValueCStr(text), strict); }
void (rb_num_zerodiv)(void) { rb_raise(rb_eZeroDivError, "divided by 0"); }
VALUE (rb_check_to_int)(VALUE value) { return RB_INTEGER_TYPE_P(value) ? value : rb_check_convert_type(value, T_FIXNUM, "Integer", "to_int"); }
VALUE (rb_check_to_integer)(VALUE value, const char *method) { return RB_INTEGER_TYPE_P(value) ? value : rb_check_convert_type(value, T_FIXNUM, "Integer", method); }
VALUE (rb_check_to_float)(VALUE value) { return rb_obj_is_kind_of(value, rb_cNumeric) ? rb_to_float(value) : Qnil; }

static bool
of_type(VALUE value, int type)
{
  return type == T_FIXNUM ? RB_INTEGER_TYPE_P(value) : rb_type(value) == (enum ruby_value_type)type;
}

void
(rb_unexpected_type)(VALUE value, int type)
{
  rb_check_type(value, type);
  rb_raise(rb_eTypeError, "wrong argument type %s", rb_obj_classname(value));
}

VALUE
(rb_check_convert_type)(VALUE value, int type, const char *name, const char *method)
{
  if (of_type(value, type)) return value;
  VALUE converted = rb_check_funcall(value, rb_intern(method), 0, NULL);
  if (converted == Qundef || NIL_P(converted)) return Qnil;
  if (!of_type(converted, type)) rb_raise(rb_eTypeError, "can't convert %s to %s (%s#%s gives %s)", rb_obj_classname(value), name, rb_obj_classname(value), method, rb_obj_classname(converted));
  return converted;
}

VALUE (rb_check_array_type)(VALUE value) { return rb_check_convert_type(value, T_ARRAY, "Array", "to_ary"); }
VALUE (rb_check_hash_type)(VALUE value) { return rb_check_convert_type(value, T_HASH, "Hash", "to_hash"); }
VALUE (rb_any_to_s)(VALUE object) { return rb_sprintf("#<%s:%p>", rb_obj_classname(object), (void *)object); }

ID (rb_intern2)(const char *name, rb_len_t length) { return rb_intern3(name, length, rb_utf8_encoding()); }
ID (rb_intern_str)(VALUE name) { return rb_to_id(name); }
ID (rb_sym2id)(VALUE symbol) { return RB_STATIC_SYM_P(symbol) ? RSHIFT((unsigned long)symbol, RUBY_SPECIAL_SHIFT) : rb_to_id(symbol); }
VALUE (rb_id2str)(ID id) { return rb_sym2str(ID2SYM(id)); }
VALUE (rb_to_symbol)(VALUE name) { return ID2SYM(rb_to_id(name)); }
ID (rb_check_id)(volatile VALUE *name) { return rb_to_id(*name); }
VALUE (rb_check_symbol)(volatile VALUE *name) { return ID2SYM(rb_to_id(*name)); }
ID (rb_check_id_cstr)(const char *name, rb_len_t length, rb_encoding *encoding) { return rb_intern3(name, length, encoding); }
VALUE (rb_check_symbol_cstr)(const char *name, rb_len_t length, rb_encoding *encoding) { return ID2SYM(rb_intern3(name, length, encoding)); }
ID (rb_id_attrset)(ID id) { return rb_intern_str(rb_sprintf("%s=", rb_id2name(id))); }

VALUE (rb_define_class_id)(ID unused1, VALUE super) { return rb_class_new(super); }
VALUE (rb_define_class_id_under)(VALUE outer, ID name, VALUE super) { return (rb_define_class_under)(outer, rb_id2name(name), super); }
VALUE (rb_define_module_id_under)(VALUE outer, ID name) { return (rb_define_module_under)(outer, rb_id2name(name)); }
VALUE (rb_class_superclass)(VALUE klass) { return rb_funcall(klass, rb_intern("superclass"), 0); }
VALUE (rb_class_get_superclass)(VALUE klass) { VALUE super = rb_class_superclass(klass); return NIL_P(super) ? Qfalse : super; }
VALUE (rb_class_real)(VALUE klass) { while (klass && RTEST(rb_funcall(klass, rb_intern("singleton_class?"), 0))) klass = rb_class_get_superclass(klass); return klass; }
void (rb_attr)(VALUE klass, ID name, int read, int write, int unused1) { rb_define_attr(klass, rb_id2name(name), read, write); }
void (rb_define_global_const)(const char *name, VALUE value) { rb_define_const(rb_cObject, name, value); }
int (rb_obj_respond_to)(VALUE object, ID name, int hidden) { return RTEST(rb_funcall(object, rb_intern("respond_to?"), 2, ID2SYM(name), hidden ? Qtrue : Qfalse)); }
int (rb_method_boundp)(VALUE klass, ID name, int flags) { return RTEST(rb_funcall(klass, rb_intern("method_defined?"), 1, ID2SYM(name))) || (!(flags & 1) && RTEST(rb_funcall(klass, rb_intern("private_method_defined?"), 1, ID2SYM(name)))); }
int (rb_mod_method_arity)(VALUE klass, ID name) { return NUM2INT(rb_funcall(rb_funcall(klass, rb_intern("instance_method"), 1, ID2SYM(name)), rb_intern("arity"), 0)); }
int (rb_obj_method_arity)(VALUE object, ID name) { return NUM2INT(rb_funcall(rb_obj_method(object, ID2SYM(name)), rb_intern("arity"), 0)); }
VALUE (rb_f_notimplement)(int unused1, const VALUE *unused2, VALUE unused3, VALUE unused4) { rb_notimplement(); }
void (rb_notimplement)(void) { rb_raise(rb_eNotImpError, "%s() function is unimplemented on this machine", rb_id2name(rb_frame_this_func())); }
VALUE (rb_attr_get)(VALUE object, ID name) { return rb_ivar_get(object, name); }

VALUE
(rb_gv_set)(const char *name, VALUE value)
{
  VALUE setter = rb_eval_string("->(name, value) { eval(\"#{name} = value\") }");
  return rb_funcall(setter, rb_intern("call"), 2, *name == '$' ? rb_str_new_cstr(name) : rb_sprintf("$%s", name), value);
}

VALUE (rb_eval_string)(const char *code) { return rb_funcall(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern("evaluate"), 1, rb_utf8_str_new_cstr(code)); }
static VALUE evaluate(VALUE code) { return rb_eval_string((const char *)code); }
VALUE (rb_eval_string_protect)(const char *code, int *tag) { return rb_protect(evaluate, (VALUE)code, tag); }

VALUE (rb_funcallv_public)(VALUE receiver, ID name, int argc, const VALUE *argv) { return rb_funcallv(receiver, name, argc, argv); }

static VALUE
call_with(VALUE receiver, ID name, int argc, const VALUE *argv, VALUE block, bool keywords)
{
  VALUE arguments = rb_ary_new_from_values(argc, argv);
  return rb_funcall(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern("call"), 5, receiver, ID2SYM(name), arguments, keywords ? Qtrue : Qfalse, block);
}

static bool
keywords_given(int kind)
{
  return kind == RB_PASS_KEYWORDS || (kind == RB_PASS_CALLED_KEYWORDS && rb_keyword_given_p());
}

VALUE (rb_funcallv_kw)(VALUE receiver, ID name, int argc, const VALUE *argv, int kind) { return keywords_given(kind) ? call_with(receiver, name, argc, argv, Qnil, true) : rb_funcallv(receiver, name, argc, argv); }
VALUE (rb_funcallv_public_kw)(VALUE receiver, ID name, int argc, const VALUE *argv, int kind) { return rb_funcallv_kw(receiver, name, argc, argv, kind); }
VALUE (rb_funcall_with_block)(VALUE receiver, ID name, int argc, const VALUE *argv, VALUE block) { return call_with(receiver, name, argc, argv, block, false); }
VALUE (rb_funcall_with_block_kw)(VALUE receiver, ID name, int argc, const VALUE *argv, VALUE block, int kind) { return call_with(receiver, name, argc, argv, block, keywords_given(kind)); }
VALUE (rb_funcall_passing_block)(VALUE receiver, ID name, int argc, const VALUE *argv) { return call_with(receiver, name, argc, argv, rb_block_given_p() ? rb_block_proc() : Qnil, false); }
VALUE (rb_funcall_passing_block_kw)(VALUE receiver, ID name, int argc, const VALUE *argv, int kind) { return call_with(receiver, name, argc, argv, rb_block_given_p() ? rb_block_proc() : Qnil, keywords_given(kind)); }
VALUE (rb_check_funcall_kw)(VALUE receiver, ID name, int argc, const VALUE *argv, int kind) { return rb_respond_to(receiver, name) ? rb_funcallv_kw(receiver, name, argc, argv, kind) : Qundef; }
VALUE (rb_call_super_kw)(int argc, const VALUE *argv, int unused1) { return rb_call_super(argc, argv); }
void (rb_obj_call_init_kw)(VALUE object, int argc, const VALUE *argv, int kind) { if (keywords_given(kind)) call_with(object, rb_intern("initialize"), argc, argv, rb_block_given_p() ? rb_block_proc() : Qnil, true); else rb_obj_call_init(object, argc, argv); }
VALUE (rb_class_new_instance_pass_kw)(int argc, const VALUE *argv, VALUE klass) { return rb_keyword_given_p() ? rb_class_new_instance_kw(argc, argv, klass, RB_PASS_KEYWORDS) : rb_class_new_instance(argc, argv, klass); }
VALUE (rb_proc_call)(VALUE proc, VALUE arguments) { return rb_apply(proc, rb_intern("call"), arguments); }
VALUE (rb_proc_call_kw)(VALUE proc, VALUE arguments, int kind) { return call_with(proc, rb_intern("call"), (int)RARRAY_LENINT(arguments), rb_array_const_ptr(arguments), Qnil, keywords_given(kind)); }
VALUE (rb_method_call)(int argc, const VALUE *argv, VALUE method) { return rb_funcallv(method, rb_intern("call"), argc, argv); }
VALUE (rb_obj_instance_eval)(int argc, const VALUE *argv, VALUE self) { return rb_funcall_passing_block(self, rb_intern("instance_eval"), argc, argv); }
VALUE (rb_obj_instance_exec)(int argc, const VALUE *argv, VALUE self) { return rb_funcall_passing_block(self, rb_intern("instance_exec"), argc, argv); }
VALUE (rb_mod_module_eval)(int argc, const VALUE *argv, VALUE self) { return rb_funcall_passing_block(self, rb_intern("module_eval"), argc, argv); }

VALUE
(rb_yield_values)(int count, ...)
{
  VALUE *values = alloca(sizeof(VALUE) * (size_t)(count + 1));
  va_list list;
  va_start(list, count);
  for (int i = 0; i < count; i++) values[i] = va_arg(list, VALUE);
  va_end(list);
  return rb_yield_values2(count, values);
}

VALUE (rb_yield_splat)(VALUE values) { return rb_yield_values2(RARRAY_LENINT(values), rb_array_const_ptr(values)); }
VALUE (rb_enumeratorize_with_size)(VALUE object, VALUE name, int argc, const VALUE *argv, rb_enumerator_size_func *unused1) { return rb_enumeratorize(object, name, argc, argv); }
VALUE (rb_enumeratorize_with_size_kw)(VALUE object, VALUE name, int argc, const VALUE *argv, rb_enumerator_size_func *unused1, int unused2) { return rb_enumeratorize(object, name, argc, argv); }
void (rb_throw)(const char *tag, VALUE value) { rb_throw_obj(ID2SYM(rb_intern(tag)), value); }

VALUE (rb_str_new_static)(const char *bytes, rb_len_t length) { return (rb_str_new)(bytes, length); }
VALUE (rb_utf8_str_new_static)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_usascii_str_new)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_usascii_str_new_cstr)(const char *text) { return (rb_utf8_str_new_cstr)(text); }
VALUE (rb_usascii_str_new_static)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_enc_str_new_static)(const char *bytes, rb_len_t length, rb_encoding *encoding) { return (rb_enc_str_new)(bytes, length, encoding); }
VALUE (rb_external_str_new)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_external_str_new_cstr)(const char *text) { return (rb_utf8_str_new_cstr)(text); }
VALUE (rb_locale_str_new)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_locale_str_new_cstr)(const char *text) { return (rb_utf8_str_new_cstr)(text); }
VALUE (rb_filesystem_str_new)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_filesystem_str_new_cstr)(const char *text) { return (rb_utf8_str_new_cstr)(text); }
VALUE (rb_interned_str)(const char *bytes, rb_len_t length) { return rb_str_freeze((rb_utf8_str_new)(bytes, length)); }
VALUE (rb_interned_str_cstr)(const char *text) { return rb_interned_str(text, (long)strlen(text)); }
VALUE (rb_enc_interned_str_cstr)(const char *text, rb_encoding *encoding) { return rb_enc_interned_str(text, (long)strlen(text), encoding); }
VALUE (rb_str_to_interned_str)(VALUE string) { return rb_str_new_frozen(string); }
VALUE (rb_str_buf_new_cstr)(const char *text) { return (rb_str_new_cstr)(text); }
VALUE (rb_str_buf_cat_ascii)(VALUE string, const char *text) { return (rb_str_cat_cstr)(string, text); }
VALUE (rb_str_append)(VALUE string, VALUE other) { StringValue(other); return rb_str_concat(string, other); }
VALUE (rb_str_resurrect)(VALUE string) { return rb_str_dup(string); }
VALUE (rb_str_locktmp)(VALUE string) { return string; }
VALUE (rb_str_unlocktmp)(VALUE string) { return string; }
VALUE (rb_str_drop_bytes)(VALUE string, rb_len_t length) { return rb_str_replace(string, rb_str_subseq(string, length, RSTR_LEN(mrb_str_ptr(mrb_obj_value((void *)string))) - length)); }
VALUE (rb_str_export)(VALUE string) { return string; }
VALUE (rb_str_export_locale)(VALUE string) { return string; }
static VALUE encode(VALUE data) { return rb_funcall(((VALUE *)data)[0], rb_intern("encode"), 1, ((VALUE *)data)[1]); }

VALUE
(rb_str_conv_enc)(VALUE string, rb_encoding *from, rb_encoding *to)
{
  if (!to || !from || to == from) return string;
  if (to == rb_ascii8bit_encoding() || (rb_enc_asciicompat(to) && RTEST(rb_funcall(string, rb_intern("ascii_only?"), 0)))) {
    return rb_enc_get(string) == to ? string : rb_enc_associate(rb_str_dup(string), to);
  }
  int failed;
  VALUE converted = rb_protect(encode, (VALUE)(VALUE[]){ string, rb_enc_from_encoding(to) }, &failed);
  if (!failed) return converted;
  rb_set_errinfo(Qnil);
  return string;
}

VALUE (rb_str_conv_enc_opts)(VALUE string, rb_encoding *from, rb_encoding *to, int flags, VALUE options) { return rb_str_conv_enc(string, from, to); }
VALUE (rb_str_vcatf)(VALUE string, const char *format, va_list list) { return rb_str_concat(string, rb_vsprintf(format, list)); }
VALUE (rb_enc_vsprintf)(rb_encoding *encoding, const char *format, va_list list) { return rb_enc_associate(rb_vsprintf(format, list), encoding); }
st_index_t (rb_str_hash)(VALUE string) { return (st_index_t)NUM2LONG(rb_hash(string)); }
void (rb_must_asciicompat)(VALUE string) { if (rb_enc_get(string)->min_enc_len != 1) rb_raise(rb_eEncCompatError, "ASCII incompatible encoding: %s", rb_enc_get(string)->name); }
char *(rb_str_subpos)(VALUE string, long begin, long *length) { VALUE part = rb_str_substr(string, begin, *length); if (NIL_P(part)) return NULL; *length = NUM2LONG(rb_funcall(part, rb_intern("bytesize"), 0)); return RSTR_PTR(mrb_str_ptr(mrb_obj_value((void *)string))) + rb_str_offset(string, begin); }
long (rb_str_offset)(VALUE string, rb_len_t position) { return NUM2LONG(rb_funcall(rb_str_substr(string, 0, position), rb_intern("bytesize"), 0)); }

VALUE
(rb_enc_sprintf)(rb_encoding *encoding, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  VALUE text = rb_enc_vsprintf(encoding, format, list);
  va_end(list);
  return text;
}

int
(ruby_vsnprintf)(char *buffer, size_t size, const char *format, va_list list)
{
  return vsnprintf(buffer, size, format, list);
}

int
(ruby_snprintf)(char *buffer, size_t size, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  int length = vsnprintf(buffer, size, format, list);
  va_end(list);
  return length;
}

unsigned long (ruby_strtoul)(const char *text, char **end, int base) { return strtoul(text, end, base); }
double (ruby_strtod)(const char *text, char * *end) { return strtod(text, end); }
unsigned long (ruby_scan_oct)(const char *text, size_t length, size_t *read) { int overflow; return ruby_scan_digits(text, (ssize_t)length, 8, read, &overflow); }
unsigned long (ruby_scan_hex)(const char *text, size_t length, size_t *read) { int overflow; return ruby_scan_digits(text, (ssize_t)length, 16, read, &overflow); }
void (ruby_setenv)(const char *name, const char *value) { rb_funcall(rb_const_get(rb_cObject, rb_intern("ENV")), rb_intern("[]="), 2, rb_utf8_str_new_cstr(name), value ? rb_utf8_str_new_cstr(value) : Qnil); }

VALUE
(rb_get_path)(VALUE object)
{
  VALUE path = rb_check_funcall(object, rb_intern("to_path"), 0, NULL);
  if (path == Qundef) path = object;
  StringValueCStr(path);
  return rb_str_new_frozen(path);
}

VALUE (rb_get_path_no_checksafe)(VALUE object) { return rb_get_path(object); }

VALUE (rb_ary_hidden_new)(rb_len_t capacity) { return rb_ary_new_capa(capacity); }
VALUE (rb_ary_freeze)(VALUE array) { return rb_obj_freeze(array); }
void (rb_ary_modify)(VALUE array) { rb_check_frozen(array); }
void (rb_ary_free)(VALUE unused1) { }
VALUE (rb_ary_to_ary)(VALUE object) { VALUE array = rb_check_array_type(object); return NIL_P(array) ? rb_ary_new_from_args(1, object) : array; }
VALUE (rb_ary_cat)(VALUE array, const VALUE *values, rb_len_t count) { for (long i = 0; i < count; i++) rb_ary_push(array, values[i]); return array; }
VALUE (rb_ary_delete)(VALUE array, VALUE value) { return rb_funcall(array, rb_intern("delete"), 1, value); }
VALUE (rb_ary_aref)(int argc, const VALUE *argv, VALUE array) { return rb_funcallv(array, rb_intern("[]"), argc, argv); }
void (rb_mem_clear)(VALUE *values, rb_len_t count) { while (count-- > 0) *values++ = Qnil; }
VALUE (rb_hash_new_capa)(rb_len_t unused1) { return rb_hash_new(); }
VALUE (rb_hash_freeze)(VALUE hash) { return rb_obj_freeze(hash); }
VALUE (rb_ident_hash_new)(void) { return rb_funcall(rb_hash_new(), rb_intern("compare_by_identity"), 0); }

void
(rb_hash_bulk_insert)(long count, const VALUE *values, VALUE hash)
{
  for (long i = 0; i + 1 < count; i += 2) rb_hash_aset(hash, values[i], values[i + 1]);
}

VALUE (rb_struct_alloc)(VALUE klass, VALUE values) { return rb_apply(klass, rb_intern("new"), values); }

VALUE
(rb_struct_define_under)(VALUE outer, const char *name, ...)
{
  VALUE members = rb_ary_new();
  va_list list;
  va_start(list, name);
  for (const char *member; (member = va_arg(list, const char *));) rb_ary_push(members, ID2SYM(rb_intern(member)));
  va_end(list);
  VALUE klass = rb_apply(rb_cStruct, rb_intern("new"), members);
  rb_define_const(outer, name, klass);
  return klass;
}

VALUE (rb_gc_location)(VALUE object) { return object; }
void (rb_gc_mark_movable)(VALUE object) { rb_gc_mark(object); }
void (rb_gc_mark_maybe)(VALUE unused1) { }
void (rb_gc_register_address)(VALUE *address) { rb_global_variable(address); }
void (rb_gc_adjust_memory_usage)(ssize_t unused1) { }
void (rb_gc_update_moved)(VALUE *unused1) { }
int (rb_during_gc)(void) { return 0; }
size_t (rb_gc_count)(void) { return NUM2SIZET(rb_funcall(rb_mGC, rb_intern("count"), 0)); }
static int mark_value(st_data_t key, st_data_t value, st_data_t argument) { rb_gc_mark((VALUE)value); return ST_CONTINUE; }
static int mark_key(st_data_t key, st_data_t value, st_data_t argument) { rb_gc_mark((VALUE)key); return ST_CONTINUE; }
void (rb_mark_tbl)(struct st_table *table) { if (table) st_foreach(table, mark_value, 0); }
void (rb_mark_tbl_no_pin)(struct st_table *table) { rb_mark_tbl(table); }
void (rb_mark_set)(struct st_table *table) { if (table) st_foreach(table, mark_key, 0); }
void (rb_mark_hash)(struct st_table *table) { rb_mark_set(table); rb_mark_tbl(table); }
void (ruby_malloc_size_overflow)(size_t count, size_t size) { rb_raise(rb_eArgError, "malloc: possible integer overflow (%zu*%zu)", count, size); }
static size_t product(size_t count, size_t size) { size_t total; if (__builtin_mul_overflow(count, size, &total)) ruby_malloc_size_overflow(count, size); return total; }
void *(ruby_xmalloc2)(size_t count, size_t size) { return ruby_xmalloc(product(count, size)); }
void *(ruby_xrealloc2)(void *pointer, size_t count, size_t size) { return ruby_xrealloc(pointer, product(count, size)); }
void *(ruby_xrealloc_sized)(void *pointer, size_t size, size_t old) { return ruby_xrealloc(pointer, size); }
void *(ruby_xrealloc2_sized)(void *pointer, size_t count, size_t size, size_t old) { return ruby_xrealloc2(pointer, count, size); }
void (ruby_xfree_sized)(void *pointer, size_t unused1) { ruby_xfree(pointer); }
int (ruby_stack_check)(void) { return 0; }
void (rb_assert_failure)(const char *file, int line, const char *name, const char *condition) { fprintf(stderr, "Assertion Failed: %s:%d:%s:%s\n", file, line, name ? name : "", condition); abort(); }
void (rb_fatal)(const char *format, ...) { va_list list; va_start(list, format); vfprintf(stderr, format, list); va_end(list); abort(); }

VALUE (rb_obj_hide)(VALUE object) { return object; }
VALUE (rb_obj_reveal)(VALUE object, VALUE unused1) { return object; }
VALUE (rb_obj_freeze)(VALUE object) { return rb_str_freeze(object); }
void (rb_obj_freeze_inline)(VALUE object) { rb_obj_freeze(object); }
VALUE (rb_obj_frozen_p)(VALUE object) { return OBJ_FROZEN(object) ? Qtrue : Qfalse; }
void (rb_error_frozen_object)(VALUE object) { rb_exc_raise(rb_exc_new_str(rb_eFrozenError, rb_sprintf("can't modify frozen %s: %+"PRIsVALUE, rb_obj_classname(object), object))); }
void (rb_copy_generic_ivar)(VALUE to, VALUE from) { VALUE names = rb_obj_instance_variables(from); for (long i = 0; i < rb_array_len(names); i++) rb_ivar_set(to, SYM2ID(rb_ary_entry(names, i)), rb_ivar_get(from, SYM2ID(rb_ary_entry(names, i)))); }

int (rb_errno)(void) { return errno; }
void (rb_errno_set)(int number) { errno = number; }
int *(rb_errno_ptr)(void) { return &errno; }
VALUE (rb_syserr_new_str)(int number, VALUE message) { return rb_funcall(rb_eSystemCallError, rb_intern("new"), 2, message, INT2FIX(number)); }
VALUE (rb_syserr_new)(int number, const char *message) { return rb_syserr_new_str(number, message ? rb_utf8_str_new_cstr(message) : Qnil); }
void (rb_syserr_fail)(int number, const char *message) { rb_exc_raise(rb_syserr_new(number, message)); }
void (rb_syserr_fail_str)(int number, VALUE message) { rb_exc_raise(rb_syserr_new_str(number, message)); }
void (rb_sys_fail_str)(VALUE message) { rb_syserr_fail_str(errno, message); }
void (rb_mod_syserr_fail)(VALUE module, int number, const char *message) { VALUE error = rb_syserr_new(number, message); rb_extend_object(error, module); rb_exc_raise(error); }
void (rb_mod_sys_fail)(VALUE module, const char *message) { rb_mod_syserr_fail(module, errno, message); }
void (rb_eof_error)(void) { rb_raise(rb_eEOFError, "end of file reached"); }
VALUE (rb_exc_new)(VALUE klass, const char *message, rb_len_t length) { return rb_exc_new_str(klass, rb_utf8_str_new(message, length)); }

void
(rb_loaderror)(const char *format, ...)
{
  va_list list;
  va_start(list, format);
  VALUE message = rb_vsprintf(format, list);
  va_end(list);
  rb_exc_raise(rb_exc_new_str(rb_eLoadError, message));
}

void
(rb_name_error)(ID name, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  VALUE message = rb_vsprintf(format, list);
  va_end(list);
  rb_exc_raise(rb_funcall(rb_eNameError, rb_intern("new"), 2, message, ID2SYM(name)));
}

void
(rb_enc_raise)(rb_encoding *encoding, VALUE klass, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  VALUE message = rb_enc_vsprintf(encoding, format, list);
  va_end(list);
  rb_exc_raise(rb_exc_new_str(klass, message));
}

static VALUE verbose, debug;
VALUE *(rb_ruby_verbose_ptr)(void) { verbose = rb_gv_get("$VERBOSE"); return &verbose; }
VALUE *(rb_ruby_debug_ptr)(void) { debug = rb_gv_get("$DEBUG"); return &debug; }

VALUE (rb_io_taint_check)(VALUE io) { rb_check_frozen(io); return io; }
VALUE (rb_io_get_io)(VALUE object) { return rb_convert_type(object, T_FILE, "IO", "to_io"); }
VALUE (rb_io_check_io)(VALUE object) { return rb_check_convert_type(object, T_FILE, "IO", "to_io"); }
VALUE (rb_io_get_write_io)(VALUE io) { return io; }
VALUE (rb_io_path)(VALUE io) { return rb_respond_to(io, rb_intern("path")) ? rb_funcall(io, rb_intern("path"), 0) : Qnil; }
static char *bytes_of(VALUE string) { return RSTR_PTR(mrb_str_ptr(mrb_obj_value((void *)string))); }
static size_t size_of(VALUE string) { return RSTR_LEN(mrb_str_ptr(mrb_obj_value((void *)string))); }

VALUE (rb_io_addstr)(VALUE io, VALUE text) { rb_io_write(io, text); return io; }
VALUE (rb_io_printf)(int argc, const VALUE *argv, VALUE io) { if (argc > 0) rb_io_write(io, rb_f_sprintf(argc, argv)); return Qnil; }

VALUE
(rb_io_print)(int argc, const VALUE *argv, VALUE io)
{
  VALUE line = argc == 0 ? rb_gv_get("$_") : Qnil, between = rb_gv_get("$,"), end = rb_gv_get("$\\");
  if (argc == 0) rb_io_write(io, line);
  for (int i = 0; i < argc; i++) {
    if (i > 0 && !NIL_P(between)) rb_io_write(io, between);
    rb_io_write(io, argv[i]);
  }
  if (argc > 0 && !NIL_P(end)) rb_io_write(io, end);
  return Qnil;
}

static VALUE
puts_array(VALUE array, VALUE io, int again)
{
  if (again) return rb_io_puts(1, &(VALUE){ rb_str_new_cstr("[...]") }, io);
  for (long i = 0; i < rb_array_len(array); i++) rb_io_puts(1, &(VALUE){ rb_ary_entry(array, i) }, io);
  return Qnil;
}

VALUE
(rb_io_puts)(int argc, const VALUE *argv, VALUE io)
{
  if (argc == 0) rb_io_write(io, rb_str_new_cstr("\n"));
  for (int i = 0; i < argc; i++) {
    VALUE text = rb_check_string_type(argv[i]);
    if (NIL_P(text)) {
      VALUE array = rb_check_array_type(argv[i]);
      if (!NIL_P(array)) {
        rb_exec_recursive(puts_array, array, io);
        continue;
      }
      text = rb_obj_as_string(argv[i]);
    }
    size_t size = size_of(text);
    if (size == 0) rb_io_write(io, rb_str_new_cstr("\n"));
    else if (bytes_of(text)[size - 1] == '\n') rb_io_write(io, text);
    else rb_funcall(io, rb_intern("write"), 2, text, rb_str_new_cstr("\n"));
  }
  return Qnil;
}
void (rb_io_check_closed)(rb_io_t *file) { if (!file) rb_raise(rb_eIOError, "closed stream"); }
void (rb_io_check_initialized)(rb_io_t *file) { if (!file) rb_raise(rb_eIOError, "uninitialized stream"); }

int
(rb_io_mode)(VALUE io)
{
  int flags = fcntl(rb_io_descriptor(io), F_GETFL);
  int access = flags & O_ACCMODE;
  return access == O_RDONLY ? FMODE_READABLE : access == O_WRONLY ? FMODE_WRITABLE : FMODE_READWRITE;
}

#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wdeprecated-declarations"
void (rb_io_check_readable)(rb_io_t *file) { rb_io_check_closed(file); if (!(file->mode & FMODE_READABLE)) rb_raise(rb_eIOError, "not opened for reading"); }
void (rb_io_check_writable)(rb_io_t *file) { rb_io_check_closed(file); if (!(file->mode & FMODE_WRITABLE)) rb_raise(rb_eIOError, "not opened for writing"); }
void (rb_io_check_byte_readable)(rb_io_t *file) { rb_io_check_readable(file); }
void (rb_io_check_char_readable)(rb_io_t *file) { rb_io_check_readable(file); }
void (rb_io_set_nonblock)(rb_io_t *file) { int flags = fcntl(file->fd, F_GETFL); if (flags != -1 && !(flags & O_NONBLOCK)) fcntl(file->fd, F_SETFL, flags | O_NONBLOCK); }
#pragma GCC diagnostic pop

VALUE (rb_io_fdopen)(int descriptor, int flags, const char *unused1) { return rb_funcall(rb_cIO, rb_intern("for_fd"), 2, INT2NUM(descriptor), INT2NUM(flags)); }
int (rb_cloexec_open)(const char *path, int mode, mode_t flags) { return open(path, flags | O_CLOEXEC, mode); }
int (rb_cloexec_dup)(int descriptor) { return fcntl(descriptor, F_DUPFD_CLOEXEC, 3); }
int (rb_cloexec_dup2)(int from, int to) { int result = dup2(from, to); if (result > 2) rb_fd_fix_cloexec(result); return result; }
int (rb_cloexec_pipe)(int descriptors[2]) { int result = pipe(descriptors); if (result == 0) { rb_fd_fix_cloexec(descriptors[0]); rb_fd_fix_cloexec(descriptors[1]); } return result; }
int (rb_pipe)(int *descriptors) { return rb_cloexec_pipe(descriptors); }
int (rb_cloexec_fcntl_dupfd)(int descriptor, int least) { return fcntl(descriptor, F_DUPFD_CLOEXEC, least); }
void (rb_update_max_fd)(int unused1) { }
void (rb_fd_fix_cloexec)(int descriptor) { fcntl(descriptor, F_SETFD, fcntl(descriptor, F_GETFD) | FD_CLOEXEC); }
int (rb_reserved_fd_p)(int unused1) { return 0; }

static VALUE
wait_for(int descriptor, int events, VALUE timeout)
{
  return rb_funcall(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern("wait_for"), 3, INT2NUM(descriptor), INT2NUM(events), timeout);
}

VALUE (rb_io_wait)(VALUE io, VALUE events, VALUE timeout) { return wait_for(rb_io_descriptor(io), NUM2INT(events), timeout); }
int (rb_io_wait_readable)(int descriptor) { wait_for(descriptor, RUBY_IO_READABLE, Qnil); return 1; }
int (rb_io_wait_writable)(int descriptor) { wait_for(descriptor, RUBY_IO_WRITABLE, Qnil); return 1; }
int (rb_wait_for_single_fd)(int descriptor, int events, struct timeval *timeout) { VALUE ready = wait_for(descriptor, events, timeout ? DBL2NUM((double)timeout->tv_sec + (double)timeout->tv_usec / 1e6) : Qnil); return RB_INTEGER_TYPE_P(ready) ? NUM2INT(ready) : 0; }
int (rb_thread_wait_fd)(int descriptor) { return rb_io_wait_readable(descriptor); }
int (rb_thread_fd_writable)(int descriptor) { return rb_io_wait_writable(descriptor); }
void (rb_thread_fd_close)(int unused1) { }

void (rb_thread_check_ints)(void) { }
int (rb_thread_interrupted)(VALUE unused1) { return 0; }
bool (rb_thread_lock_native_thread)(void) { return false; }
void (rb_thread_sleep)(int seconds) { rb_funcall(rb_mKernel, rb_intern("sleep"), 1, INT2NUM(seconds)); }
void (rb_thread_wait_for)(struct timeval interval) { rb_funcall(rb_mKernel, rb_intern("sleep"), 1, DBL2NUM((double)interval.tv_sec + (double)interval.tv_usec / 1e6)); }
int (rb_thread_alone)(void) { return rb_array_len(rb_funcall(rb_cThread, rb_intern("list"), 0)) == 1; }
VALUE (rb_mutex_synchronize)(VALUE mutex, VALUE (*function)(VALUE), VALUE argument) { rb_mutex_lock(mutex); return rb_ensure(function, argument, rb_mutex_unlock, mutex); }

VALUE (rb_time_new)(time_t seconds, long microseconds) { return rb_time_nano_new(seconds, microseconds * 1000); }
VALUE (rb_time_timespec_new)(const struct timespec *time, int offset) { VALUE result = rb_time_nano_new(time->tv_sec, time->tv_nsec); return offset == INT_MAX ? result : offset == INT_MAX - 1 ? rb_funcall(result, rb_intern("utc"), 0) : rb_funcall(result, rb_intern("localtime"), 1, INT2NUM(offset)); }
struct timeval (rb_time_timeval)(VALUE time) { struct timespec exact = rb_time_timespec(time); return (struct timeval){ .tv_sec = exact.tv_sec, .tv_usec = exact.tv_nsec / 1000 }; }
struct timeval (rb_time_interval)(VALUE number) { double seconds = rb_num2dbl(number); if (seconds < 0) rb_raise(rb_eArgError, "time interval must not be negative"); return (struct timeval){ .tv_sec = (time_t)seconds, .tv_usec = (suseconds_t)((seconds - (double)(time_t)seconds) * 1e6) }; }
struct timespec (rb_time_timespec_interval)(VALUE number) { struct timeval interval = rb_time_interval(number); return (struct timespec){ .tv_sec = interval.tv_sec, .tv_nsec = interval.tv_usec * 1000 }; }
void (rb_timespec_now)(struct timespec *time) { clock_gettime(CLOCK_REALTIME, time); }

struct rb_ractor_local_key_struct {
  const struct rb_ractor_local_storage_type *type;
  VALUE value;
  void *pointer;
  bool set;
};

void (rb_ext_ractor_safe)(bool safe) { }
VALUE (rb_ractor_make_shareable)(VALUE object) { return rb_obj_freeze(object); }
VALUE (rb_ractor_make_shareable_copy)(VALUE object) { return rb_obj_freeze(rb_obj_clone(object)); }
VALUE (rb_ractor_stdin)(void) { return rb_gv_get("$stdin"); }
VALUE (rb_ractor_stdout)(void) { return rb_gv_get("$stdout"); }
VALUE (rb_ractor_stderr)(void) { return rb_gv_get("$stderr"); }
rb_ractor_local_key_t (rb_ractor_local_storage_ptr_newkey)(const struct rb_ractor_local_storage_type *type) { rb_ractor_local_key_t key = ruby_xcalloc(1, sizeof(*key)); key->type = type; key->value = Qnil; return key; }
rb_ractor_local_key_t (rb_ractor_local_storage_value_newkey)(void) { rb_ractor_local_key_t key = rb_ractor_local_storage_ptr_newkey(NULL); rb_gc_register_address(&key->value); return key; }
VALUE (rb_ractor_local_storage_value)(rb_ractor_local_key_t key) { return key->value; }
bool (rb_ractor_local_storage_value_lookup)(rb_ractor_local_key_t key, VALUE *value) { if (key->set) *value = key->value; return key->set; }
void (rb_ractor_local_storage_value_set)(rb_ractor_local_key_t key, VALUE value) { key->value = value; key->set = true; }
void *(rb_ractor_local_storage_ptr)(rb_ractor_local_key_t key) { return key->pointer; }
void (rb_ractor_local_storage_ptr_set)(rb_ractor_local_key_t key, void *pointer) { key->pointer = pointer; }
void (ruby_vm_at_exit)(void (*function)(ruby_vm_t *)) { atexit((void (*)(void))function); }

void *
(rb_ext_resolve_symbol)(const char *feature, const char *symbol)
{
  VALUE path = rb_funcall(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern("library_of"), 1, rb_utf8_str_new_cstr(feature));
  if (NIL_P(path)) return NULL;
  void *library = dlopen(StringValueCStr(path), RTLD_LAZY | RTLD_NOLOAD);
  return library ? dlsym(library, symbol) : NULL;
}

void
cruby_api_missing(const char *name)
{
  rb_raise(rb_eNotImpError, "PicoRuby has no %s for C extensions", name);
}
#include <ruby/util.h>

const char ruby_hexdigits[] = "0123456789abcdef0123456789ABCDEF";
#define TEN_NONE -1, -1, -1, -1, -1, -1, -1, -1, -1, -1
#define LETTERS 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35
const signed char ruby_digit36_to_number_table[256] = {
  TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, -1, -1, -1, -1, -1, -1, -1, -1,
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, -1, -1, -1, -1, -1, -1, -1,
  LETTERS, -1, -1, -1, -1, -1, -1, LETTERS, -1, -1, -1, -1, -1,
  TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, TEN_NONE, -1, -1, -1, -1, -1, -1, -1, -1
};
VALUE rb_fs = Qnil;

VALUE (rb_str_encode_ospath)(VALUE path) { return path; }
VALUE (rb_set_new_capa)(size_t size) { return rb_set_new(); }
VALUE (rb_yield_splat_kw)(VALUE values, int keywords) { return rb_yield_splat(values); }
VALUE (rb_yield_values_kw)(int argc, const VALUE *argv, int keywords) { return rb_yield_values2(argc, argv); }
VALUE (rb_block_call_kw)(VALUE receiver, ID name, int argc, const VALUE *argv, rb_block_call_func_t function, VALUE data, int keywords) { return rb_block_call(receiver, name, argc, argv, function, data); }
void (rb_error_frozen)(const char *what) { rb_raise(rb_eFrozenError, "can't modify frozen %s", what); }
int (rb_is_const_id)(ID id) { const char *name = rb_id2name(id); return name && name[0] >= 'A' && name[0] <= 'Z'; }
void (rb_provide)(const char *feature) { rb_ary_push(rb_gv_get("$LOADED_FEATURES"), rb_str_new_cstr(feature)); }
int (rb_provided)(const char *feature) { return RTEST(rb_funcall(rb_gv_get("$LOADED_FEATURES"), rb_intern("include?"), 1, rb_str_new_cstr(feature))); }
void (rb_exit)(int status) { rb_funcall(rb_mKernel, rb_intern("exit"), 1, INT2NUM(status)); abort(); }
void (rb_str_update)(VALUE string, long start, long length, VALUE text) { rb_funcall(string, rb_intern("[]="), 3, LONG2NUM(start), LONG2NUM(length), text); }

void
(rb_frozen_error_raise)(VALUE receiver, const char *format, ...)
{
  va_list list;
  va_start(list, format);
  VALUE message = rb_vsprintf(format, list);
  va_end(list);
  rb_exc_raise(rb_exc_new_str(rb_eFrozenError, message));
}

static VALUE
coerced(VALUE left, VALUE right, ID name)
{
  VALUE pair = rb_check_array_type(rb_check_funcall(right, rb_intern("coerce"), 1, &left));
  if (NIL_P(pair) || rb_array_len(pair) != 2) return Qundef;
  return rb_funcall(rb_ary_entry(pair, 0), name, 1, rb_ary_entry(pair, 1));
}

VALUE
(rb_num_coerce_bin)(VALUE left, VALUE right, ID name)
{
  VALUE result = rb_respond_to(right, rb_intern("coerce")) ? coerced(left, right, name) : Qundef;
  if (result == Qundef) rb_raise(rb_eTypeError, "%"PRIsVALUE" can't be coerced into %"PRIsVALUE, rb_special_const_p(right) ? rb_inspect(right) : rb_obj_class(right), rb_obj_class(left));
  return result;
}

VALUE (rb_num_coerce_bit)(VALUE left, VALUE right, ID name) { return rb_num_coerce_bin(left, right, name); }

VALUE
(rb_num_coerce_relop)(VALUE left, VALUE right, ID name)
{
  VALUE result = rb_respond_to(right, rb_intern("coerce")) ? coerced(left, right, name) : Qundef;
  if (result == Qundef || NIL_P(result)) {
    rb_raise(rb_eArgError, "comparison of %"PRIsVALUE" with %"PRIsVALUE" failed%s", rb_obj_class(left), rb_special_const_p(right) ? rb_inspect(right) : rb_obj_class(right), result == Qundef ? ": coercion was not possible" : "");
  }
  return result;
}

VALUE
(rb_io_maybe_wait)(int error, VALUE io, VALUE events, VALUE timeout)
{
  if (error == EAGAIN || error == EWOULDBLOCK) return rb_io_wait(io, events, timeout);
  if (error == EINTR) return events;
  return Qnil;
}

int (rb_io_maybe_wait_readable)(int error, VALUE io, VALUE timeout) { VALUE result = rb_io_maybe_wait(error, io, INT2FIX(RUBY_IO_READABLE), timeout); return RTEST(result) ? NUM2INT(result) : 0; }
int (rb_io_maybe_wait_writable)(int error, VALUE io, VALUE timeout) { VALUE result = rb_io_maybe_wait(error, io, INT2FIX(RUBY_IO_WRITABLE), timeout); return RTEST(result) ? NUM2INT(result) : 0; }

#define FD_BYTES(count) (((size_t)(count) + NFDBITS - 1) / NFDBITS * sizeof(fd_mask))
void (rb_fd_init)(rb_fdset_t *set) { set->maxfd = 0; set->fdset = ruby_xcalloc(1, sizeof(fd_set)); }
void (rb_fd_term)(rb_fdset_t *set) { ruby_xfree(set->fdset); set->maxfd = 0; set->fdset = NULL; }
void (rb_fd_zero)(rb_fdset_t *set) { if (set->fdset) memset(set->fdset, 0, FD_BYTES(set->maxfd) > sizeof(fd_set) ? FD_BYTES(set->maxfd) : sizeof(fd_set)); }

void
(rb_fd_set)(int descriptor, rb_fdset_t *set)
{
  size_t had = FD_BYTES(set->maxfd) > sizeof(fd_set) ? FD_BYTES(set->maxfd) : sizeof(fd_set), needed = FD_BYTES(descriptor + 1);
  if (needed > had) {
    set->fdset = ruby_xrealloc(set->fdset, needed);
    memset((char *)set->fdset + had, 0, needed - had);
  }
  if (descriptor >= set->maxfd) set->maxfd = descriptor + 1;
  ((fd_mask *)set->fdset)[descriptor / NFDBITS] |= (fd_mask)1 << (descriptor % NFDBITS);
}

void (rb_fd_clr)(int descriptor, rb_fdset_t *set) { if (descriptor < set->maxfd) ((fd_mask *)set->fdset)[descriptor / NFDBITS] &= ~((fd_mask)1 << (descriptor % NFDBITS)); }
int (rb_fd_isset)(int descriptor, const rb_fdset_t *set) { return descriptor < set->maxfd && (((const fd_mask *)set->fdset)[descriptor / NFDBITS] >> (descriptor % NFDBITS) & 1) != 0; }

typedef struct {
  int count, result, error;
  fd_set *read, *write, *except;
  struct timeval *timeout;
} select_t;

static void *
select_outside(void *data)
{
  select_t *call = data;
  call->result = select(call->count, call->read, call->write, call->except, call->timeout);
  call->error = errno;
  return NULL;
}

int
(rb_thread_fd_select)(int count, rb_fdset_t *read, rb_fdset_t *write, rb_fdset_t *except, struct timeval *timeout)
{
  select_t call = { count, 0, 0, read ? read->fdset : NULL, write ? write->fdset : NULL, except ? except->fdset : NULL, timeout };
  rb_thread_call_without_gvl(select_outside, &call, NULL, NULL);
  errno = call.error;
  return call.result;
}

void (rb_native_mutex_initialize)(rb_nativethread_lock_t *lock) { pthread_mutex_init(lock, NULL); }
void (rb_native_mutex_destroy)(rb_nativethread_lock_t *lock) { pthread_mutex_destroy(lock); }
void (rb_native_mutex_lock)(rb_nativethread_lock_t *lock) { pthread_mutex_lock(lock); }
int (rb_native_mutex_trylock)(rb_nativethread_lock_t *lock) { return pthread_mutex_trylock(lock); }
void (rb_native_mutex_unlock)(rb_nativethread_lock_t *lock) { pthread_mutex_unlock(lock); }
void (rb_native_cond_initialize)(rb_nativethread_cond_t *cond) { pthread_cond_init(cond, NULL); }
void (rb_native_cond_destroy)(rb_nativethread_cond_t *cond) { pthread_cond_destroy(cond); }
void (rb_native_cond_signal)(rb_nativethread_cond_t *cond) { pthread_cond_signal(cond); }
void (rb_native_cond_broadcast)(rb_nativethread_cond_t *cond) { pthread_cond_broadcast(cond); }
void (rb_native_cond_wait)(rb_nativethread_cond_t *cond, rb_nativethread_lock_t *lock) { pthread_cond_wait(cond, lock); }

typedef struct {
  size_t count, size, nails;
  bool least_word_first, least_byte_first;
} words_t;

static words_t
words_of(size_t count, size_t size, size_t nails, int flags)
{
  int words = flags & (INTEGER_PACK_MSWORD_FIRST | INTEGER_PACK_LSWORD_FIRST);
  int bytes = flags & (INTEGER_PACK_MSBYTE_FIRST | INTEGER_PACK_LSBYTE_FIRST | INTEGER_PACK_NATIVE_BYTE_ORDER);
  if (words == 0 && count > 1) rb_raise(rb_eArgError, "word order not specified");
  if (words == (INTEGER_PACK_MSWORD_FIRST | INTEGER_PACK_LSWORD_FIRST)) rb_raise(rb_eArgError, "unexpected word order");
  if (bytes == 0 && size > 1) rb_raise(rb_eArgError, "byte order not specified");
  if (bytes & (bytes - 1)) rb_raise(rb_eArgError, "unexpected byte order");
  if (size == 0) rb_raise(rb_eArgError, "invalid wordsize %"PRIuSIZE, size);
  if (size > SSIZE_MAX || count > (SIZE_MAX / 16) / size) rb_raise(rb_eArgError, "too big words: %"PRIuSIZE" * %"PRIuSIZE, count, size);
  if (nails >= size * CHAR_BIT) rb_raise(rb_eArgError, "too big nails: %"PRIuSIZE, nails);
#ifdef WORDS_BIGENDIAN
  bool native = false;
#else
  bool native = true;
#endif
  return (words_t){ count, size, nails, words == INTEGER_PACK_LSWORD_FIRST, bytes == INTEGER_PACK_NATIVE_BYTE_ORDER ? native : bytes == INTEGER_PACK_LSBYTE_FIRST };
}

static size_t
place_of(const words_t *words, size_t word, size_t byte, unsigned *width)
{
  size_t bits = words->size * CHAR_BIT - words->nails, before = byte * CHAR_BIT;
  *width = before >= bits ? 0 : bits - before < CHAR_BIT ? (unsigned)(bits - before) : CHAR_BIT;
  return (words->least_word_first ? word : words->count - 1 - word) * words->size + (words->least_byte_first ? byte : words->size - 1 - byte);
}

static unsigned
hex_digit(const char *digits, size_t length, size_t place)
{
  return place < length ? (unsigned)ruby_digit36_to_number_table[(unsigned char)digits[length - 1 - place]] : 0;
}

int
(rb_integer_pack)(VALUE integer, void *buffer, size_t count, size_t size, size_t nails, int flags)
{
  words_t words = words_of(count, size, nails, flags);
  integer = rb_to_int(integer);
  bool negative = RTEST(rb_funcall(integer, '<', 1, INT2FIX(0))), complement = negative && flags & INTEGER_PACK_2COMP;
  VALUE magnitude = rb_funcall(integer, rb_intern("abs"), 0), text = rb_funcall(magnitude, rb_intern("to_s"), 1, INT2FIX(16));
  const char *digits = bytes_of(text);
  size_t length = size_of(text), next = 0;
  unsigned held = 0, waiting = 0, carry = 1;
  for (size_t word = 0; word < count; word++) {
    for (size_t byte = 0; byte < size; byte++) {
      unsigned width;
      size_t place = place_of(&words, word, byte, &width);
      if (waiting < width) {
        unsigned value = hex_digit(digits, length, next) | hex_digit(digits, length, next + 1) << 4;
        next += 2;
        if (complement) {
          value = (value ^ 0xff) + carry;
          carry = value >> CHAR_BIT;
          value &= 0xff;
        }
        held |= value << waiting;
        waiting += CHAR_BIT;
      }
      ((unsigned char *)buffer)[place] = (unsigned char)(held & ((1u << width) - 1));
      held >>= width;
      waiting -= width;
    }
  }
  size_t bits = count * (size * CHAR_BIT - nails), used = NUM2SIZET(rb_funcall(magnitude, rb_intern("bit_length"), 0));
  RB_GC_GUARD(text);
  if (used == 0) return 0;
  bool over = used > bits;
  if (over && complement && used == bits + 1) over = NUM2SIZET(rb_funcall(rb_funcall(magnitude, '-', 1, INT2FIX(1)), rb_intern("bit_length"), 0)) > bits;
  return (negative ? -1 : 1) * (over ? 2 : 1);
}

VALUE
(rb_integer_unpack)(const void *buffer, size_t count, size_t size, size_t nails, int flags)
{
  words_t words = words_of(count, size, nails, flags);
  size_t bits = count * (size * CHAR_BIT - nails), length = bits / CHAR_BIT + 1, filled = 0;
  VALUE bytes = rb_str_new(NULL, length), text = rb_str_new(NULL, length * 2 + 1);
  unsigned char *values = (unsigned char *)bytes_of(bytes);
  char *digits = bytes_of(text);
  memset(values, 0, length);
  unsigned held = 0, waiting = 0;
  for (size_t word = 0; word < count; word++) {
    for (size_t byte = 0; byte < size; byte++) {
      unsigned width;
      size_t place = place_of(&words, word, byte, &width);
      held |= (((const unsigned char *)buffer)[place] & ((1u << width) - 1)) << waiting;
      waiting += width;
      if (waiting < CHAR_BIT) continue;
      values[filled++] = (unsigned char)held;
      held >>= CHAR_BIT;
      waiting -= CHAR_BIT;
    }
  }
  if (waiting) values[filled] = (unsigned char)held;
  bool negative = flags & INTEGER_PACK_NEGATIVE;
  if (flags & INTEGER_PACK_2COMP) {
    if (bits && values[(bits - 1) / CHAR_BIT] >> (bits - 1) % CHAR_BIT & 1) negative = true;
    if (negative) {
      values[bits / CHAR_BIT] |= (unsigned char)(0xff << bits % CHAR_BIT);
      unsigned carry = 1;
      for (size_t i = 0; i < length; i++) {
        unsigned value = (values[i] ^ 0xff) + carry;
        values[i] = (unsigned char)value;
        carry = value >> CHAR_BIT;
      }
      if (carry) rb_bug("rb_integer_unpack: no room for the magnitude");
    }
  }
  digits[0] = negative ? '-' : '+';
  for (size_t i = 0; i < length; i++) {
    digits[1 + i * 2] = ruby_hexdigits[values[length - 1 - i] >> 4];
    digits[2 + i * 2] = ruby_hexdigits[values[length - 1 - i] & 15];
  }
  RB_GC_GUARD(bytes);
  return rb_str_to_inum(text, 16, 0);
}

typedef struct recursion {
  VALUE (*function)(VALUE, VALUE, int);
  VALUE thread, object, paired, argument;
  ID name;
  struct recursion *before;
} recursion_t;

static recursion_t *recursions;

static VALUE
recursion_body(VALUE data)
{
  recursion_t *recursion = (recursion_t *)data;
  return recursion->function(recursion->object, recursion->argument, 0);
}

static VALUE
recursion_end(VALUE data)
{
  recursion_t **place = &recursions;
  while (*place != (recursion_t *)data) place = &(*place)->before;
  *place = (*place)->before;
  return Qnil;
}

static VALUE
run_recursive(VALUE (*function)(VALUE, VALUE, int), VALUE object, VALUE paired, VALUE argument)
{
  recursion_t recursion = { function, rb_thread_current(), object, paired, argument, rb_frame_this_func(), recursions };
  for (recursion_t *outer = recursions; outer; outer = outer->before) {
    if (outer->name == recursion.name && outer->thread == recursion.thread && outer->object == object && outer->paired == paired) return function(object, argument, 1);
  }
  recursions = &recursion;
  return rb_ensure(recursion_body, (VALUE)&recursion, recursion_end, (VALUE)&recursion);
}

VALUE (rb_exec_recursive)(VALUE (*function)(VALUE, VALUE, int), VALUE object, VALUE argument) { return run_recursive(function, object, 0, argument); }
VALUE (rb_exec_recursive_paired)(VALUE (*function)(VALUE, VALUE, int), VALUE object, VALUE paired, VALUE argument) { return run_recursive(function, object, paired, argument); }

typedef struct {
  void (*function)(VALUE);
  VALUE data;
} end_proc_t;

static VALUE
run_end_proc(RB_BLOCK_CALL_FUNC_ARGLIST(yielded, data))
{
  end_proc_t *end = (end_proc_t *)NUM2ULL(data);
  end->function(end->data);
  return Qnil;
}

void
(rb_set_end_proc)(void (*function)(VALUE), VALUE data)
{
  end_proc_t *end = ALLOC(end_proc_t);
  *end = (end_proc_t){ function, data };
  rb_gc_register_address(&end->data);
  rb_block_call(rb_mKernel, rb_intern("at_exit"), 0, NULL, run_end_proc, ULL2NUM((uintptr_t)end));
}

VALUE (rb_define_module_id)(ID name) { return rb_module_new(); }

void (rb_lastline_set)(VALUE line) { rb_gv_set("$_", line); }

static int
mode_of(const char *text)
{
  const char *rest = text + 1;
  int mode = 0;
  switch (*text) {
    case 'r': mode = FMODE_READABLE; break;
    case 'w': mode = FMODE_WRITABLE | FMODE_TRUNC | FMODE_CREATE; break;
    case 'a': mode = FMODE_WRITABLE | FMODE_APPEND | FMODE_CREATE; break;
    default: rb_raise(rb_eArgError, "invalid access mode %s", text);
  }
  for (; *rest && *rest != ':'; rest++) {
    if (*rest == 'b') mode |= FMODE_BINMODE;
    else if (*rest == 't') mode |= FMODE_TEXTMODE;
    else if (*rest == '+') mode |= FMODE_READWRITE;
    else if (*rest == 'x' && *text == 'w') mode |= FMODE_EXCL;
    else rb_raise(rb_eArgError, "invalid access mode %s", text);
  }
  if ((mode & FMODE_BINMODE) && (mode & FMODE_TEXTMODE)) rb_raise(rb_eArgError, "invalid access mode %s", text);
  return mode;
}

static int
mode_of_flags(int flags)
{
  int access = flags & O_ACCMODE, mode = access == O_RDONLY ? FMODE_READABLE : access == O_WRONLY ? FMODE_WRITABLE : FMODE_READWRITE;
  if (flags & O_APPEND) mode |= FMODE_APPEND;
  if (flags & O_TRUNC) mode |= FMODE_TRUNC;
  if (flags & O_CREAT) mode |= FMODE_CREATE;
  if (flags & O_EXCL) mode |= FMODE_EXCL;
  return mode;
}

static int
flags_of_mode(int mode)
{
  int access = mode & FMODE_READWRITE, flags = access == FMODE_READABLE ? O_RDONLY : access == FMODE_WRITABLE ? O_WRONLY : O_RDWR;
  if (mode & FMODE_APPEND) flags |= O_APPEND;
  if (mode & FMODE_TRUNC) flags |= O_TRUNC;
  if (mode & FMODE_CREATE) flags |= O_CREAT;
  if (mode & FMODE_EXCL) flags |= O_EXCL;
  return flags;
}

static void
read_encodings(VALUE external, VALUE internal, rb_encoding **to, rb_encoding **from, int *mode)
{
  VALUE text = rb_check_string_type(external);
  if (!NIL_P(text)) {
    if (NIL_P(internal)) {
      VALUE parts = rb_funcall(text, rb_intern("split"), 2, rb_str_new_cstr(":"), INT2FIX(2));
      text = rb_ary_entry(parts, 0);
      internal = rb_ary_entry(parts, 1);
    }
    if (RTEST(rb_funcall(text, rb_intern("match?"), 1, rb_reg_new_str(rb_str_new_cstr("\\Abom\\|utf"), 1)))) {
      if (mode) *mode |= FMODE_SETENC_BY_BOM;
      text = rb_str_substr(text, 4, NUM2LONG(rb_str_length(text)) - 4);
    }
    external = text;
  }
  if (!NIL_P(internal) && RTEST(rb_equal(internal, rb_str_new_cstr("-")))) internal = Qnil;
  rb_encoding *outside = NIL_P(external) ? NULL : rb_to_encoding(external), *inside = NIL_P(internal) ? NULL : rb_to_encoding(internal);
  bool converts = outside && inside && outside != inside;
  *to = converts ? inside : outside;
  *from = converts ? outside : NULL;
}

static VALUE
option(VALUE options, const char *name)
{
  return NIL_P(options) ? Qnil : rb_hash_lookup2(options, ID2SYM(rb_intern(name)), Qnil);
}

int
(rb_io_extract_encoding_option)(VALUE options, rb_encoding **to, rb_encoding **from, enum rb_io_mode *mode)
{
  VALUE both = option(options, "encoding"), external = option(options, "external_encoding"), internal = option(options, "internal_encoding");
  if (!NIL_P(both) && (!NIL_P(external) || !NIL_P(internal))) {
    rb_warn("Ignoring encoding parameter '%"PRIsVALUE"': %s_encoding is used", both, NIL_P(external) ? "internal" : "external");
    both = Qnil;
  }
  if (NIL_P(both) && NIL_P(external) && NIL_P(internal)) return 0;
  int found = 0;
  read_encodings(NIL_P(both) ? external : both, internal, to, from, &found);
  if (mode) *mode |= found;
  return 1;
}

void
(rb_io_extract_modeenc)(VALUE *mode, VALUE *permission, VALUE options, int *flags, enum rb_io_mode *result, rb_io_enc_t *encodings)
{
  *encodings = (rb_io_enc_t){ .ecopts = Qnil };
  if (!NIL_P(option(options, "mode"))) {
    if (!NIL_P(*mode)) rb_raise(rb_eArgError, "mode specified twice");
    *mode = option(options, "mode");
  }
  if (permission && !NIL_P(option(options, "perm"))) {
    if (!NIL_P(*permission)) rb_raise(rb_eArgError, "perm specified twice");
    *permission = option(options, "perm");
  }
  int found = FMODE_READABLE;
  if (RB_INTEGER_TYPE_P(*mode)) {
    found = mode_of_flags(NUM2INT(*mode));
  }
  else if (!NIL_P(*mode)) {
    StringValue(*mode);
    const char *text = StringValueCStr(*mode), *colon = strchr(text, ':');
    found = mode_of(text);
    if (colon) read_encodings(rb_str_new_cstr(colon + 1), Qnil, &encodings->enc, &encodings->enc2, &found);
  }
  if (!NIL_P(option(options, "flags"))) found |= mode_of_flags(NUM2INT(option(options, "flags")) | flags_of_mode(found));
  if (RTEST(option(options, "binmode"))) found |= FMODE_BINMODE;
  if (RTEST(option(options, "textmode"))) found |= FMODE_TEXTMODE;
  if ((found & FMODE_BINMODE) && (found & FMODE_TEXTMODE)) rb_raise(rb_eArgError, "both textmode and binmode specified");
  if (!NIL_P(options)) {
    enum rb_io_mode more = 0;
    if (rb_io_extract_encoding_option(options, &encodings->enc, &encodings->enc2, &more)) found |= more;
  }
  if ((found & FMODE_BINMODE) && !encodings->enc && !encodings->enc2) encodings->enc = rb_ascii8bit_encoding();
  *flags = flags_of_mode(found);
  *result = found;
}
