#include "cruby.h"

extern MRC_THREAD_LOCAL mrb_state *global_mrb;

#define ENCODINGS_MAX 256
#define BYTES(text) ((const unsigned char *)(text))

static rb_encoding *encodings[ENCODINGS_MAX];
static int encodings_length;

static int
utf8_length(const OnigUChar *start, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  ptrdiff_t left = end - start;
  if (left < 1) return ONIGENC_CONSTRUCT_MBCLEN_NEEDMORE(1);
  unsigned char lead = start[0];
  if (lead < 0x80) return ONIGENC_CONSTRUCT_MBCLEN_CHARFOUND(1);
  if (lead < 0xc2 || lead > 0xf4) return ONIGENC_CONSTRUCT_MBCLEN_INVALID();
  int length = lead < 0xe0 ? 2 : lead < 0xf0 ? 3 : 4;
  if (left > 1) {
    unsigned char least = lead == 0xe0 ? 0xa0 : lead == 0xf0 ? 0x90 : 0x80;
    unsigned char most = lead == 0xed ? 0x9f : lead == 0xf4 ? 0x8f : 0xbf;
    if (start[1] < least || start[1] > most) return ONIGENC_CONSTRUCT_MBCLEN_INVALID();
  }
  for (int i = 2; i < length && i < left; i++) {
    if ((start[i] & 0xc0) != 0x80) return ONIGENC_CONSTRUCT_MBCLEN_INVALID();
  }
  return left < length ? ONIGENC_CONSTRUCT_MBCLEN_NEEDMORE(length - (int)left) : ONIGENC_CONSTRUCT_MBCLEN_CHARFOUND(length);
}

static OnigCodePoint
utf8_code(const OnigUChar *start, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  int length = utf8_length(start, end, encoding);
  if (!ONIGENC_MBCLEN_CHARFOUND_P(length) || length == 1) return start[0];
  OnigCodePoint code = start[0] & (0x7f >> length);
  for (int i = 1; i < length; i++) code = code << 6 | (start[i] & 0x3f);
  return code;
}

static int
utf8_code_length(OnigCodePoint code, const struct OnigEncodingTypeST *encoding)
{
  if (code > 0x10ffff) return ONIGERR_TOO_BIG_WIDE_CHAR_VALUE;
  return code < 0x80 ? 1 : code < 0x800 ? 2 : code < 0x10000 ? 3 : 4;
}

static int
utf8_put(OnigCodePoint code, OnigUChar *buffer, const struct OnigEncodingTypeST *encoding)
{
  int length = utf8_code_length(code, encoding);
  if (length < 2) {
    if (length == 1) buffer[0] = (OnigUChar)code;
    return length;
  }
  for (int i = length - 1; i > 0; i--, code >>= 6) buffer[i] = 0x80 | (code & 0x3f);
  buffer[0] = (OnigUChar)(0xf00 >> length | code);
  return length;
}

static OnigUChar *
utf8_head(const OnigUChar *start, const OnigUChar *position, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  while (position > start && position < end && (*position & 0xc0) == 0x80) position--;
  return (OnigUChar *)position;
}

static int
byte_length(const OnigUChar *start, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  return start < end ? ONIGENC_CONSTRUCT_MBCLEN_CHARFOUND(1) : ONIGENC_CONSTRUCT_MBCLEN_NEEDMORE(1);
}

static int
ascii_length(const OnigUChar *start, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  return start < end && *start & 0x80 ? ONIGENC_CONSTRUCT_MBCLEN_INVALID() : byte_length(start, end, encoding);
}

static OnigCodePoint
byte_code(const OnigUChar *start, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  return *start;
}

static int
byte_code_length(OnigCodePoint code, const struct OnigEncodingTypeST *encoding)
{
  return code < 0x100 ? 1 : ONIGERR_TOO_BIG_WIDE_CHAR_VALUE;
}

static int
byte_put(OnigCodePoint code, OnigUChar *buffer, const struct OnigEncodingTypeST *encoding)
{
  *buffer = (OnigUChar)code;
  return 1;
}

static OnigUChar *
byte_head(const OnigUChar *start, const OnigUChar *position, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  return (OnigUChar *)position;
}

static int
newline(const OnigUChar *start, const OnigUChar *end, const struct OnigEncodingTypeST *encoding)
{
  return start < end && *start == '\n';
}

