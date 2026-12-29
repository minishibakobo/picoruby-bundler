#include <ruby.h>
#include <ruby/encoding.h>
#include <ruby/io.h>
#include <ruby/thread.h>
#include <ruby/thread_native.h>
#include <ruby/version.h>
#include <ruby/util.h>
#include <ruby/debug.h>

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

static VALUE garbage(VALUE self, VALUE count) {
  VALUE holder, kept = rb_sprintf("kept %d", 1), *many = ALLOCV_N(VALUE, holder, 1000);
  for (int i = 0; i < 1000; i++) many[i] = rb_sprintf("%d", i);
  for (long i = 0; i < NUM2LONG(count); i++) rb_sprintf("garbage %ld", i);
  long sum = 0;
  for (int i = 0; i < 1000; i++) sum += NUM2LONG(rb_str_to_inum(many[i], 10, 1));
  ALLOCV_END(holder);
  return rb_ary_new_from_args(2, kept, LONG2NUM(sum));
}

static VALUE pack(VALUE self, VALUE integer, VALUE count, VALUE size, VALUE nails, VALUE flags) {
  VALUE words = rb_str_new(NULL, NUM2LONG(count) * NUM2LONG(size));
  int sign = rb_integer_pack(integer, RSTRING_PTR(words), NUM2SIZET(count), NUM2SIZET(size), NUM2SIZET(nails), NUM2INT(flags));
  return rb_ary_new_from_args(2, INT2FIX(sign), words);
}
static VALUE unpack(VALUE self, VALUE words, VALUE size, VALUE nails, VALUE flags) {
  return rb_integer_unpack(RSTRING_PTR(words), RSTRING_LEN(words) / NUM2LONG(size), NUM2SIZET(size), NUM2SIZET(nails), NUM2INT(flags));
}

static VALUE nest_body(VALUE list, VALUE depth, int again) {
  if (again) return ID2SYM(rb_intern("again"));
  if (NIL_P(rb_ary_entry(list, 0))) rb_raise(rb_eRuntimeError, "nothing inside");
  return rb_ary_new_from_args(2, depth, rb_funcall(rb_path2class("Probe"), rb_intern("nest"), 2, rb_ary_entry(list, 0), rb_funcall(depth, '+', 1, INT2FIX(1))));
}
static VALUE nest(VALUE self, VALUE list, VALUE depth) { return rb_exec_recursive(nest_body, list, depth); }
static VALUE pair_body(VALUE left, VALUE right, int again) {
  if (again) return Qtrue;
  return rb_funcall(rb_path2class("Probe"), rb_intern("pair"), 2, rb_ary_entry(left, 0), rb_ary_entry(right, 0));
}
static VALUE pair(VALUE self, VALUE left, VALUE right) { return rb_exec_recursive_paired(pair_body, left, right, right); }

static VALUE memory(VALUE size) { return (VALUE)xcalloc(1, NUM2SIZET(size)); }
static VALUE nothing(VALUE unused) { return Qnil; }
static VALUE no_rescue(VALUE unused, VALUE error) { return Qnil; }
static VALUE pointers(VALUE self) {
  int tag = 1;
  VALUE protected = rb_protect(memory, INT2FIX(64), &tag), ensured = rb_ensure(memory, INT2FIX(64), nothing, Qnil), rescued = rb_rescue(memory, INT2FIX(64), no_rescue, Qnil);
  VALUE result = rb_ary_new_from_args(4, INT2FIX(tag), INT2FIX(protected != 0), INT2FIX(ensured != 0), INT2FIX(rescued != 0));
  xfree((void *)protected);
  xfree((void *)ensured);
  xfree((void *)rescued);
  return result;
}
static VALUE text_of(VALUE number) { return rb_sprintf("text %ld", NUM2LONG(number)); }
static VALUE survivors(VALUE self, VALUE count) {
  int tag;
  VALUE text = rb_protect(text_of, INT2FIX(1), &tag), number = rb_ensure(rb_Integer, rb_str_new_cstr("123456789012345678901234567890"), nothing, Qnil);
  for (long i = 0; i < NUM2LONG(count); i++) rb_sprintf("garbage %ld", i);
  rb_gc_start();
  return rb_ary_new_from_args(2, text, number);
}

