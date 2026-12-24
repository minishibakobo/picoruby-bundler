#ifndef PICORUBY_CRUBY_API_RUBY_H
#define PICORUBY_CRUBY_API_RUBY_H

#include <alloca.h>
#include <ctype.h>
#include <limits.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#define RUBY_INTEGER_UNIFICATION 1
#define HAVE_RUBY_ENCODING_H 1
#define HAVE_RUBY_ST_H 1
#define RUBY_EXTERN extern
#define RUBY_FUNC_EXPORTED
#define NORETURN(declaration) __attribute__((noreturn)) declaration
#define STRTOUL strtoul
#define STRNCASECMP strncasecmp
#define ISDIGIT(character) isdigit((unsigned char)(character))
#define ISLOWER(character) islower((unsigned char)(character))
#define ISUPPER(character) isupper((unsigned char)(character))
#define ISSPACE(character) isspace((unsigned char)(character))
#define ISALPHA(character) isalpha((unsigned char)(character))
#define ISALNUM(character) isalnum((unsigned char)(character))
#define DECIMAL_SIZE_OF_BITS(bits) (((bits) * 3010 + 9998) / 9999)
#define PRI_SIZE_PREFIX "z"
#define PRIuSIZE "zu"
#define rb_isdigit(character) ISDIGIT(character)
#define rb_isalpha(character) ISALPHA(character)
#define rb_tolower(character) TOLOWER(character)
#define TOUPPER(character) toupper((unsigned char)(character))
#define TOLOWER(character) tolower((unsigned char)(character))
#define STRINGIZE_TOKEN(token) #token
#define STRINGIZE(token) STRINGIZE_TOKEN(token)
#define LONG_LONG long long
#define HAVE_LONG_LONG 1
#define SIZEOF_SHORT __SIZEOF_SHORT__
#define SIZEOF_INT __SIZEOF_INT__
#define SIZEOF_LONG __SIZEOF_LONG__
#define SIZEOF_LONG_LONG __SIZEOF_LONG_LONG__
#define SIZEOF_VOIDP __SIZEOF_POINTER__
#define SIZEOF_SIZE_T __SIZEOF_SIZE_T__

typedef uintptr_t VALUE;
typedef intptr_t SIGNED_VALUE;
typedef uint32_t ID;
typedef struct cruby_api_encoding rb_encoding;

#define Qfalse ((VALUE)0)
#define Qnil ((VALUE)0x04)
#define Qtrue ((VALUE)0x14)
#define Qundef ((VALUE)0x24)
#define RUBY_Qfalse Qfalse
#define RUBY_Qnil Qnil
#define RUBY_Qtrue Qtrue
#define NIL_P(value) ((value) == Qnil)
#define RTEST(value) (((value) & ~Qnil) != 0)

#define RB_NIL_P(value) NIL_P(value)
#define RB_TEST(value) RTEST(value)
#define FIXNUM_P(value) (((value) & 1) != 0)

#define T_NONE 0x00
#define T_OBJECT 0x01
#define T_CLASS 0x02
#define T_MODULE 0x03
#define T_FLOAT 0x04
#define T_STRING 0x05
#define T_REGEXP 0x06
#define T_ARRAY 0x07
#define T_HASH 0x08
#define T_STRUCT 0x09
#define T_BIGNUM 0x0a
#define T_DATA 0x0c
#define T_COMPLEX 0x0e
#define T_RATIONAL 0x0f
#define T_NIL 0x11
#define T_TRUE 0x12
#define T_FALSE 0x13
#define T_SYMBOL 0x14
#define T_FIXNUM 0x15
#define RUBY_T_STRING T_STRING
#define RUBY_T_OBJECT T_OBJECT
#define RUBY_T_ARRAY T_ARRAY
#define RUBY_T_HASH T_HASH
#define RUBY_T_FIXNUM T_FIXNUM
#define TYPE(value) (cruby_api_type(value))
#define rb_type(value) TYPE(value)
#define RB_BUILTIN_TYPE(value) TYPE(value)
#define RBASIC_CLASS(value) rb_obj_class(value)
#define RB_SPECIAL_CONST_P(value) (((value) & 7) != 0 || (value) == Qfalse)
#define RB_FIXNUM_P(value) FIXNUM_P(value)
#define RB_FLONUM_P(value) (((value) & 3) == 2)
#define RB_STATIC_SYM_P(value) SYMBOL_P(value)
#define RUBY_ASSERT(condition) ((void)0)
#define RB_LIKELY(condition) __builtin_expect(!!(condition), 1)
#define RB_UNLIKELY(condition) __builtin_expect(!!(condition), 0)
#define UNREACHABLE_RETURN(value) __builtin_unreachable(); return value
#define HAVE_STDBOOL_H 1
#define SIZEOF_UINT64_T 8
#define RB_PASS_KEYWORDS 1
#define UNLIMITED_ARGUMENTS (-1)
#define PRIsVALUE "\x01"

