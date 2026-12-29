#ifndef PICORUBY_CRUBY_API_CRUBY_H
#define PICORUBY_CRUBY_API_CRUBY_H

/* The headers of CRuby and those of mruby in one C file. Both name their structs and a few macros alike: CRuby's get another name here. */
#define RUBY_EXPORT 1
#define RArray CRubyArray
#define RBasic CRubyBasic
#define RClass CRubyClass
#define RData CRubyData
#define RObject CRubyObject
#define RString CRubyString
#include <ruby/ruby.h>
#include <ruby/encoding.h>
#include <ruby/io.h>
#include <ruby/re.h>
#include <ruby/st.h>
#include <ruby/thread.h>
#include <ruby/debug.h>
#include <ruby/util.h>
#undef RArray
#undef RBasic
#undef RClass
#undef RData
#undef RObject
#undef RString
#undef RARRAY
#undef RARRAY_LEN
#undef RARRAY_PTR
#undef RDATA
#undef DATA_PTR
#undef RSTRING
#undef RSTRING_END
#undef RSTRING_LEN
#undef RSTRING_PTR
#undef FIXABLE
#undef POSFIXABLE
#undef NEGFIXABLE
#undef ISALNUM
#undef ISALPHA
#undef ISASCII
#undef ISBLANK
#undef ISCNTRL
#undef ISDIGIT
#undef ISLOWER
#undef ISPRINT
#undef ISSPACE
#undef ISUPPER
#undef ISXDIGIT
#undef TOLOWER
#undef TOUPPER
#undef rb_check_frozen
#undef rb_enc_str_coderange
#undef rb_typeddata_inherited_p
#undef rb_typeddata_is_kind_of
#undef strtod
#undef strtoul
#undef snprintf
#undef vsnprintf
#undef errno
#define errno (*__errno_location())

typedef struct RTypedData typed_data_t;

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

#endif
