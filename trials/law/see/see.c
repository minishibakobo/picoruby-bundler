#define _GNU_SOURCE
#include <ruby.h>
#include <dlfcn.h>
#include <signal.h>
#include <sys/resource.h>
/* See.call(address, words, outs) -> [word returned, words written to each place]; nothing of CRuby is named but its public API */
struct ask { unsigned long (*body)(unsigned long, unsigned long, unsigned long, unsigned long, unsigned long, unsigned long); unsigned long word[6]; unsigned long told; };
static VALUE go(VALUE v) { struct ask *a = (struct ask *)v; a->told = a->body(a->word[0], a->word[1], a->word[2], a->word[3], a->word[4], a->word[5]); return Qnil; }
static VALUE call(VALUE self, VALUE place, VALUE words, VALUE outs) {
  struct ask a = {0}; unsigned long room[6][8]; int i, j, state = 0; VALUE told = rb_ary_new();
  a.body = (void *)NUM2ULONG(place);
  for (i = 0; i < 6; i++) { for (j = 0; j < 8; j++) room[i][j] = 0xa5a5a5a5a5a5a5a5UL; a.word[i] = i < RARRAY_LEN(words) ? NUM2ULONG(rb_ary_entry(words, i)) : 0; if (i < RARRAY_LEN(outs) && RTEST(rb_ary_entry(outs, i))) a.word[i] = (unsigned long)room[i]; }
  rb_protect(go, (VALUE)&a, &state);
  if (state) { VALUE e = rb_errinfo(); rb_set_errinfo(Qnil); return rb_obj_class(e); }
  rb_ary_push(told, ULONG2NUM(a.told));
  for (i = 0; i < 6; i++) if (i < RARRAY_LEN(outs) && RTEST(rb_ary_entry(outs, i))) rb_ary_push(told, room[i][0] == 0xa5a5a5a5a5a5a5a5UL ? Qnil : ULONG2NUM(room[i][0]));
  return told;
}
static VALUE word(VALUE self, VALUE v) { return ULONG2NUM((unsigned long)v); }
static VALUE value(VALUE self, VALUE w) { unsigned long n = NUM2ULONG(w); if (n == (unsigned long)Qundef) return ID2SYM(rb_intern("undef!")); return (VALUE)n; }
static VALUE id(VALUE self, VALUE s) { return ULONG2NUM((unsigned long)rb_sym2id(s)); }
static VALUE at(VALUE self, VALUE name) { return ULONG2NUM((unsigned long)dlsym(RTLD_DEFAULT, StringValueCStr(name))); }
static VALUE quiet(VALUE self) { struct rlimit none = {0, 0}; setrlimit(RLIMIT_CORE, &none); signal(SIGSEGV, SIG_DFL); signal(SIGBUS, SIG_DFL); signal(SIGABRT, SIG_DFL); signal(SIGILL, SIG_DFL); return Qnil; }
void Init_see(void) { VALUE m = rb_define_module("See"); rb_define_singleton_method(m, "call", call, 3); rb_define_singleton_method(m, "word", word, 1); rb_define_singleton_method(m, "value", value, 1); rb_define_singleton_method(m, "id", id, 1); rb_define_singleton_method(m, "quiet", quiet, 0); rb_define_singleton_method(m, "at", at, 1); }