typedef struct { VALUE text; } holder_t;
static void holder_mark(void *data) { rb_gc_mark(((holder_t *)data)->text); }
static const rb_data_type_t holder_type = { "holder", { holder_mark, RUBY_DEFAULT_FREE, NULL }, 0, 0, RUBY_TYPED_FREE_IMMEDIATELY };
static VALUE holder_new(int argc, VALUE *argv, VALUE klass) { return rb_class_new_instance(argc, argv, klass); }
static VALUE keyed_new(int argc, VALUE *argv, VALUE klass) { return rb_class_new_instance_pass_kw(argc, argv, klass); }
static VALUE holder_allocate(VALUE klass) { return TypedData_Wrap_Struct(klass, &holder_type, 0); }
static VALUE holder_initialize(VALUE self, VALUE text) {
  holder_t *holder = rb_check_typeddata(self, &holder_type);
  if (!holder) DATA_PTR(self) = holder = ALLOC(holder_t);
  holder->text = Qnil;
  rb_call_super(0, 0);
  holder->text = rb_str_dup(text);
  return self;
}
static VALUE define_later(VALUE self) { return rb_define_module("ProbeLater"); }
static VALUE holder_text(VALUE self) { return ((holder_t *)rb_check_typeddata(self, &holder_type))->text; }
static VALUE fill(VALUE data) { *(VALUE *)data = rb_sprintf("filled %d", 1); return Qnil; }
static VALUE fill_and_fail(VALUE data) { ((holder_t *)data)->text = rb_sprintf("failed %d", 1); rb_raise(rb_eRuntimeError, "after"); }
static VALUE holder_fill(VALUE self, VALUE count) {
  holder_t *holder = rb_check_typeddata(self, &holder_type);
  int tag;
  VALUE filled, failed;
  rb_protect(fill, (VALUE)&holder->text, &tag);
  for (long i = 0; i < NUM2LONG(count); i++) rb_sprintf("garbage %ld", i);
  rb_gc_start();
  filled = rb_str_dup(holder->text);
  rb_protect(fill_and_fail, (VALUE)holder, &tag);
  rb_set_errinfo(Qnil);
  for (long i = 0; i < NUM2LONG(count); i++) rb_sprintf("garbage %ld", i);
  rb_gc_start();
  failed = rb_str_dup(holder->text);
  return rb_ary_new_from_args(2, filled, failed);
}
static void at_end(VALUE text) { printf("end %s\n", StringValueCStr(text)); fflush(stdout); }
static VALUE ends(VALUE self) {
  rb_set_end_proc(at_end, rb_str_new_cstr("first"));
  rb_set_end_proc(at_end, rb_str_new_cstr("second"));
  return rb_funcall(rb_define_module_id(rb_intern("Unused")), rb_intern("name"), 0);
}

static VALUE lacking(VALUE self) { VALUE frame; int line; return INT2NUM(rb_profile_frames(0, 1, &frame, &line)); }

void Init_plus(VALUE probe);

void Init_probe(void) {
  VALUE probe = rb_define_module("Probe");
#define FUNCTION(name, count) rb_define_singleton_method(probe, #name, name, count)
  FUNCTION(sets, 0); FUNCTION(coerce, 2); FUNCTION(relop, 2); FUNCTION(frozen, 1); FUNCTION(frozen2, 0); FUNCTION(update, 1); FUNCTION(splat, 1); FUNCTION(names, 0); FUNCTION(provide, 0);
  FUNCTION(quit, 0); FUNCTION(version, 0); FUNCTION(maybe, 1); FUNCTION(descriptors, 1); FUNCTION(locks, 0); FUNCTION(garbage, 1);
  FUNCTION(pack, 5); FUNCTION(unpack, 4); FUNCTION(nest, 2); FUNCTION(pair, 2); FUNCTION(pointers, 0); FUNCTION(survivors, 1); FUNCTION(ends, 0); FUNCTION(lacking, 0);
  FUNCTION(define_later, 0);
  VALUE holder = rb_define_class_under(probe, "Holder", rb_cObject);
  rb_define_alloc_func(holder, holder_allocate);
  rb_define_singleton_method(holder, "new", holder_new, -1);
  rb_define_singleton_method(rb_define_class_under(probe, "Keyed", rb_cObject), "new", keyed_new, -1);
  rb_define_method(holder, "initialize", holder_initialize, 1);
  rb_define_method(holder, "text", holder_text, 0);
  rb_define_method(holder, "fill", holder_fill, 1);
  VALUE sink = rb_define_class_under(probe, "Sink", rb_cObject);
  rb_define_method(sink, "<<", rb_io_addstr, 1);
  rb_define_method(sink, "print", rb_io_print, -1);
  rb_define_method(sink, "puts", rb_io_puts, -1);
  rb_define_method(sink, "printf", rb_io_printf, -1);
  Init_plus(probe);
}
