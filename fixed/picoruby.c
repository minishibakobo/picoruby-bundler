#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/error.h>
#include <mruby/gc.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/numeric.h>
#include <mruby/proc.h>
#include <mruby/range.h>
#include <mruby/string.h>
#include <mruby/throw.h>
#include <mruby/variable.h>
#include <stdlib.h>
#include <string.h>
#include "seam.h"

#define LIST(words) ((const mrb_value *)(words))
#define KLASS(v) mrb_class_ptr(value(v))

static mrb_state *mrb;

static mrb_value
value(word v)
{
    mrb_value o;
    o.w = v;
    return o;
}

static word
kept(mrb_value o)
{
    if (!mrb_immediate_p(o)) {
        mrb_gc *gc = &mrb->gc;
        if (gc->arena_idx == 0 || gc->arena[gc->arena_idx - 1] != mrb_basic_ptr(o)) mrb_gc_protect(mrb, o);
    }
    return o.w;
}

static word
klass_word(struct RClass *klass)
{
    return klass ? mrb_obj_value(klass).w : mrb_nil_value().w;
}

static void
foreign_free(mrb_state *state, void *place)
{
    if (place) far_release(place);
}

static const mrb_data_type foreign_type = {"foreign", foreign_free};

void side_begin(void *state) { mrb = state; }

enum kind
side_kind(word v)
{
    mrb_value o = value(v);
    if (mrb_nil_p(o)) return KIND_NIL;
    if (mrb_false_p(o)) return KIND_FALSE;
    if (mrb_true_p(o)) return KIND_TRUE;
    if (mrb_undef_p(o)) return KIND_UNDEF;
    if (mrb_fixnum_p(o)) return KIND_SMALL;
    if (mrb_symbol_p(o)) return KIND_NAME;
    if (mrb_immediate_p(o)) return KIND_REAL;
    switch (mrb_basic_ptr(o)->tt) {
      case MRB_TT_STRING: return KIND_TEXT;
      case MRB_TT_ARRAY: return KIND_LIST;
      case MRB_TT_HASH: return KIND_TABLE;
      case MRB_TT_RANGE: return KIND_SPAN;
      case MRB_TT_STRUCT: return KIND_RECORD;
      case MRB_TT_FLOAT: return KIND_FLOAT;
      case MRB_TT_INTEGER: case MRB_TT_BIGINT: return KIND_INTEGER;
      case MRB_TT_RATIONAL: return KIND_RATIO;
      case MRB_TT_COMPLEX: return KIND_PLANE;
      case MRB_TT_CLASS: return KIND_CLASS;
      case MRB_TT_SCLASS: return KIND_SINGLE;
      case MRB_TT_MODULE: return KIND_MODULE;
      case MRB_TT_ICLASS: return KIND_INCLUDED;
      case MRB_TT_PROC: return KIND_BLOCK;
      case MRB_TT_OBJECT: case MRB_TT_EXCEPTION: return KIND_PLAIN;
      case MRB_TT_CDATA: return DATA_TYPE(o) == &foreign_type || (!DATA_TYPE(o) && !DATA_PTR(o)) ? KIND_FOREIGN : KIND_OTHER;
      default: return KIND_OTHER;
    }
}

word
side_constant(enum kind kind)
{
    switch (kind) {
      case KIND_NIL: return mrb_nil_value().w;
      case KIND_FALSE: return mrb_false_value().w;
      case KIND_TRUE: return mrb_true_value().w;
      default: return mrb_undef_value().w;
    }
}

word side_name(uint32_t name) { return mrb_symbol_value(name).w; }
uint32_t side_name_of(word v) { return mrb_symbol(value(v)); }
uint32_t side_intern(const char *text, long length) { return mrb_intern(mrb, text, length); }

const char *
side_spelling(uint32_t name, long *length)
{
    mrb_int size;
    const char *text = mrb_sym_name_len(mrb, name, &size);
    *length = size;
    return text;
}

double side_real(word v) { return mrb_float(value(v)); }
word side_real_new(double number) { return kept(mrb_float_value(mrb, number)); }