#define rb_cObject (cruby_api_object_class())
#define rb_mKernel (cruby_api_class("Kernel"))
#define rb_eArgError (cruby_api_class("ArgumentError"))
#define rb_eTypeError (cruby_api_class("TypeError"))
#define rb_cString (cruby_api_string_class())
#define rb_cArray (cruby_api_array_class())
#define rb_cHash (cruby_api_hash_class())
#define rb_cInteger (cruby_api_integer_class())
#define rb_cFloat (cruby_api_float_class())
#define rb_cNumeric (cruby_api_class("Numeric"))
#define rb_cRational (cruby_api_class("Rational"))
#define rb_cTime (cruby_api_class("Time"))
#define rb_cClass (cruby_api_class("Class"))
#define rb_cBasicObject (cruby_api_class("BasicObject"))
#define rb_cSymbol (cruby_api_class("Symbol"))
#define rb_cRange (cruby_api_class("Range"))
#define rb_cRandom (cruby_api_class("Random"))
#define rb_cFile (cruby_api_class("File"))
#define rb_cTrueClass (cruby_api_class("TrueClass"))
#define rb_cFalseClass (cruby_api_class("FalseClass"))
#define rb_eIOError (cruby_api_class("IOError"))
#define rb_eEOFError (cruby_api_class("EOFError"))
#define rb_cProc (cruby_api_class("Proc"))
#define rb_mComparable (cruby_api_class("Comparable"))
#define rb_mEnumerable (cruby_api_class("Enumerable"))
#define rb_eSysStackError (cruby_api_class("SystemStackError"))
#define rb_eZeroDivError (cruby_api_class("ZeroDivisionError"))
#define rb_eFrozenError (cruby_api_class("FrozenError"))
#define rb_eNameError (cruby_api_class("NameError"))
#define rb_cIO (cruby_api_class("IO"))
#define rb_cEncoding (cruby_api_class("Encoding"))
#define rb_eException (cruby_api_class("Exception"))
#define rb_eStandardError (cruby_api_class("StandardError"))
#define rb_eRuntimeError (cruby_api_class("RuntimeError"))
#define rb_eRangeError (cruby_api_class("RangeError"))
#define rb_eIndexError (cruby_api_class("IndexError"))
#define rb_eNotImpError (cruby_api_class("NotImplementedError"))
#define rb_eLoadError (cruby_api_class("LoadError"))
#define rb_eNoMethodError (cruby_api_class("NoMethodError"))
#define rb_eFatal (cruby_api_class("Exception"))
#define rb_cModule (cruby_api_class("Module"))
#define rb_eNoMemError (cruby_api_class("NoMemoryError"))

VALUE cruby_api_object_class(void);
VALUE cruby_api_class(const char *name);
VALUE cruby_api_string_class(void);
VALUE cruby_api_array_class(void);
VALUE cruby_api_hash_class(void);
VALUE cruby_api_float_class(void);
VALUE cruby_api_integer_class(void);
VALUE cruby_api_integer(long long number);
long long cruby_api_long(VALUE value);
VALUE cruby_api_unsigned_integer(unsigned long long number);
unsigned long long cruby_api_unsigned_long(VALUE value);
int cruby_api_int(VALUE value);
int cruby_api_type(VALUE value);

ID rb_intern(const char *name);
#define rb_intern_const(name) rb_intern(name)
#define CONST_ID(variable, name) ((variable) = rb_intern(name))
#define RUBY_CONST_ID(variable, name) CONST_ID(variable, name)
ID rb_to_id(VALUE name);
VALUE ID2SYM(ID id);
ID rb_intern3(const char *name, long length, rb_encoding *encoding);
#define rb_intern_str(name) rb_to_id(name)
#define rb_id2sym(id) ID2SYM(id)
#define rb_id2str(id) rb_sym2str(ID2SYM(id))
#define rb_sym2id(symbol) rb_to_id(symbol)
#define rb_to_symbol(name) ID2SYM(rb_to_id(name))
#define SYM2ID(symbol) ((ID)((symbol) >> 8))
#define SYMBOL_P(value) (((value) & 0xff) == 0x0c)
const char *rb_id2name(ID id);
#define RB_SYMBOL_P(value) RB_TYPE_P(value, T_SYMBOL)

