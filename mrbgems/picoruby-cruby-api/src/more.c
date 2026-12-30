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
VALUE (rb_uint2inum)(uintptr_t number) { return rb_ull2inum(number); }
long (rb_num2long)(VALUE value) { return (long)rb_num2ll(value); }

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

static long
within(VALUE value, long least, long most, const char *type)
{
  long number = rb_num2long(value);
  if (number < least || number > most) rb_raise(rb_eRangeError, "integer %ld too %s to convert to '%s'", number, number < least ? "small" : "big", type);
  return number;
}

unsigned short (rb_num2ushort)(VALUE value) { return (unsigned short)within(value, SHRT_MIN, USHRT_MAX, "unsigned short"); }

ID (rb_intern2)(const char *name, rb_len_t length) { return rb_intern3(name, length, rb_utf8_encoding()); }
ID (rb_sym2id)(VALUE symbol) { return RB_STATIC_SYM_P(symbol) ? RSHIFT((unsigned long)symbol, RUBY_SPECIAL_SHIFT) : rb_to_id(symbol); }
VALUE (rb_id2str)(ID id) { return rb_sym2str(ID2SYM(id)); }
VALUE (rb_to_symbol)(VALUE name) { return ID2SYM(rb_to_id(name)); }

VALUE (rb_define_class_id)(ID unused1, VALUE super) { return rb_class_new(super); }
VALUE (rb_define_class_id_under)(VALUE outer, ID name, VALUE super) { return (rb_define_class_under)(outer, rb_id2name(name), super); }
VALUE (rb_define_module_id_under)(VALUE outer, ID name) { return (rb_define_module_under)(outer, rb_id2name(name)); }
void (rb_attr)(VALUE klass, ID name, int read, int write, int unused1) { rb_define_attr(klass, rb_id2name(name), read, write); }
VALUE (rb_attr_get)(VALUE object, ID name) { return rb_ivar_get(object, name); }

VALUE (rb_funcallv_public)(VALUE receiver, ID name, int argc, const VALUE *argv) { return rb_funcallv(receiver, name, argc, argv); }

VALUE (rb_enumeratorize_with_size)(VALUE object, VALUE name, int argc, const VALUE *argv, rb_enumerator_size_func *unused1) { return rb_enumeratorize(object, name, argc, argv); }

VALUE (rb_str_new_static)(const char *bytes, rb_len_t length) { return (rb_str_new)(bytes, length); }
VALUE (rb_utf8_str_new_static)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_usascii_str_new)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_usascii_str_new_cstr)(const char *text) { return (rb_utf8_str_new_cstr)(text); }
VALUE (rb_usascii_str_new_static)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_enc_str_new_static)(const char *bytes, rb_len_t length, rb_encoding *encoding) { return (rb_enc_str_new)(bytes, length, encoding); }
VALUE (rb_filesystem_str_new)(const char *bytes, rb_len_t length) { return (rb_utf8_str_new)(bytes, length); }
VALUE (rb_enc_interned_str_cstr)(const char *text, rb_encoding *encoding) { return rb_enc_interned_str(text, (long)strlen(text), encoding); }
VALUE (rb_str_to_interned_str)(VALUE string) { return rb_str_new_frozen(string); }
VALUE (rb_str_append)(VALUE string, VALUE other) { StringValue(other); return rb_str_concat(string, other); }
VALUE (rb_str_locktmp)(VALUE string) { return string; }
VALUE (rb_str_unlocktmp)(VALUE string) { return string; }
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

void (rb_must_asciicompat)(VALUE string) { if (rb_enc_get(string)->min_enc_len != 1) rb_raise(rb_eEncCompatError, "ASCII incompatible encoding: %s", rb_enc_get(string)->name); }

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

VALUE
(rb_get_path)(VALUE object)
{
  VALUE path = rb_check_funcall(object, rb_intern("to_path"), 0, NULL);
  if (path == Qundef) path = object;
  StringValueCStr(path);
  return rb_str_new_frozen(path);
}

VALUE (rb_ary_hidden_new)(rb_len_t capacity) { return rb_ary_new_capa(capacity); }
VALUE (rb_ary_freeze)(VALUE array) { return rb_obj_freeze(array); }
VALUE (rb_hash_new_capa)(rb_len_t unused1) { return rb_hash_new(); }

void
(rb_hash_bulk_insert)(long count, const VALUE *values, VALUE hash)
{
  for (long i = 0; i + 1 < count; i += 2) rb_hash_aset(hash, values[i], values[i + 1]);
}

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