static enum mrb_vtype
type_for(enum kind kind, struct RClass *klass)
{
    enum mrb_vtype type = MRB_INSTANCE_TT(klass);
    return kind == KIND_PLAIN && type != 0 ? type : MRB_TT_OBJECT;
}

word
side_make(enum kind kind, word klass)
{
    struct RClass *home = mrb_nil_p(value(klass)) ? mrb->object_class : KLASS(klass);
    mrb_value made;
    uint8_t huge[16] = {0};
    switch (kind) {
      case KIND_TEXT: made = mrb_str_new(mrb, NULL, 0); break;
      case KIND_LIST: made = mrb_ary_new(mrb); break;
      case KIND_TABLE: made = mrb_hash_new(mrb); break;
      case KIND_INTEGER: huge[15] = huge[0] = 1; made = mrb_integer_from_bytes(mrb, huge, sizeof(huge), 1); break;
      case KIND_RATIO: made = value(side_pair_new(KIND_RATIO, mrb_fixnum_value(0).w, mrb_fixnum_value(1).w)); break;
      case KIND_PLANE: made = value(side_pair_new(KIND_PLANE, mrb_fixnum_value(0).w, mrb_fixnum_value(1).w)); break;
      case KIND_FLOAT: made = mrb_obj_value(mrb_obj_alloc(mrb, MRB_TT_FLOAT, mrb->float_class)); break;
      case KIND_RECORD: made = mrb_obj_value(mrb_obj_alloc(mrb, MRB_INSTANCE_TT(home), home)); break;
      default: made = mrb_obj_value(mrb_obj_alloc(mrb, type_for(kind, home), home)); break;
    }
    if (kind <= KIND_TABLE && !mrb_nil_p(value(klass))) mrb_basic_ptr(made)->c = home;
    return kept(made);
}

static struct RClass *
bearing(word klass)
{
    struct RClass *home, *made;
    mrb_sym name = mrb_intern_cstr(mrb, "__bearer__");
    mrb_value held;
    if (mrb_nil_p(value(klass))) return mrb->object_class;
    home = KLASS(klass);
    if (home->tt != MRB_TT_MODULE) return home;
    held = mrb_iv_get(mrb, mrb_obj_value(home), name);
    if (mrb_class_p(held)) return mrb_class_ptr(held);
    made = mrb_class_new(mrb, mrb->object_class);
    mrb_include_module(mrb, made, home);
    mrb_iv_set(mrb, mrb_obj_value(home), name, mrb_obj_value(made));
    return made;
}

word
side_make_foreign(void *place, word klass)
{
    struct RClass *home = bearing(klass);
    struct RData *made = mrb_data_object_alloc(mrb, mrb->object_class, place, &foreign_type);
    made->c = home;
    return kept(mrb_obj_value(made));
}

void *side_foreign(word v) { return DATA_PTR(value(v)); }

void
side_foreign_set(word v, void *place)
{
    DATA_PTR(value(v)) = place;
    DATA_TYPE(value(v)) = &foreign_type;
}

void
side_class_bearing(word klass, int able)
{
    struct RClass *home = KLASS(klass);
    if (!able) MRB_UNDEF_ALLOCATOR(home);
    else if (MRB_INSTANCE_TT(home) == 0 || MRB_INSTANCE_TT(home) == MRB_TT_OBJECT) MRB_SET_INSTANCE_TT(home, MRB_TT_CDATA);
}

void
side_become(word target, word source)
{
    struct RBasic *to = mrb_basic_ptr(value(target)), *from = mrb_basic_ptr(value(source)), held = *to;
    size_t size = mrb_objspace_page_slot_size();
    *to = *from;
    to->c = held.c;
    to->gc_color = held.gc_color;
    memcpy(to + 1, from + 1, size - sizeof(struct RBasic));
    memset(from + 1, 0, size - sizeof(struct RBasic));
    from->tt = MRB_TT_OBJECT;
    from->flags = 0;
    mrb_write_barrier(mrb, to);
}

word side_scoped(enum scoped which) { return mrb_vm_svar_get(mrb, which == SCOPED_LINE ? MRB_SVAR_LASTLINE : MRB_SVAR_BACKREF).w; }
void side_scoped_set(enum scoped which, word v) { mrb_vm_svar_set(mrb, which == SCOPED_LINE ? MRB_SVAR_LASTLINE : MRB_SVAR_BACKREF, value(v)); }