#define UINT2NUM(number) cruby_api_integer((long long)(number))
#define ULONG2NUM(number) cruby_api_unsigned_integer(number)
#define SIZET2NUM(number) cruby_api_unsigned_integer(number)
#define NUM2UINT(value) ((unsigned int)cruby_api_long(value))
#define INT2NUM(number) cruby_api_integer((long long)(number))
#define LONG2NUM(number) cruby_api_integer((long long)(number))
#define INT2FIX(number) cruby_api_integer((long long)(number))
#define LONG2FIX(number) cruby_api_integer((long long)(number))
#define rb_uint2inum(number) cruby_api_integer((long long)(number))
#define LL2NUM(number) cruby_api_integer(number)
#define ULL2NUM(number) cruby_api_unsigned_integer(number)
#define NUM2LL(value) cruby_api_long(value)
#define NUM2ULL(value) cruby_api_unsigned_long(value)
#define NUM2ULONG(value) ((unsigned long)cruby_api_unsigned_long(value))
#define NUM2SSIZET(value) ((ssize_t)cruby_api_long(value))
#define NUM2SIZET(value) ((size_t)cruby_api_unsigned_long(value))
#define NUM2INT(value) cruby_api_int(value)
#define FIX2INT(value) cruby_api_int(value)
#define NUM2LONG(value) ((long)cruby_api_long(value))
#define FIX2ULONG(value) ((unsigned long)FIX2LONG(value))
#define FIX2LONG(value) ((long)cruby_api_long(value))
#define RB_NUM2LONG(value) NUM2LONG(value)
#define RB_FIX2LONG(value) FIX2LONG(value)
#define rb_float_new(number) DBL2NUM(number)
VALUE DBL2NUM(double number);
double NUM2DBL(VALUE value);
#define rb_num2dbl(value) NUM2DBL(value)
#define RFLOAT_VALUE(value) NUM2DBL(value)
VALUE rb_Integer(VALUE value);
#define FIXNUM_MAX (INTPTR_MAX >> 1)
#define FIXNUM_MIN (INTPTR_MIN >> 1)
#define FIXABLE(number) ((number) <= FIXNUM_MAX && (number) >= FIXNUM_MIN)
#define RB_INTEGER_TYPE_P(value) (RB_TYPE_P(value, T_FIXNUM) || RB_TYPE_P(value, T_BIGNUM))
typedef uintptr_t st_index_t;
#define ST2FIX(hash) cruby_api_integer((long long)((hash) & (st_index_t)FIXNUM_MAX))
VALUE rb_rational_new(VALUE numerator, VALUE denominator);
#define rb_rational_new1(numerator) rb_rational_new(numerator, INT2FIX(1))
#define rb_rational_new2(numerator, denominator) rb_rational_new(numerator, denominator)
VALUE rb_rational_num(VALUE rational);
VALUE rb_rational_den(VALUE rational);
VALUE rb_int_positive_pow(long base, unsigned long exponent);
unsigned long ruby_scan_digits(const char *text, ssize_t length, int base, size_t *read, int *overflow);
VALUE rb_cstr_to_inum(const char *text, int base, int strict);
VALUE rb_str_to_inum(VALUE string, int base, int strict);
VALUE rb_num_coerce_cmp(VALUE left, VALUE right, ID name);
int rb_cmpint(VALUE order, VALUE left, VALUE right);
VALUE rb_hash(VALUE object);
st_index_t rb_memhash(const void *bytes, long length);
#define INTEGER_PACK_LSWORD_FIRST 0x02
#define INTEGER_PACK_NATIVE_BYTE_ORDER 0x40
#define INTEGER_PACK_2COMP 0x80
#define INTEGER_PACK_LITTLE_ENDIAN 0x22
int rb_integer_pack(VALUE integer, void *words, size_t count, size_t size, size_t nails, int flags);
VALUE rb_to_int(VALUE value);
#define rb_ll2inum(number) LL2NUM(number)
#define rb_ull2inum(number) ULL2NUM(number)
#define rb_big2ll(value) NUM2LL(value)
#define rb_big2ull(value) NUM2ULL(value)
int cruby_api_positive(VALUE integer);
#define RBIGNUM_POSITIVE_P(value) cruby_api_positive(value)
size_t rb_absint_size(VALUE integer, int *leading_zero_bits);
VALUE rb_big2str(VALUE integer, int base);
VALUE rb_complex_new(VALUE real, VALUE imaginary);

bool RB_TYPE_P(VALUE value, int type);
void Check_Type(VALUE value, int type);
#define rb_check_type(value, type) Check_Type(value, type)
char *cruby_api_string_pointer(VALUE string);
long cruby_api_string_length(VALUE string);
long cruby_api_array_length(VALUE array);
#ifndef MRUBY_H
#define RSTRING_PTR(string) cruby_api_string_pointer(string)
#define RSTRING_LEN(string) cruby_api_string_length(string)
#define RARRAY_LEN(array) cruby_api_array_length(array)
#define RARRAY_PTR(array) cruby_api_array_values(array)
#define RSTRING_END(string) (RSTRING_PTR(string) + RSTRING_LEN(string))
#define RSTRING_LENINT(string) ((int)RSTRING_LEN(string))
#endif
#define RSTRING_GETMEM(string, pointer, length) ((pointer) = RSTRING_PTR(string), (length) = RSTRING_LEN(string))
long cruby_api_hash_size(VALUE hash);
#define RHASH_SIZE(hash) cruby_api_hash_size(hash)
VALUE cruby_api_struct_get(VALUE structure, long index);
#define RSTRUCT_GET(structure, index) cruby_api_struct_get(structure, index)
#define RARRAY_LENINT(array) ((int)cruby_api_array_length(array))
const VALUE *cruby_api_array_values(VALUE array);
#define RARRAY_CONST_PTR(array) cruby_api_array_values(array)
#define RARRAY_AREF(array, index) rb_ary_entry(array, index)
VALUE cruby_api_string_value(VALUE *value);
char *cruby_api_string_value_pointer(VALUE *value);
char *cruby_api_string_value_cstr(VALUE *value);
#define StringValue(value) cruby_api_string_value(&(value))
#define StringValuePtr(value) cruby_api_string_value_pointer(&(value))
#define StringValueCStr(value) cruby_api_string_value_cstr(&(value))
#define rb_string_value_cstr(value) cruby_api_string_value_cstr(value)
VALUE rb_check_string_type(VALUE value);