void (rb_gc_mark_movable)(VALUE object) { rb_gc_mark(object); }
void (rb_gc_register_address)(VALUE *address) { rb_global_variable(address); }
static size_t product(size_t count, size_t size) { size_t total; if (__builtin_mul_overflow(count, size, &total)) ruby_malloc_size_overflow(count, size); return total; }
void *(ruby_xmalloc2)(size_t count, size_t size) { return ruby_xmalloc(product(count, size)); }
void *(ruby_xrealloc2)(void *pointer, size_t count, size_t size) { return ruby_xrealloc(pointer, product(count, size)); }
void *(ruby_xrealloc2_sized)(void *pointer, size_t count, size_t size, size_t unused1) { return ruby_xrealloc2(pointer, count, size); }
void (ruby_xfree_sized)(void *pointer, size_t unused1) { ruby_xfree(pointer); }

VALUE (rb_obj_hide)(VALUE object) { return object; }
VALUE (rb_obj_reveal)(VALUE object, VALUE unused1) { return object; }
VALUE (rb_obj_freeze)(VALUE object) { return rb_str_freeze(object); }
void (rb_obj_freeze_inline)(VALUE object) { rb_obj_freeze(object); }
VALUE (rb_obj_frozen_p)(VALUE object) { return OBJ_FROZEN(object) ? Qtrue : Qfalse; }

int *(rb_errno_ptr)(void) { return &errno; }

VALUE (rb_io_taint_check)(VALUE io) { rb_check_frozen(io); return io; }
static char *bytes_of(VALUE string) { return RSTR_PTR(mrb_str_ptr(mrb_obj_value((void *)string))); }
static size_t size_of(VALUE string) { return RSTR_LEN(mrb_str_ptr(mrb_obj_value((void *)string))); }

VALUE (rb_io_addstr)(VALUE io, VALUE text) { rb_io_write(io, text); return io; }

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
void (rb_io_set_nonblock)(rb_io_t *file) { int flags = fcntl(file->fd, F_GETFL); if (flags != -1 && !(flags & O_NONBLOCK)) fcntl(file->fd, F_SETFL, flags | O_NONBLOCK); }
#pragma GCC diagnostic pop

void (rb_thread_check_ints)(void) { }
bool (rb_thread_lock_native_thread)(void) { return false; }

struct rb_ractor_local_key_struct {
  const struct rb_ractor_local_storage_type *type;
  VALUE value;
  void *pointer;
  bool set;
};

void (rb_ext_ractor_safe)(bool safe) { }
VALUE (rb_ractor_make_shareable)(VALUE object) { return rb_obj_freeze(object); }
rb_ractor_local_key_t (rb_ractor_local_storage_ptr_newkey)(const struct rb_ractor_local_storage_type *type) { rb_ractor_local_key_t key = ruby_xcalloc(1, sizeof(*key)); key->type = type; key->value = Qnil; return key; }
rb_ractor_local_key_t (rb_ractor_local_storage_value_newkey)(void) { rb_ractor_local_key_t key = rb_ractor_local_storage_ptr_newkey(NULL); rb_gc_register_address(&key->value); return key; }
VALUE (rb_ractor_local_storage_value)(rb_ractor_local_key_t key) { return key->value; }
void (rb_ractor_local_storage_value_set)(rb_ractor_local_key_t key, VALUE value) { key->value = value; key->set = true; }
void *(rb_ractor_local_storage_ptr)(rb_ractor_local_key_t key) { return key->pointer; }
void (rb_ractor_local_storage_ptr_set)(rb_ractor_local_key_t key, void *pointer) { key->pointer = pointer; }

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

#define FD_BYTES(count) (((size_t)(count) + NFDBITS - 1) / NFDBITS * sizeof(fd_mask))

typedef struct {
  int count, result, error;
  fd_set *read, *write, *except;
  struct timeval *timeout;
} select_t;

typedef struct {
  size_t count, size, nails;
  bool least_word_first, least_byte_first;
} words_t;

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

typedef struct {
  void (*function)(VALUE);
  VALUE data;
} end_proc_t;

VALUE (rb_define_module_id)(ID name) { return rb_module_new(); }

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

int
(rb_integer_pack)(VALUE integer, void *buffer, size_t count, size_t size, size_t nails, int flags)
{
  if (count != 1 || size != sizeof(uint64_t) || nails != 0 || flags != (INTEGER_PACK_NATIVE_BYTE_ORDER | INTEGER_PACK_2COMP)) {
    rb_raise(rb_eNotImpError, "rb_integer_pack of PicoRuby writes one word of 64 bits in two's complement only");
  }
  uint64_t word = NUM2ULL(rb_funcall(integer, '&', 1, ULL2NUM(UINT64_MAX)));
  memcpy(buffer, &word, size);
  bool negative = RTEST(rb_funcall(integer, '<', 1, INT2FIX(0)));
  bool fits = rb_funcall(integer, rb_intern(">>"), 1, INT2FIX(64)) == INT2FIX(negative ? -1 : 0);
  return !negative && fits && word == 0 ? 0 : (negative ? -1 : 1) * (fits ? 1 : 2);
}