int
side_class_filled(word klass)
{
    enum mrb_vtype type = MRB_INSTANCE_TT(KLASS(klass));
    return type == MRB_TT_CDATA || type == MRB_TT_OBJECT || type == 0;
}

void side_keep(word v) { mrb_gc_register(mrb, value(v)); }

void
side_hold(word v, const word *list, long count)
{
    struct RBasic *place = mrb_basic_ptr(value(v));
    unsigned int frozen = place->frozen;
    place->frozen = 0;
    mrb_iv_set(mrb, value(v), mrb_intern_cstr(mrb, "__held__"), mrb_ary_new_from_values(mrb, count, LIST(list)));
    place->frozen = frozen;
}

int side_arena(void) { return mrb_gc_arena_save(mrb); }

void
side_arena_back(int arena, word v)
{
    mrb_gc_arena_restore(mrb, arena);
    kept(value(v));
}

int side_frozen(word v) { return mrb_basic_ptr(value(v))->frozen; }
void side_freeze(word v) { mrb_basic_ptr(value(v))->frozen = 1; }
word side_class_of(word v) { return klass_word(mrb_class(mrb, value(v))); }
void side_class_set(word v, word klass) { mrb_basic_ptr(value(v))->c = KLASS(klass); }

void
side_text(word v, struct bytes *bytes)
{
    struct RString *str = mrb_str_ptr(value(v));
    if (!RSTR_EMBED_P(str) && (str->flags & MRB_STR_TYPE_MASK) != MRB_STR_NORMAL) {
        unsigned int frozen = str->frozen, range = RSTR_CODERANGE(str);
        str->frozen = 0;
        mrb_str_modify(mrb, str);
        RSTR_CODERANGE_SET(str, range);
        str->frozen = frozen;
    }
    bytes->place = RSTR_PTR(str);
    bytes->length = RSTR_LEN(str);
    bytes->inside = !!RSTR_EMBED_P(str);
    bytes->room = RSTR_CAPA(str);
    bytes->binary = RSTR_BINARY_P(str);
}

static void
text_marks(struct RString *str, const struct bytes *bytes)
{
    RSTR_ENCODING_SET(str, bytes->binary ? MRB_STR_ENCODING_BINARY : MRB_STR_ENCODING_UTF8);
    RSTR_CODERANGE_SET(str, MRB_STR_CODERANGE_UNKNOWN);
}

void
side_text_adopt(word v, const struct bytes *bytes)
{
    struct RString *str = mrb_str_ptr(value(v));
    RSTR_SET_TYPE(str, NORMAL);
    str->as.heap.ptr = bytes->place;
    str->as.heap.len = bytes->length;
    str->as.heap.aux.capa = bytes->room;
    text_marks(str, bytes);
}

void
side_text_copy(word v, const struct bytes *bytes)
{
    struct RString *str = mrb_str_ptr(value(v));
    if (bytes->length <= RSTRING_EMBED_LEN_MAX) {
        RSTR_SET_TYPE(str, EMBED);
        if (bytes->length) memcpy(RSTR_EMBED_PTR(str), bytes->place, bytes->length);
        RSTR_EMBED_PTR(str)[bytes->length] = 0;
        RSTR_SET_EMBED_LEN(str, bytes->length);
        text_marks(str, bytes);
    }
    else {
        struct bytes copy = *bytes;
        copy.place = mrb_malloc(mrb, bytes->length + 8);
        memcpy(copy.place, bytes->place, bytes->length);
        memset(copy.place + bytes->length, 0, 8);
        copy.room = bytes->length;
        side_text_adopt(v, &copy);
    }
}

void
side_list(word v, const word **values, long *length)
{
    struct RArray *ary = mrb_ary_ptr(value(v));
    *values = (const word *)ARY_PTR(ary);
    *length = ARY_LEN(ary);
}