VALUE rb_define_module(const char *name);
VALUE rb_define_module_under(VALUE outer, const char *name);
VALUE rb_define_class_under(VALUE outer, const char *name, VALUE super);
VALUE rb_define_class(const char *name, VALUE super);
void cruby_api_define_singleton_method(VALUE object, const char *name, void (*function)(void), int argc);
void cruby_api_define_method(VALUE klass, const char *name, void (*function)(void), int argc, const char *visibility);
#define rb_define_singleton_method(object, name, function, argc) cruby_api_define_singleton_method(object, name, (void (*)(void))(function), argc)
#define rb_define_method(klass, name, function, argc) cruby_api_define_method(klass, name, (void (*)(void))(function), argc, NULL)
#define rb_define_private_method(klass, name, function, argc) cruby_api_define_method(klass, name, (void (*)(void))(function), argc, "private")
#define rb_define_protected_method(klass, name, function, argc) cruby_api_define_method(klass, name, (void (*)(void))(function), argc, "protected")
#define rb_define_module_function(module, name, function, argc) (rb_define_private_method(module, name, function, argc), rb_define_singleton_method(module, name, function, argc))
void rb_define_alloc_func(VALUE klass, VALUE (*function)(VALUE));
void rb_undef_alloc_func(VALUE klass);
#define rb_check_arity(argc, min, max) ((argc) < (min) || ((max) >= 0 && (argc) > (max)) ? (rb_error_arity(argc, min, max), 0) : (argc))
void rb_include_module(VALUE module, VALUE included);
void rb_extend_object(VALUE object, VALUE module);
void rb_define_alias(VALUE klass, const char *name, const char *original);
void rb_undef_method(VALUE klass, const char *name);
void rb_const_set(VALUE module, ID name, VALUE value);
void rb_define_const(VALUE module, const char *name, VALUE value);
int rb_const_defined(VALUE module, ID name);
int rb_const_defined_at(VALUE module, ID name);
VALUE rb_const_remove(VALUE module, ID name);
VALUE rb_const_get_at(VALUE module, ID name);
VALUE rb_const_get(VALUE module, ID name);
void rb_gc_register_mark_object(VALUE object);
void rb_gc_mark(VALUE object);
#define rb_gc_mark_movable(object) rb_gc_mark(object)
void rb_global_variable(VALUE *variable);
#define rb_gc_register_address(variable) rb_global_variable(variable)
void rb_gc_unregister_address(VALUE *variable);
VALUE rb_gc_disable(void);
VALUE rb_gc_enable(void);
void rb_gc_mark_locations(const VALUE *start, const VALUE *end);
#define rb_gc_location(object) (object)
#define RB_GC_GUARD(object) (object)
#define RB_OBJ_WRITTEN(owner, old, value) ((void)(value), (owner))
#define RB_OBJ_WRITE(owner, slot, value) (*(slot) = (value))

typedef struct rb_data_type_struct {
  const char *wrap_struct_name;
  struct {
    void (*dmark)(void *data);
    void (*dfree)(void *data);
    size_t (*dsize)(const void *data);
    void (*dcompact)(void *data);
    void *reserved[1];
  } function;
  const struct rb_data_type_struct *parent;
  void *data;
  VALUE flags;
} rb_data_type_t;

#define RUBY_TYPED_FREE_IMMEDIATELY 1
#define RUBY_TYPED_WB_PROTECTED 32
#define RUBY_TYPED_DEFAULT_FREE ((void (*)(void *))-1)
#define RUBY_DEFAULT_FREE RUBY_TYPED_DEFAULT_FREE

int rb_typeddata_is_kind_of(VALUE object, const rb_data_type_t *type);
VALUE cruby_api_wrap(VALUE klass, const rb_data_type_t *type, void *data);
void *cruby_api_unwrap(VALUE object, const rb_data_type_t *type);
void **cruby_api_data(VALUE object);
#define rb_check_typeddata(object, type) cruby_api_unwrap(object, type)
#define TypedData_Wrap_Struct(klass, type, pointer) cruby_api_wrap(klass, type, pointer)
#define TypedData_Make_Struct(klass, c_type, type, pointer) (((pointer) = (c_type *)ruby_xcalloc(1, sizeof(c_type))), cruby_api_wrap(klass, type, pointer))
#define TypedData_Get_Struct(object, c_type, type, pointer) ((pointer) = (c_type *)cruby_api_unwrap(object, type))
#define RTYPEDDATA_DATA(object) (*cruby_api_data(object))
#define DATA_PTR(object) (*cruby_api_data(object))