static int
ctype(OnigCodePoint code, OnigCtype type, const struct OnigEncodingTypeST *encoding)
{
  if (code > 127) return 0;
  switch (type) {
    case ONIGENC_CTYPE_NEWLINE: return code == '\n';
    case ONIGENC_CTYPE_ALPHA: return rb_isalpha((int)code);
    case ONIGENC_CTYPE_BLANK: return rb_isblank((int)code);
    case ONIGENC_CTYPE_CNTRL: return rb_iscntrl((int)code);
    case ONIGENC_CTYPE_DIGIT: return rb_isdigit((int)code);
    case ONIGENC_CTYPE_GRAPH: return rb_isgraph((int)code);
    case ONIGENC_CTYPE_LOWER: return rb_islower((int)code);
    case ONIGENC_CTYPE_PRINT: return rb_isprint((int)code);
    case ONIGENC_CTYPE_PUNCT: return rb_ispunct((int)code);
    case ONIGENC_CTYPE_SPACE: return rb_isspace((int)code);
    case ONIGENC_CTYPE_UPPER: return rb_isupper((int)code);
    case ONIGENC_CTYPE_XDIGIT: return rb_isxdigit((int)code);
    case ONIGENC_CTYPE_WORD: return rb_isalnum((int)code) || code == '_';
    case ONIGENC_CTYPE_ALNUM: return rb_isalnum((int)code);
    case ONIGENC_CTYPE_ASCII: return 1;
    default: return 0;
  }
}