void
side_list_set(word v, const word *values, long length)
{
    struct RArray *ary = mrb_ary_ptr(value(v));
    long i, held;
    if (length != ARY_LEN(ary)) {
        unsigned int frozen = ary->frozen;
        ary->frozen = 0;
        mrb_ary_resize(mrb, value(v), length);
        ary->frozen = frozen;
    }
    else {
        unsigned int frozen = ary->frozen;
        ary->frozen = 0;
        mrb_ary_modify(mrb, ary);
        ary->frozen = frozen;
    }
    for (i = 0, held = length; i < held; i++) ARY_PTR(ary)[i] = value(values[i]);
    mrb_write_barrier(mrb, (struct RBasic *)ary);
}

long side_table_size(word v) { return mrb_hash_size(mrb, value(v)); }

static int
pair_step(mrb_state *state, mrb_value key, mrb_value held, void *data)
{
    mrb_value *list = data;
    mrb_ary_push(mrb, *list, key);
    mrb_ary_push(mrb, *list, held);
    return 0;
}

word
side_table_pairs(word v)
{
    mrb_value list = mrb_ary_new_capa(mrb, mrb_hash_size(mrb, value(v)) * 2);
    mrb_hash_foreach(mrb, mrb_hash_ptr(value(v)), pair_step, &list);
    return kept(list);
}

void side_table_set(word v, word key, word held) { mrb_hash_set(mrb, value(v), value(key), value(held)); }
void side_table_delete(word v, word key) { mrb_hash_delete_key(mrb, value(v), value(key)); }
int side_table_ruled(word v) { return RHASH(value(v))->flags & (MRB_HASH_DEFAULT | MRB_HASH_PROC_DEFAULT | MRB_HASH_COMPARE_BY_IDENTITY); }
void side_table_strictly(word v) { RHASH(value(v))->flags |= MRB_HASH_COMPARE_BY_IDENTITY; }
void side_table_clear(word v) { mrb_hash_clear(mrb, value(v)); }

void
side_span(word v, word *first, word *last, int *open)
{
    struct RRange *range = mrb_range_raw_ptr(value(v));
    *first = RANGE_BEG(range).w;
    *last = RANGE_END(range).w;
    *open = RANGE_EXCL(range);
}

void
side_span_set(word v, word first, word last, int open)
{
    side_become(v, mrb_range_new(mrb, value(first), value(last), open).w);
}

size_t side_integer_bytes(word v, uint8_t *bytes, size_t length, int *sign) { return mrb_integer_to_bytes(mrb, value(v), bytes, length, sign); }
word side_integer_new(const uint8_t *bytes, size_t length, int sign) { return kept(mrb_integer_from_bytes(mrb, bytes, length, sign)); }

word
side_pair_part(word v, int second)
{
    mrb_value o = value(v);
    const char *name = mrb_type(o) == MRB_TT_RATIONAL ? (second ? "denominator" : "numerator") : (second ? "imaginary" : "real");
    return kept(mrb_funcall(mrb, o, name, 0));
}

word
side_pair_new(enum kind kind, word first, word second)
{
    return kept(kind == KIND_RATIO ? mrb_rational_div(mrb, mrb_as_rational(mrb, value(first)), mrb_as_rational(mrb, value(second))) : mrb_complex_new_value(mrb, value(first), value(second)));
}

word
side_send(word self, uint32_t name, long argc, const word *argv, word block, int keywords)
{
    mrb_value given = value(block);
    if (keywords && argc > 0 && mrb_hash_p(value(argv[argc - 1])) && mrb_nil_p(given)) {
        return kept(mrb_funcall_kw(mrb, value(self), name, argc - 1, LIST(argv), mrb_hash_dup(mrb, value(argv[argc - 1]))));
    }
    return kept(mrb_funcall_with_block(mrb, value(self), name, argc, LIST(argv), given));
}

word side_yield(word block, long argc, const word *argv) { return kept(mrb_yield_argv(mrb, value(block), argc, LIST(argv))); }

struct shielded {
    word (*body)(void *);
    void *data;
};

static mrb_value
shielded_body(mrb_state *state, void *data)
{
    struct shielded *shielded = data;
    return value(shielded->body(shielded->data));
}

word
side_protect(word (*body)(void *), void *data, int *error)
{
    struct shielded shielded = {body, data};
    mrb_bool failed;
    mrb_value result = mrb_protect_error(mrb, shielded_body, &shielded, &failed);
    *error = failed;
    return kept(result);
}