void *ruby_xmalloc(size_t size);
void *ruby_xcalloc(size_t count, size_t size);
void *ruby_xrealloc(void *pointer, size_t size);
void ruby_xfree(void *pointer);
char *ruby_strdup(const char *text);
#define ruby_xrealloc2(pointer, count, size) ruby_xrealloc(pointer, (size_t)(count) * (size))
#define xmalloc ruby_xmalloc
#define xcalloc ruby_xcalloc
#define xrealloc ruby_xrealloc
#define xfree ruby_xfree
#define ALLOC(c_type) ((c_type *)ruby_xmalloc(sizeof(c_type)))
#define ALLOCA_N(c_type, count) ((c_type *)alloca(sizeof(c_type) * (count)))
#define ALLOC_N(c_type, count) ((c_type *)ruby_xcalloc(count, sizeof(c_type)))
#define REALLOC_N(variable, c_type, count) ((variable) = (c_type *)ruby_xrealloc(variable, sizeof(c_type) * (size_t)(count)))
#define MEMZERO(pointer, c_type, count) memset(pointer, 0, sizeof(c_type) * (count))
#define MEMMOVE(to, from, c_type, count) memmove(to, from, sizeof(c_type) * (count))
#define MEMCPY(to, from, c_type, count) memcpy(to, from, sizeof(c_type) * (count))
void *cruby_api_buffer(VALUE *holder, size_t size);
#define ALLOCV(holder, size) cruby_api_buffer(&(holder), size)
#define ALLOCV_N(c_type, holder, count) ((c_type *)cruby_api_buffer(&(holder), sizeof(c_type) * (count)))
#define RB_ALLOCV_N(c_type, holder, count) ALLOCV_N(c_type, holder, count)
#define RB_ALLOCV_END(holder) ALLOCV_END(holder)
#define ALLOCV_END(holder) ((void)((holder) = Qnil))

VALUE rb_obj_alloc(VALUE klass);
VALUE rb_obj_class(VALUE object);
VALUE cruby_api_class_of(VALUE object);
#define CLASS_OF(object) cruby_api_class_of(object)
#define rb_class_of(object) cruby_api_class_of(object)
VALUE rb_class_inherited_p(VALUE klass, VALUE other);
VALUE rb_singleton_class(VALUE object);
VALUE rb_class_new(VALUE super);
const char *rb_class2name(VALUE klass);
VALUE rb_path2class(const char *path);
VALUE rb_class_new_instance(int argc, const VALUE *argv, VALUE klass);
VALUE rb_class_new_instance_kw(int argc, const VALUE *argv, VALUE klass, int keywords);
const char *rb_obj_classname(VALUE object);
void rb_obj_call_init(VALUE object, int argc, const VALUE *argv);
VALUE rb_obj_is_kind_of(VALUE object, VALUE klass);
VALUE rb_obj_is_instance_of(VALUE object, VALUE klass);
VALUE rb_obj_dup(VALUE object);
VALUE rb_obj_clone(VALUE object);
VALUE rb_String(VALUE object);
void rb_define_attr(VALUE klass, const char *name, int read, int write);
VALUE rb_obj_as_string(VALUE object);
int rb_respond_to(VALUE object, ID name);
VALUE rb_iv_set(VALUE object, const char *name, VALUE value);
VALUE rb_iv_get(VALUE object, const char *name);
#define rb_attr_get rb_ivar_get
int rb_ivar_defined(VALUE object, ID name);
st_index_t rb_ivar_count(VALUE object);
void cruby_api_ivar_foreach(VALUE object, int (*function)(ID, VALUE, VALUE), VALUE argument);
#define rb_ivar_foreach(object, function, argument) cruby_api_ivar_foreach(object, (int (*)(ID, VALUE, VALUE))(function), (VALUE)(argument))
VALUE rb_ivar_get(VALUE object, ID name);
VALUE rb_ivar_set(VALUE object, ID name, VALUE value);
VALUE rb_funcall(VALUE receiver, ID name, int argc, ...);
ID cruby_api_operator(int character);
#define rb_funcall(receiver, name, ...) rb_funcall(receiver, _Generic((name), int: cruby_api_operator((int)(name)), default: (name)), __VA_ARGS__)
VALUE rb_apply(VALUE receiver, ID name, VALUE arguments);
VALUE rb_funcallv(VALUE receiver, ID name, int argc, const VALUE *argv);
#define rb_funcall2 rb_funcallv
#define rb_funcall3 rb_funcallv
VALUE rb_require(const char *feature);
VALUE rb_path_to_class(VALUE path);
VALUE rb_check_funcall(VALUE receiver, ID name, int argc, const VALUE *argv);
VALUE rb_call_super(int argc, const VALUE *argv);
int rb_block_given_p(void);
void rb_need_block(void);
VALUE rb_block_proc(void);
VALUE rb_yield(VALUE value);
VALUE cruby_api_enumerator(VALUE object, int argc, const VALUE *argv);
#define RETURN_ENUMERATOR(object, argc, argv) do { if (!rb_block_given_p()) return cruby_api_enumerator(object, argc, argv); } while (0)
#define RB_BLOCK_CALL_FUNC_ARGLIST(yielded, data) VALUE yielded, VALUE data, int argc, const VALUE *argv, VALUE blockarg
typedef VALUE rb_block_call_func(RB_BLOCK_CALL_FUNC_ARGLIST(yielded, data));
VALUE rb_block_call(VALUE receiver, ID name, int argc, const VALUE *argv, rb_block_call_func *function, VALUE data);
__attribute__((noreturn)) void rb_iter_break(void);
VALUE rb_catch(const char *tag, rb_block_call_func *function, VALUE data);
VALUE rb_catch_obj(VALUE tag, rb_block_call_func *function, VALUE data);
__attribute__((noreturn)) void rb_throw_obj(VALUE tag, VALUE value);

