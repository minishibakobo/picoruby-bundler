#ifndef PICORUBY_HERB_NATIVE_RUBY_H
#define PICORUBY_HERB_NATIVE_RUBY_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uintptr_t VALUE;
typedef uint32_t ID;
typedef struct herb_native_encoding rb_encoding;

#define Qfalse ((VALUE)0)
#define Qnil ((VALUE)0x04)
#define Qtrue ((VALUE)0x14)
#define NIL_P(value) ((value) == Qnil)
#define RTEST(value) (((value) & ~Qnil) != 0)

#define T_STRING 0x05
#define T_ARRAY 0x07
#define RB_PASS_KEYWORDS 1
#define PRIsVALUE "\x01"

#define rb_cObject (herb_native_object_class())
#define rb_mKernel (herb_native_class("Kernel"))
#define rb_eArgError (herb_native_class("ArgumentError"))
#define rb_eTypeError (herb_native_class("TypeError"))
#define rb_eNoMemError (herb_native_class("NoMemoryError"))

VALUE herb_native_object_class(void);
VALUE herb_native_class(const char *name);
VALUE herb_native_integer(long long number);
long long herb_native_long(VALUE value);

ID rb_intern(const char *name);
VALUE ID2SYM(ID id);

#define UINT2NUM(number) herb_native_integer((long long)(number))
#define ULONG2NUM(number) herb_native_integer((long long)(number))
#define SIZET2NUM(number) herb_native_integer((long long)(number))
#define NUM2UINT(value) ((unsigned int)herb_native_long(value))
VALUE DBL2NUM(double number);
double NUM2DBL(VALUE value);

bool RB_TYPE_P(VALUE value, int type);
void Check_Type(VALUE value, int type);
char *herb_native_string_pointer(VALUE string);
long herb_native_string_length(VALUE string);
long herb_native_array_length(VALUE array);
#ifndef MRUBY_H
#define RSTRING_PTR(string) herb_native_string_pointer(string)
#define RSTRING_LEN(string) herb_native_string_length(string)
#define RARRAY_LEN(array) herb_native_array_length(array)
#endif

VALUE rb_define_module(const char *name);
VALUE rb_define_module_under(VALUE outer, const char *name);
VALUE rb_define_class_under(VALUE outer, const char *name, VALUE super);
void herb_native_define_singleton_method(VALUE object, const char *name, void (*function)(void), int argc);
#define rb_define_singleton_method(object, name, function, argc) herb_native_define_singleton_method(object, name, (void (*)(void))(function), argc)
VALUE rb_const_get(VALUE module, ID name);
void rb_gc_register_mark_object(VALUE object);

VALUE rb_obj_alloc(VALUE klass);
VALUE rb_obj_class(VALUE object);
VALUE rb_class_new_instance(int argc, const VALUE *argv, VALUE klass);
VALUE rb_class_new_instance_kw(int argc, const VALUE *argv, VALUE klass, int keywords);
VALUE rb_ivar_set(VALUE object, ID name, VALUE value);
VALUE rb_funcall(VALUE receiver, ID name, int argc, ...);

VALUE rb_str_new(const char *bytes, long length);
VALUE rb_utf8_str_new(const char *bytes, long length);
VALUE rb_utf8_str_new_cstr(const char *text);
VALUE rb_str_freeze(VALUE string);
#define OBJ_FREEZE(object) rb_str_freeze(object)
VALUE rb_sprintf(const char *format, ...);
rb_encoding *rb_utf8_encoding(void);
rb_encoding *rb_ascii8bit_encoding(void);
VALUE rb_enc_associate(VALUE string, rb_encoding *encoding);
VALUE rb_enc_interned_str(const char *bytes, long length, rb_encoding *encoding);

VALUE rb_ary_new(void);
VALUE rb_ary_new_capa(long capacity);
VALUE rb_ary_push(VALUE array, VALUE value);
VALUE rb_ary_entry(VALUE array, long index);

VALUE rb_hash_new(void);
VALUE rb_hash_aset(VALUE hash, VALUE key, VALUE value);
VALUE rb_hash_lookup(VALUE hash, VALUE key);
VALUE rb_hash_lookup2(VALUE hash, VALUE key, VALUE fallback);

int rb_scan_args(int argc, const VALUE *argv, const char *format, ...);
__attribute__((noreturn)) void rb_raise(VALUE klass, const char *format, ...);
VALUE rb_ensure(VALUE (*body)(VALUE), VALUE body_argument, VALUE (*cleanup)(VALUE), VALUE cleanup_argument);
void *rb_thread_call_without_gvl(void *(*function)(void *), void *argument, void (*unblock)(void *), void *unblock_argument);

#endif