struct guard {
    struct mrb_jmpbuf place;
    struct mrb_jmpbuf *outer;
    ptrdiff_t level;
};

void *
side_guard(void *room)
{
    struct guard *guard = room;
    mrb_static_assert(sizeof(struct guard) <= sizeof(long) * 60);
    guard->outer = mrb->jmp;
    guard->level = mrb->c->ci - mrb->c->cibase;
    mrb->jmp = &guard->place;
    return guard->place.impl;
}

word
side_unguard(void *room)
{
    struct guard *guard = room;
    mrb_value error = mrb->exc ? mrb_obj_value(mrb->exc) : mrb_nil_value();
    mrb->exc = NULL;
    mrb->jmp = guard->outer;
    mrb->c->ci = mrb->c->cibase + guard->level;
    return kept(error);
}

void side_raise(word v) { mrb_exc_raise(mrb, value(v)); }
void side_raise_named(const char *klass, const char *text) { mrb_raise(mrb, mrb_class_get(mrb, klass), text); }
void side_argument_count(long given, int least, int most) { mrb_argnum_error(mrb, given, least, most); }
void side_no_memory(void) { mrb_exc_raise(mrb, mrb_obj_value(mrb->nomem_err)); }
word side_error_new(void) { return kept(mrb_obj_value(mrb_obj_alloc(mrb, MRB_TT_EXCEPTION, mrb->eException_class))); }
word side_top(void) { return mrb_top_self(mrb).w; }

void *side_allocate(size_t size) { return mrb_malloc_simple(mrb, size); }
void *side_reallocate(void *place, size_t size) { return mrb_realloc_simple(mrb, place, size); }
void side_release(void *place) { mrb_free(mrb, place); }
void side_barrier(word v) { mrb_write_barrier(mrb, mrb_basic_ptr(value(v))); }
void side_collect(void) { mrb_full_gc(mrb); }

int
side_collect_stop(int stop)
{
    int held = mrb->gc.disabled;
    if (stop >= 0) mrb->gc.disabled = stop;
    return held;
}

int side_collecting(void) { return mrb->gc.state != MRB_GC_STATE_ROOT; }
int side_dead(word v) { return mrb_object_dead_p(mrb, mrb_basic_ptr(value(v))); }
void side_weight(ptrdiff_t change) { mrb_gc_adjust_memory_usage(mrb, change); }

int
side_defined_here(word klass, uint32_t name)
{
    struct RClass *here = KLASS(klass), *home = here;
    mrb_method_t method = mrb_method_search_vm(mrb, &home, name);
    if (MRB_METHOD_UNDEF_P(method)) return 0;
    while (here->tt == MRB_TT_ICLASS) here = here->super;
    return home == here || (home->tt == MRB_TT_ICLASS && home->c == here) || (here->tt == MRB_TT_SCLASS && home->tt == MRB_TT_SCLASS);
}

int side_responds(word v, uint32_t name) { return mrb_respond_to(mrb, value(v), name); }
int side_class_responds(word klass, uint32_t name) { return mrb_obj_respond_to(mrb, KLASS(klass), name); }

int
side_native(word klass, uint32_t name)
{
    struct RClass *home = KLASS(klass);
    mrb_method_t method = mrb_method_search_vm(mrb, &home, name);
    return !MRB_METHOD_UNDEF_P(method) && MRB_METHOD_CFUNC_P(method);
}

static mrb_value
enter(struct call *call, mrb_value self)
{
    mrb_value *argv, block;
    mrb_int argc;
    mrb_callinfo *ci = mrb->c->ci;
    call->keywords = ci->kw && !mrb_hash_empty_p(mrb, ci->stack[ci->n == 15 ? 2 : ci->n + 1]);
    mrb_get_args(mrb, "*&", &argv, &argc, &block);
    if (!call->block && call->arity >= 0 && argc != call->arity) mrb_argnum_error(mrb, argc, call->arity, call->arity);
    call->self = self.w;
    call->given = block.w;
    call->argc = argc;
    call->argv = (const word *)argv;
    return value(far_call(call));
}