#define ENCODING(label, index, most, prefix, length) \
  { .precise_mbc_enc_len = length, .name = label, .max_enc_len = most, .min_enc_len = 1, .is_mbc_newline = newline, .mbc_to_code = prefix##_code, \
    .code_to_mbclen = prefix##_code_length, .code_to_mbc = prefix##_put, .is_code_ctype = ctype, .left_adjust_char_head = prefix##_head, .ruby_encoding_index = index }

static const OnigEncodingType binary = ENCODING("ASCII-8BIT", 0, 1, byte, byte_length);
static const OnigEncodingType utf8 = ENCODING("UTF-8", 1, 4, utf8, utf8_length);
static const OnigEncodingType ascii = ENCODING("US-ASCII", 2, 1, byte, ascii_length);

rb_encoding *rb_ascii8bit_encoding(void) { return &binary; }
rb_encoding *rb_utf8_encoding(void) { return &utf8; }
rb_encoding *rb_usascii_encoding(void) { return &ascii; }
int (rb_ascii8bit_encindex)(void) { return 0; }
int (rb_utf8_encindex)(void) { return 1; }
int (rb_usascii_encindex)(void) { return 2; }

static int
encoding_named(VALUE name)
{
  const char *text = StringValueCStr(name);
  if (!encodings_length) {
    encodings[encodings_length++] = &binary;
    encodings[encodings_length++] = &utf8;
    encodings[encodings_length++] = &ascii;
  }
  if (strcmp(text, "BINARY") == 0) return 0;
  for (int i = 0; i < encodings_length; i++) {
    if (strcmp(encodings[i]->name, text) == 0) return i;
  }
  if (encodings_length == ENCODINGS_MAX) rb_raise(rb_eEncodingError, "too many encodings");
  OnigEncodingType *added = ruby_xmalloc(sizeof(OnigEncodingType));
  *added = binary;
  added->name = ruby_strdup(text);
  added->max_enc_len = 4;
  added->min_enc_len = strncmp(text, "UTF-16", 6) == 0 ? 2 : strncmp(text, "UTF-32", 6) == 0 ? 4 : 1;
  added->ruby_encoding_index = encodings_length;
  encodings[encodings_length] = added;
  return encodings_length++;
}

static VALUE
helper(const char *name, VALUE argument)
{
  return rb_funcall(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern(name), 1, argument);
}

int
rb_enc_find_index(const char *name)
{
  if (strcasecmp(name, "UTF-8") == 0) return 1;
  if (strcasecmp(name, "ASCII-8BIT") == 0 || strcasecmp(name, "BINARY") == 0) return 0;
  if (strcasecmp(name, "US-ASCII") == 0) return 2;
  VALUE found = helper("encoding_name", rb_utf8_str_new_cstr(name));
  return NIL_P(found) ? -1 : encoding_named(found);
}

rb_encoding *
rb_enc_from_index(int index)
{
  if (index < 0 || index >= ENCODINGS_MAX) return NULL;
  return index == 0 ? &binary : index == 1 ? &utf8 : index == 2 ? &ascii : encodings[index];
}

rb_encoding *rb_enc_find(const char *name) { return rb_enc_from_index(rb_enc_find_index(name)); }
int rb_enc_to_index(rb_encoding *encoding) { return encoding ? encoding->ruby_encoding_index : 0; }

rb_encoding *
rb_find_encoding(VALUE encoding)
{
  int index = rb_enc_get_index(encoding);
  if (index >= 0 && !RB_TYPE_P(encoding, T_STRING)) return rb_enc_from_index(index);
  return rb_enc_find(StringValueCStr(encoding));
}

rb_encoding *
rb_to_encoding(VALUE encoding)
{
  rb_encoding *found = rb_find_encoding(encoding);
  if (!found) rb_raise(rb_eArgError, "unknown encoding name - %"PRIsVALUE, encoding);
  return found;
}

int rb_to_encoding_index(VALUE encoding) { return rb_enc_to_index(rb_find_encoding(encoding)); }

int
rb_enc_get_index(VALUE object)
{
  if (RB_SPECIAL_CONST_P(object)) return RB_SYMBOL_P(object) ? (RTEST(helper("ascii_only", object)) ? 2 : 1) : -1;
  mrb_value value = mrb_obj_value((void *)object);
  if (mrb_string_p(value) && !RSTR_BINARY_P(mrb_str_ptr(value))) {
    if (mrb_basic_ptr(value)->c == global_mrb->string_class) return 1;
    return strcmp(rb_obj_classname(object), "Encoding::Name") == 0 ? encoding_named(rb_str_new_frozen(object)) : 1;
  }
  if (mrb_string_p(value)) {
    VALUE name = rb_iv_get(object, "__encoding_name");
    return NIL_P(name) ? 0 : encoding_named(rb_obj_as_string(name));
  }
  VALUE name = helper("encoding_of", object);
  return NIL_P(name) ? -1 : encoding_named(name);
}

rb_encoding *rb_enc_get(VALUE object) { return rb_enc_from_index(rb_enc_get_index(object)); }

VALUE
rb_enc_from_encoding(rb_encoding *encoding)
{
  return encoding ? rb_funcall(rb_cEncoding, rb_intern("find"), 1, rb_utf8_str_new_cstr(encoding->name)) : Qnil;
}

VALUE rb_obj_encoding(VALUE object) { return rb_enc_from_encoding(rb_enc_get(object)); }

/* A String of PicoRuby in US-ASCII is one in UTF-8: the bytes and what the methods answer are the same. */
VALUE
rb_enc_associate_index(VALUE string, int index)
{
  if (index == 2) index = 1;
  if (rb_enc_get_index(string) == index) return string;
  return rb_funcall(string, rb_intern("force_encoding"), 1, rb_utf8_str_new_cstr(rb_enc_from_index(index)->name));
}

VALUE rb_enc_associate(VALUE string, rb_encoding *encoding) { return rb_enc_associate_index(string, rb_enc_to_index(encoding)); }
void rb_enc_set_index(VALUE string, int index) { rb_enc_associate_index(string, index); }
void rb_enc_copy(VALUE to, VALUE from) { rb_enc_associate_index(to, rb_enc_get_index(from)); }
int rb_enc_capable(VALUE object) { return !RB_SPECIAL_CONST_P(object) && (RB_TYPE_P(object, T_STRING) || RB_TYPE_P(object, T_REGEXP) || RB_TYPE_P(object, T_FILE)); }

int
rb_enc_dummy_p(rb_encoding *encoding)
{
  return rb_enc_to_index(encoding) > 2 && RTEST(rb_funcall(rb_enc_from_encoding(encoding), rb_intern("dummy?"), 0));
}

int rb_enc_unicode_p(rb_encoding *encoding) { return strncmp(encoding->name, "UTF", 3) == 0; }

rb_encoding *
rb_enc_compatible(VALUE left, VALUE right)
{
  VALUE encoding = rb_funcall(rb_cEncoding, rb_intern("compatible?"), 2, left, right);
  return NIL_P(encoding) ? NULL : rb_to_encoding(encoding);
}

rb_encoding *
rb_enc_check(VALUE left, VALUE right)
{
  rb_encoding *encoding = rb_enc_compatible(left, right);
  if (!encoding) rb_raise(rb_eEncCompatError, "incompatible character encodings: %s and %s", rb_enc_get(left)->name, rb_enc_get(right)->name);
  return encoding;
}

rb_encoding *rb_default_external_encoding(void) { return rb_to_encoding(rb_enc_default_external()); }
rb_encoding *rb_locale_encoding(void) { return &utf8; }
rb_encoding *rb_filesystem_encoding(void) { return &utf8; }
int rb_locale_encindex(void) { return 1; }
int rb_filesystem_encindex(void) { return 1; }

rb_encoding *
rb_default_internal_encoding(void)
{
  VALUE encoding = rb_enc_default_internal();
  return NIL_P(encoding) ? NULL : rb_to_encoding(encoding);
}

int
rb_enc_precise_mbclen(const char *start, const char *end, rb_encoding *encoding)
{
  return end <= start ? ONIGENC_CONSTRUCT_MBCLEN_NEEDMORE(1) : encoding->precise_mbc_enc_len(BYTES(start), BYTES(end), encoding);
}

int
rb_enc_mbclen(const char *start, const char *end, rb_encoding *encoding)
{
  int length = rb_enc_precise_mbclen(start, end, encoding);
  if (MBCLEN_CHARFOUND_P(length) && MBCLEN_CHARFOUND_LEN(length) <= end - start) return MBCLEN_CHARFOUND_LEN(length);
  return encoding->min_enc_len <= end - start ? encoding->min_enc_len : (int)(end - start);
}

int rb_enc_fast_mbclen(const char *start, const char *end, rb_encoding *encoding) { return rb_enc_mbclen(start, end, encoding); }

unsigned int
rb_enc_codepoint_len(const char *start, const char *end, int *length, rb_encoding *encoding)
{
  if (end <= start) rb_raise(rb_eArgError, "empty string");
  int found = rb_enc_precise_mbclen(start, end, encoding);
  if (!MBCLEN_CHARFOUND_P(found)) rb_raise(rb_eArgError, "invalid byte sequence in %s", encoding->name);
  if (length) *length = MBCLEN_CHARFOUND_LEN(found);
  return encoding->mbc_to_code(BYTES(start), BYTES(end), encoding);
}

int
rb_enc_ascget(const char *start, const char *end, int *length, rb_encoding *encoding)
{
  if (end <= start || *start & 0x80) return -1;
  if (length) *length = 1;
  return (unsigned char)*start;
}

int
rb_enc_codelen(int code, rb_encoding *encoding)
{
  int length = encoding->code_to_mbclen((OnigCodePoint)code, encoding);
  if (length <= 0) rb_raise(rb_eArgError, "invalid codepoint 0x%x in %s", code, encoding->name);
  return length;
}

VALUE
rb_enc_uint_chr(unsigned int code, rb_encoding *encoding)
{
  char bytes[8];
  int length = encoding->code_to_mbclen(code, encoding);
  if (length <= 0) rb_raise(rb_eRangeError, "%u out of char range", code);
  encoding->code_to_mbc(code, (OnigUChar *)bytes, encoding);
  return rb_enc_str_new(bytes, length, encoding);
}

long
rb_enc_strlen(const char *start, const char *end, rb_encoding *encoding)
{
  if (encoding->max_enc_len == encoding->min_enc_len) return (end - start + encoding->min_enc_len - 1) / encoding->min_enc_len;
  long count = 0;
  for (; start < end; count++) start += rb_enc_mbclen(start, end, encoding);
  return count;
}

char *
rb_enc_nth(const char *start, const char *end, long count, rb_encoding *encoding)
{
  while (start < end && count-- > 0) start += rb_enc_mbclen(start, end, encoding);
  return (char *)(start < end ? start : end);
}

int
rb_enc_str_coderange(VALUE string)
{
  const char *text = RSTR_PTR(mrb_str_ptr(mrb_obj_value((void *)string)));
  const char *end = text + RSTR_LEN(mrb_str_ptr(mrb_obj_value((void *)string)));
  uint64_t word;
  for (; end - text >= (ptrdiff_t)sizeof(word); text += sizeof(word)) {
    memcpy(&word, text, sizeof(word));
    if (word & 0x8080808080808080ull) break;
  }
  while (text < end && !(*text & 0x80)) text++;
  if (text == end) return ENC_CODERANGE_7BIT;
  int index = rb_enc_get_index(string);
  if (index == 0) return ENC_CODERANGE_VALID;
  if (index == 2) return ENC_CODERANGE_BROKEN;
  if (index > 2) return RTEST(rb_funcall(string, rb_intern("valid_encoding?"), 0)) ? ENC_CODERANGE_VALID : ENC_CODERANGE_BROKEN;
  while (text < end) {
    int length = utf8_length(BYTES(text), BYTES(end), &utf8);
    if (!MBCLEN_CHARFOUND_P(length)) return ENC_CODERANGE_BROKEN;
    text += length;
  }
  return ENC_CODERANGE_VALID;
}

OnigUChar *
onigenc_get_left_adjust_char_head(OnigEncoding encoding, const OnigUChar *start, const OnigUChar *position, const OnigUChar *end)
{
  return encoding->left_adjust_char_head(start, position, end, encoding);
}

OnigUChar *
onigenc_get_right_adjust_char_head(OnigEncoding encoding, const OnigUChar *start, const OnigUChar *position, const OnigUChar *end)
{
  OnigUChar *head = encoding->left_adjust_char_head(start, position, end, encoding);
  return head < position ? head + rb_enc_mbclen((const char *)head, (const char *)end, encoding) : head;
}

OnigUChar *
onigenc_get_prev_char_head(OnigEncoding encoding, const OnigUChar *start, const OnigUChar *position, const OnigUChar *end)
{
  return position <= start ? NULL : encoding->left_adjust_char_head(start, position - 1, end, encoding);
}

OnigUChar *
onigenc_step_back(OnigEncoding encoding, const OnigUChar *start, const OnigUChar *position, const OnigUChar *end, int count)
{
  while (position && count-- > 0) position = onigenc_get_prev_char_head(encoding, start, position, end);
  return (OnigUChar *)position;
}
