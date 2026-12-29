#include <ruby.h>
#include <ruby/encoding.h>
#include <ruby/io.h>
#include <ruby/thread.h>
#include <ruby/thread_native.h>
#include <ruby/version.h>
#include <ruby/util.h>

static VALUE sets(VALUE self) {
  VALUE set = rb_set_new_capa(4);
  int first = rb_set_add(set, INT2FIX(1)), second = rb_set_add(set, INT2FIX(1)), found = rb_set_lookup(set, INT2FIX(1)), deleted = rb_set_delete(set, INT2FIX(2));
  return rb_ary_new_from_args(4, INT2FIX(first), INT2FIX(second), INT2FIX(found), INT2FIX(deleted));
}
static VALUE coerce(VALUE self, VALUE left, VALUE right) { return rb_num_coerce_bin(left, right, '+'); }
static VALUE relop(VALUE self, VALUE left, VALUE right) { return rb_num_coerce_relop(left, right, '<'); }
static VALUE frozen(VALUE self, VALUE object) { rb_frozen_error_raise(object, "no change of %"PRIsVALUE, object); }
static VALUE frozen2(VALUE self) { rb_error_frozen("thing"); }
static VALUE update(VALUE self, VALUE text) { rb_str_update(text, 1, 2, rb_str_new_cstr("--")); return text; }
static VALUE splat(VALUE self, VALUE values) { return rb_yield_splat_kw(values, 0); }
static VALUE names(VALUE self) { return rb_ary_new_from_args(3, INT2FIX(rb_is_const_id(rb_intern("Abc"))), INT2FIX(rb_is_const_id(rb_intern("abc"))), INT2FIX(ruby_digit36_to_number_table['z'])); }
static VALUE provide(VALUE self) { rb_provide("probe/made"); return rb_ary_new_from_args(2, INT2FIX(!!rb_provided("probe/made")), INT2FIX(!!rb_provided("probe/other"))); }
static VALUE quit(VALUE self) { rb_exit(3); return Qnil; }
static VALUE version(VALUE self) { return rb_ary_new_from_args(2, rb_str_new_cstr(ruby_version), INT2FIX(ruby_api_version[0])); }
static VALUE maybe(VALUE self, VALUE io) { return rb_ary_new_from_args(2, INT2NUM(rb_io_maybe_wait_writable(EAGAIN, io, Qnil)), rb_io_maybe_wait(ENOENT, io, INT2FIX(1), Qnil)); }

static VALUE descriptors(VALUE self, VALUE io) {
  int descriptor = rb_io_descriptor(io);
  rb_fdset_t set;
  struct timeval none = { 0, 100000 };
  rb_fd_init(&set);
  rb_fd_set(descriptor, &set);
  int found = rb_thread_fd_select(descriptor + 1, &set, NULL, NULL, &none);
  VALUE result = rb_ary_new_from_args(2, INT2NUM(found), INT2FIX(rb_fd_isset(descriptor, &set)));
  rb_fd_term(&set);
  return result;
}

static VALUE locks(VALUE self) {
  rb_nativethread_lock_t lock;
  rb_native_mutex_initialize(&lock);
  rb_native_mutex_lock(&lock);
  int taken = rb_native_mutex_trylock(&lock) != 0;
  rb_native_mutex_unlock(&lock);
  rb_native_mutex_destroy(&lock);
  return INT2FIX(taken);
}

/* Holds one object in a variable and one in a buffer while it makes many others */
static VALUE garbage(VALUE self, VALUE count) {
  VALUE holder, kept = rb_sprintf("kept %d", 1), *many = ALLOCV_N(VALUE, holder, 1000);
  for (int i = 0; i < 1000; i++) many[i] = rb_sprintf("%d", i);
  for (long i = 0; i < NUM2LONG(count); i++) rb_sprintf("garbage %ld", i);
  long sum = 0;
  for (int i = 0; i < 1000; i++) sum += NUM2LONG(rb_str_to_inum(many[i], 10, 1));
  ALLOCV_END(holder);
  return rb_ary_new_from_args(2, kept, LONG2NUM(sum));
}

void Init_probe(void) {
  VALUE probe = rb_define_module("Probe");
#define FUNCTION(name, count) rb_define_singleton_method(probe, #name, name, count)
  FUNCTION(sets, 0); FUNCTION(coerce, 2); FUNCTION(relop, 2); FUNCTION(frozen, 1); FUNCTION(frozen2, 0); FUNCTION(update, 1); FUNCTION(splat, 1); FUNCTION(names, 0); FUNCTION(provide, 0);
  FUNCTION(quit, 0); FUNCTION(version, 0); FUNCTION(maybe, 1); FUNCTION(descriptors, 1); FUNCTION(locks, 0); FUNCTION(garbage, 1);
}