static mrb_value
method_entry(mrb_state *state, mrb_value self)
{
    struct call call = {0};
    call.home = klass_word(mrb_vm_ci_target_class(mrb->c->ci));
    call.body = (void *)(uintptr_t)mrb_integer(mrb_proc_cfunc_env_get(mrb, 0));
    call.arity = (int)mrb_integer(mrb_proc_cfunc_env_get(mrb, 1));
    call.name = mrb_symbol(mrb_proc_cfunc_env_get(mrb, 2));
    return enter(&call, self);
}

static mrb_value
block_entry(mrb_state *state, mrb_value self)
{
    struct call call = {0};
    call.home = mrb_nil_value().w;
    call.body = (void *)(uintptr_t)mrb_integer(mrb_proc_cfunc_env_get(mrb, 0));
    call.extra = mrb_proc_cfunc_env_get(mrb, 1).w;
    call.name = mrb_symbol(mrb_proc_cfunc_env_get(mrb, 2));
    call.block = 1;
    call.arity = -1;
    return enter(&call, self);
}

void
side_define(word klass, uint32_t name, void *body, int arity, enum access access)
{
    mrb_value env[3];
    mrb_method_t method;
    env[0] = mrb_int_value(mrb, (mrb_int)(uintptr_t)body);
    env[1] = mrb_fixnum_value(arity);
    env[2] = mrb_symbol_value(name);
    MRB_METHOD_FROM_PROC(method, mrb_proc_new_cfunc_with_env(mrb, method_entry, 3, env));
    MRB_METHOD_SET_VISIBILITY(method, access == ACCESS_PRIVATE ? MRB_METHOD_PRIVATE_FL : access == ACCESS_PROTECTED ? MRB_METHOD_PROTECTED_FL : MRB_METHOD_PUBLIC_FL);
    mrb_define_method_raw(mrb, KLASS(klass), name, method);
}

void side_alias(word klass, uint32_t name, uint32_t old) { mrb_alias_method(mrb, KLASS(klass), name, old); }

void
side_forget(word klass, uint32_t name, int whole)
{
    if (whole) mrb_remove_method(mrb, KLASS(klass), name);
    else if (mrb_obj_respond_to(mrb, KLASS(klass), name)) mrb_undef_method_id(mrb, KLASS(klass), name);
}

word
side_block(void *body, word extra, uint32_t name)
{
    mrb_value env[3];
    env[0] = mrb_int_value(mrb, (mrb_int)(uintptr_t)body);
    env[1] = value(extra);
    env[2] = mrb_symbol_value(name);
    return kept(mrb_obj_value(mrb_proc_new_cfunc_with_env(mrb, block_entry, 3, env)));
}

int side_block_p(word v) { return mrb_proc_p(value(v)); }

word
side_super(word home_word, word self, uint32_t name, long argc, const word *argv, word block, int keywords)
{
    struct RClass *home, *place;
    char text[256];
    mrb_sym other;
    mrb_method_t method;
    if (mrb_nil_p(value(home_word)) || !KLASS(home_word)->super) side_raise_named("RuntimeError", "super called outside of method");
    home = place = KLASS(home_word)->super;
    method = mrb_method_search_vm(mrb, &place, name);
    if (MRB_METHOD_UNDEF_P(method)) mrb_raisef(mrb, mrb_class_get(mrb, "NoMethodError"), "super: no superclass method '%n'", name);
    snprintf(text, sizeof(text), "__up_%p_%s", (void *)home, mrb_sym_name(mrb, name));
    other = mrb_intern_cstr(mrb, text);
    if (home->tt == MRB_TT_ICLASS) home = home->c;
    if (!mrb_obj_respond_to(mrb, home, other)) mrb_alias_method(mrb, home, other, name);
    return side_send(self, other, argc, argv, block, keywords);
}