VALUE rb_str_new(const char *bytes, long length);
VALUE rb_utf8_str_new(const char *bytes, long length);
VALUE rb_utf8_str_new_cstr(const char *text);
VALUE rb_str_new_cstr(const char *text);
#define rb_str_new2 rb_str_new_cstr
#define rb_usascii_str_new2 rb_utf8_str_new_cstr
#define rb_utf8_str_new_static(bytes, length) rb_utf8_str_new(bytes, length)
VALUE rb_str_new_frozen(VALUE string);
VALUE rb_str_buf_new(long capacity);
VALUE rb_str_concat(VALUE string, VALUE other);
VALUE rb_str_cat(VALUE string, const char *bytes, long length);
VALUE rb_str_cat_cstr(VALUE string, const char *text);
VALUE rb_str_split(VALUE string, const char *separator);
VALUE rb_str_freeze(VALUE string);
#define rb_obj_freeze(object) rb_str_freeze(object)
#define RB_OBJ_FREEZE(object) rb_str_freeze(object)
int cruby_api_frozen(VALUE object);
#define RB_OBJ_FROZEN_RAW(object) cruby_api_frozen(object)
#define RB_OBJ_FROZEN(object) cruby_api_frozen(object)
#define OBJ_FROZEN(object) cruby_api_frozen(object)
#define rb_obj_frozen_p(object) (cruby_api_frozen(object) ? Qtrue : Qfalse)
#define rb_obj_hide(object) (object)
VALUE rb_inspect(VALUE object);
VALUE rb_str_tmp_new(long length);
VALUE rb_str_new_shared(VALUE string);
VALUE rb_str_replace(VALUE string, VALUE other);
void rb_str_modify(VALUE string);
void rb_str_set_len(VALUE string, long length);
VALUE rb_str_resize(VALUE string, long length);
VALUE rb_str_substr(VALUE string, long begin, long length);
VALUE rb_str_intern(VALUE string);
#define rb_str_to_interned_str(string) rb_str_freeze(string)
VALUE rb_str_catf(VALUE string, const char *format, ...);
VALUE rb_convert_type(VALUE value, int type, const char *name, const char *method);
#define rb_cstr2inum(text, base) rb_cstr_to_inum(text, base, 1)
double rb_cstr_to_dbl(const char *text, int strict);
VALUE rb_class_name(VALUE klass);
VALUE rb_io_write(VALUE io, VALUE string);
VALUE rb_io_flush(VALUE io);
VALUE rb_obj_is_proc(VALUE object);
VALUE rb_proc_call_with_block(VALUE proc, int argc, const VALUE *argv, VALUE block);
#define ruby_stack_check() 0
#define rb_ary_freeze(array) rb_str_freeze(array)
void rb_check_frozen(VALUE object);
VALUE rb_str_dup(VALUE string);
VALUE rb_str_to_str(VALUE object);
VALUE rb_str_plus(VALUE left, VALUE right);
VALUE rb_str_subseq(VALUE string, long begin, long length);
VALUE rb_str_format(int argc, const VALUE *argv, VALUE format);
VALUE rb_f_sprintf(int argc, const VALUE *argv);
VALUE rb_str_encode(VALUE string, VALUE encoding, int flags, VALUE options);
VALUE rb_sym2str(VALUE symbol);
#define rb_str_buf_cat rb_str_cat
#define rb_str_append rb_str_concat
#define rb_usascii_str_new(bytes, length) rb_utf8_str_new(bytes, length)
#define rb_strlen_lit(text) (sizeof(text "") - 1)
#define OBJ_FREEZE(object) rb_str_freeze(object)
#define OBJ_FREEZE_RAW(object) rb_str_freeze(object)
VALUE rb_sprintf(const char *format, ...);
VALUE rb_vsprintf(const char *format, va_list list);
rb_encoding *rb_utf8_encoding(void);
rb_encoding *rb_ascii8bit_encoding(void);
VALUE rb_enc_associate(VALUE string, rb_encoding *encoding);
rb_encoding *rb_to_encoding(VALUE encoding);
#define rb_usascii_encoding() rb_utf8_encoding()
#define rb_enc_str_asciicompat_p(string) ((void)(string), 1)
#define rb_enc_check(left, right) ((void)(right), rb_enc_get(left))
#define rb_enc_copy(to, from) ((void)rb_enc_associate(to, rb_enc_get(from)))
#define rb_enc_sprintf(encoding, ...) rb_sprintf(__VA_ARGS__)
VALUE rb_enc_from_encoding(rb_encoding *encoding);
int rb_enc_str_asciionly_p(VALUE string);
rb_encoding *rb_default_internal_encoding(void);
int rb_ascii8bit_encindex(void);
int rb_utf8_encindex(void);
int rb_usascii_encindex(void);
int rb_enc_find_index(const char *name);
rb_encoding *rb_enc_find(const char *name);
rb_encoding *rb_enc_from_index(int index);
VALUE rb_obj_encoding(VALUE string);
int rb_to_encoding_index(VALUE encoding);
int rb_enc_get_index(VALUE string);
rb_encoding *rb_enc_get(VALUE string);
#define RB_ENCODING_GET(string) rb_enc_get_index(string)
#define RB_ENCODING_GET_INLINED(string) rb_enc_get_index(string)
#define ENCODING_GET_INLINED(string) rb_enc_get_index(string)
#define ENCODING_GET(string) rb_enc_get_index(string)
#define ENCODING_SET(string, index) rb_enc_associate_index(string, index)
enum { RUBY_ENC_CODERANGE_UNKNOWN, ENC_CODERANGE_7BIT, ENC_CODERANGE_VALID, ENC_CODERANGE_BROKEN };
#define RB_ENC_CODERANGE(string) RUBY_ENC_CODERANGE_UNKNOWN
int rb_enc_str_coderange(VALUE string);
#define ENC_CODERANGE_ASCIIONLY(string) (rb_enc_str_coderange(string) == ENC_CODERANGE_7BIT)
long rb_enc_strlen(const char *start, const char *end, rb_encoding *encoding);
char *rb_enc_left_char_head(const char *start, const char *position, const char *end, rb_encoding *encoding);
VALUE rb_enc_associate_index(VALUE string, int index);
VALUE rb_str_export_to_enc(VALUE string, rb_encoding *encoding);
VALUE rb_enc_str_new(const char *bytes, long length, rb_encoding *encoding);
VALUE rb_enc_str_new_cstr(const char *text, rb_encoding *encoding);
VALUE rb_external_str_new_with_enc(const char *bytes, long length, rb_encoding *encoding);
VALUE rb_enc_str_buf_cat(VALUE string, const char *bytes, long length, rb_encoding *encoding);
VALUE rb_str_conv_enc(VALUE string, rb_encoding *from, rb_encoding *to);
#define rb_enc_interned_str_cstr(text, encoding) rb_enc_interned_str(text, (long)strlen(text), encoding)
VALUE rb_enc_interned_str(const char *bytes, long length, rb_encoding *encoding);