word
side_class_at(word outer, uint32_t name, word super, int module)
{
    struct RClass *space = mrb_nil_p(value(outer)) ? mrb->object_class : KLASS(outer), *base, *made;
    if (mrb_const_defined_at(mrb, mrb_obj_value(space), name)) {
        mrb_value held = mrb_const_get(mrb, mrb_obj_value(space), name);
        if (mrb_class_p(held) || mrb_module_p(held)) return kept(held);
        mrb_raisef(mrb, mrb_class_get(mrb, "TypeError"), "%n is not a %s", name, module ? "module" : "class");
    }
    base = mrb_nil_p(value(super)) ? mrb->object_class : KLASS(super);
    if (space == mrb->object_class) made = module ? mrb_define_module_id(mrb, name) : mrb_define_class_id(mrb, name, base);
    else made = module ? mrb_define_module_under_id(mrb, space, name) : mrb_define_class_under_id(mrb, space, name, base);
    return klass_word(made);
}

word side_class_new(word super, int module) { return kept(mrb_obj_value(module ? mrb_module_new(mrb) : mrb_class_new(mrb, KLASS(super)))); }
word side_single(word v) { return kept(mrb_singleton_class(mrb, value(v))); }
word side_bearer(word klass) { return KLASS(klass)->tt == MRB_TT_SCLASS ? mrb_iv_get(mrb, value(klass), mrb_intern_lit(mrb, "__attached__")).w : klass; }
word side_real_class(word klass) { return klass_word(mrb_class_real(KLASS(klass))); }

word
side_up(word klass)
{
    struct RClass *up = KLASS(klass)->super;
    while (up && up->tt == MRB_TT_ICLASS) up = up->super;
    return klass_word(up);
}

void
side_include(word klass, word module, int before)
{
    if (before) mrb_prepend_module(mrb, KLASS(klass), KLASS(module));
    else mrb_include_module(mrb, KLASS(klass), KLASS(module));
}

int side_is_a(word v, word klass) { return mrb_obj_is_kind_of(mrb, value(v), KLASS(klass)); }

void side_path_set(word klass, word outer, uint32_t name) { mrb_class_name_class(mrb, KLASS(outer), KLASS(klass), name); }

word
side_path(word klass)
{
    mrb_value path = mrb_class_path(mrb, KLASS(klass));
    return kept(mrb_nil_p(path) ? mrb_any_to_s(mrb, value(klass)) : path);
}

word side_outermost(void) { return klass_word(mrb->object_class); }

word side_variable(word v, uint32_t name) { return kept(mrb_iv_get(mrb, value(v), name)); }
int side_variable_p(word v, uint32_t name) { return mrb_iv_defined(mrb, value(v), name); }
void side_variable_set(word v, uint32_t name, word held) { mrb_iv_set(mrb, value(v), name, value(held)); }
word side_variable_remove(word v, uint32_t name) { return kept(mrb_iv_remove(mrb, value(v), name)); }

struct walking {
    int (*step)(uint32_t, word, void *);
    void *data;
};

static int
walking_step(mrb_state *state, mrb_sym name, mrb_value held, void *data)
{
    struct walking *walking = data;
    return walking->step(name, held.w, walking->data);
}

void
side_variable_each(word v, int (*step)(uint32_t, word, void *), void *data)
{
    struct walking walking = {step, data};
    mrb_iv_foreach(mrb, value(v), walking_step, &walking);
}

void side_variable_copy(word target, word source) { mrb_iv_copy(mrb, value(target), value(source)); }
word side_constant_get(word space, uint32_t name) { return kept(mrb_const_get(mrb, value(space), name)); }
int side_constant_p(word space, uint32_t name, int here) { return here ? mrb_const_defined_at(mrb, value(space), name) : mrb_const_defined(mrb, value(space), name); }
void side_constant_set(word space, uint32_t name, word held) { mrb_const_set(mrb, value(space), name, value(held)); }
void side_constant_remove(word space, uint32_t name) { mrb_const_remove(mrb, value(space), name); }
word side_shared(word space, uint32_t name) { return kept(mrb_cv_get(mrb, value(space), name)); }
int side_shared_p(word space, uint32_t name) { return mrb_cv_defined(mrb, value(space), name); }
void side_shared_set(word space, uint32_t name, word held) { mrb_cv_set(mrb, value(space), name, value(held)); }
word side_global(uint32_t name) { return kept(mrb_gv_get(mrb, name)); }
void side_global_set(uint32_t name, word held) { mrb_gv_set(mrb, name, value(held)); }