VALUE rb_ary_new(void);
VALUE rb_ary_dup(VALUE array);
VALUE rb_ary_new_capa(long capacity);
#define rb_ary_new2 rb_ary_new_capa
#define rb_ary_tmp_new rb_ary_new_capa
VALUE rb_ary_new_from_values(long count, const VALUE *values);
VALUE rb_ary_new_from_args(long count, ...);
#define rb_ary_new3 rb_ary_new_from_args
#define rb_ary_new4 rb_ary_new_from_values
VALUE rb_assoc_new(VALUE first, VALUE second);
VALUE rb_ary_delete_at(VALUE array, long index);
VALUE rb_range_beg_len(VALUE range, long *begin, long *length, long size, int raise);
VALUE rb_ary_push(VALUE array, VALUE value);
VALUE rb_ary_pop(VALUE array);
VALUE rb_ary_includes(VALUE array, VALUE value);
VALUE rb_ary_join(VALUE array, VALUE separator);
void rb_ary_store(VALUE array, long index, VALUE value);
VALUE rb_ary_subseq(VALUE array, long begin, long length);
VALUE rb_ary_entry(VALUE array, long index);

VALUE rb_hash_new(void);
#define rb_hash_new_capa(capacity) rb_hash_new()
VALUE rb_hash_aset(VALUE hash, VALUE key, VALUE value);
VALUE rb_hash_aref(VALUE hash, VALUE key);
VALUE rb_hash_delete(VALUE hash, VALUE key);
VALUE rb_hash_clear(VALUE hash);
VALUE rb_hash_dup(VALUE hash);
#define rb_hash_freeze(hash) rb_str_freeze(hash)
void cruby_api_hash_foreach(VALUE hash, int (*function)(VALUE, VALUE, VALUE), VALUE argument, bool keeps_nothing);
#ifdef CRUBY_API_CALLBACK_KEEPS_NOTHING
#define CRUBY_API_NAME(function) #function
#define CRUBY_API_EXPANDED_NAME(function) CRUBY_API_NAME(function)
#define CRUBY_API_KEEPS_NOTHING(name) (strcmp(name, CRUBY_API_EXPANDED_NAME(CRUBY_API_CALLBACK_KEEPS_NOTHING)) == 0)
#else
#define CRUBY_API_KEEPS_NOTHING(name) false
#endif
#define rb_hash_foreach(hash, function, argument) cruby_api_hash_foreach(hash, (int (*)(VALUE, VALUE, VALUE))(function), (VALUE)(argument), CRUBY_API_KEEPS_NOTHING(#function))
VALUE rb_hash_lookup(VALUE hash, VALUE key);
VALUE rb_hash_lookup2(VALUE hash, VALUE key, VALUE fallback);

#define RB_SCAN_ARGS_LAST_HASH_KEYWORDS 3
#define rb_scan_args_kw(keywords, ...) rb_scan_args(__VA_ARGS__)
int rb_scan_args(int argc, const VALUE *argv, const char *format, ...);
__attribute__((noreturn)) void rb_raise(VALUE klass, const char *format, ...);
__attribute__((noreturn)) void rb_error_arity(int argc, int min, int max);
#define rb_fatal rb_bug
__attribute__((noreturn)) void rb_sys_fail(const char *message);
__attribute__((noreturn)) void rb_bug(const char *format, ...);
#define UNREACHABLE __builtin_unreachable()
int rb_get_kwargs(VALUE hash, const ID *names, int required, int optional, VALUE *values);
__attribute__((noreturn)) void rb_memerror(void);
__attribute__((noreturn)) void rb_exc_raise(VALUE exception);
__attribute__((noreturn)) void rb_jump_tag(int state);
VALUE rb_exc_new_cstr(VALUE klass, const char *message);
VALUE rb_exc_new_str(VALUE klass, VALUE message);
#define rb_exc_new2 rb_exc_new_cstr
#define rb_exc_new3 rb_exc_new_str
VALUE rb_errinfo(void);
void rb_set_errinfo(VALUE exception);
VALUE rb_protect(VALUE (*body)(VALUE), VALUE argument, int *state);
VALUE rb_rescue2(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*rescue)(VALUE, VALUE), VALUE rescue_argument, ...);
VALUE rb_thread_create(VALUE (*function)(void *), void *argument);
int ruby_native_thread_p(void);
VALUE rb_rescue(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*rescue)(VALUE, VALUE), VALUE rescue_argument);
VALUE rb_ensure(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*cleanup)(VALUE), VALUE cleanup_argument);
typedef void rb_unblock_function_t(void *);
void *rb_thread_call_without_gvl(void *(*function)(void *), void *argument, void (*unblock)(void *), void *unblock_argument);
void *rb_thread_call_with_gvl(void *(*function)(void *), void *argument);

VALUE rb_struct_define(const char *name, ...);
VALUE rb_struct_new(VALUE klass, ...);
VALUE rb_struct_alloc_noinit(VALUE klass);
VALUE rb_struct_aset(VALUE structure, VALUE member, VALUE value);
VALUE rb_struct_size(VALUE structure);
VALUE rb_range_new(VALUE first, VALUE last, int excludes_last);
int rb_range_values(VALUE range, VALUE *first, VALUE *last, int *excludes_last);
VALUE rb_time_nano_new(time_t seconds, long nanoseconds);
struct timespec rb_time_timespec(VALUE time);
#define rb_mutex_new() Qnil
#define rb_mutex_lock(mutex) ((void)(mutex))
#define rb_mutex_unlock(mutex) ((void)(mutex))

VALUE rb_marshal_load(VALUE source);
VALUE rb_gv_get(const char *name);
int rb_proc_arity(VALUE proc);
#define rb_copy_generic_ivar(to, from) ((void)(to), (void)(from))
#define rb_thread_check_ints() ((void)0)
typedef pid_t rb_pid_t;

VALUE rb_reg_new(const char *source, long length, int options);
VALUE rb_reg_nth_match(int number, VALUE match);
VALUE rb_backref_get(void);
void rb_backref_set(VALUE match);
#define rb_match_busy(match) ((void)(match))
VALUE rb_reg_new_str(VALUE source, int options);
#define ONIG_OPTION_IGNORECASE 1
#define ONIG_OPTION_EXTEND 2
#define ONIG_OPTION_MULTILINE 4

VALUE rb_thread_current(void);
VALUE rb_thread_local_aref(VALUE thread, ID name);
VALUE rb_thread_local_aset(VALUE thread, ID name, VALUE value);

typedef enum { RB_WARN_CATEGORY_NONE, RB_WARN_CATEGORY_DEPRECATED, RB_WARN_CATEGORY_EXPERIMENTAL } rb_warning_category_t;
#define HAVE_RB_CATEGORY_WARNING 1
void rb_warning(const char *format, ...);
void rb_warn(const char *format, ...);
void rb_category_warn(rb_warning_category_t category, const char *format, ...);
void rb_category_warning(rb_warning_category_t category, const char *format, ...);

typedef uintptr_t st_data_t;
typedef struct cruby_api_table st_table;
enum st_retval { ST_CONTINUE, ST_STOP, ST_DELETE, ST_CHECK };
st_table *st_init_numtable(void);
st_table *st_init_numtable_with_size(size_t size);
int st_insert(st_table *table, st_data_t key, st_data_t value);
int st_lookup(st_table *table, st_data_t key, st_data_t *value);
int st_delete(st_table *table, st_data_t *key, st_data_t *value);
int st_foreach(st_table *table, int (*function)(st_data_t, st_data_t, st_data_t), st_data_t argument);
void st_free_table(st_table *table);
#define st_strcasecmp strcasecmp
#define st_strncasecmp strncasecmp

#endif
