#include <mruby.h>
#include <malloc.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/compile.h>
#include <sys/mman.h>
#include <signal.h>
#include <mruby/data.h>
#include <mruby/debug.h>
#include <mruby/error.h>
#include <mruby/gc.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/numeric.h>
#include <mruby/opcode.h>
#include <mruby/proc.h>
#include <mruby/range.h>
#include <mruby/string.h>
#include <mruby/throw.h>
#include <mruby/variable.h>
#include <stdlib.h>
#include <string.h>
#include "seam.h"
#define PACKED (((mrb_callinfo){.n = -1}).n)
#include "loader/src/script.h"
#include <alloca.h>
#include <pthread.h>
#include <task.h>
#include <sys/time.h>
#include <time.h>
#include <stdio.h>
#include <ucontext.h>
#include <unistd.h>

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

static int
foreign_step(mrb_state *state, struct RBasic *object, void *data)
{
    struct RData *held = (struct RData *)object;
    if (object->tt == MRB_TT_CDATA && held->type == &foreign_type && held->data) ((void (*)(void *))data)(held->data);
    return MRB_EACH_OBJ_OK;
}

void side_foreign_each(void (*step)(void *)) { mrb_objspace_each_objects(mrb, foreign_step, (void *)step); }

static void natives_begin(void);
static void ceiling_set(void);
static void literals_open(void);

void
side_begin(void *state)
{
    mrb = state;
    mrb->gc.disabled = TRUE;
    mrb->gc.auto_step = FALSE;
    mallopt(M_MMAP_MAX, 0);
    mallopt(M_ARENA_MAX, 1);
    ceiling_set();
    literals_open();
    natives_begin();
}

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
      case MRB_TT_FLOAT: return KIND_FLOAT;
      case MRB_TT_INTEGER: case MRB_TT_BIGINT: return KIND_INTEGER;
      case MRB_TT_CDATA: return DATA_TYPE(o) == &foreign_type || (!DATA_TYPE(o) && !DATA_PTR(o)) ? KIND_FOREIGN : KIND_OTHER;
      default: return KIND_OTHER;
    }
}


const char *
side_type(word v)
{
#define NAMED(type, held, name) [type] = name,
    static const char *const names[] = { MRB_VTYPE_FOREACH(NAMED) };
#undef NAMED
    return names[mrb_type(value(v))];
}

int side_single_p(word v) { return mrb_sclass_p(value(v)); }
int side_heir_p(word v) { return mrb_class_p(value(v)); }
int side_space_p(word v) { return mrb_class_p(value(v)) || mrb_module_p(value(v)); }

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

uint32_t side_names(void) { return mrb_presym_max() + mrb->symidx; }

const char *
side_spelling(uint32_t name, long *length)
{
    mrb_int size;
    const char *text = mrb_sym_name_len(mrb, name, &size);
    *length = size;
    return text;
}

double side_real(word v) { return mrb_float(value(v)); }
void side_real_set(word v, double number) { mrb_rfloat_set(mrb_val_union(value(v)).fp, number); }
word side_real_new(double number) { return kept(mrb_float_value(mrb, number)); }

static enum mrb_vtype
type_for(struct RClass *klass)
{
    enum mrb_vtype type = MRB_INSTANCE_TT(klass);
    return type != 0 ? type : MRB_TT_OBJECT;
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
      case KIND_INTEGER: huge[15] = huge[0] = 1; made = mrb_integer_from_bytes(mrb, huge, sizeof(huge), 1); break;
      case KIND_FLOAT: made = mrb_obj_value(mrb_obj_alloc(mrb, MRB_TT_FLOAT, mrb->float_class)); break;
      default: made = mrb_obj_value(mrb_obj_alloc(mrb, type_for(home), home)); break;
    }
    if (kind <= KIND_LIST && !mrb_nil_p(value(klass))) mrb_basic_ptr(made)->c = home;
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
    else MRB_DEFINE_ALLOCATOR(home);
    if (able && (able > 1 || MRB_INSTANCE_TT(home) == 0 || MRB_INSTANCE_TT(home) == MRB_TT_OBJECT)) MRB_SET_INSTANCE_TT(home, MRB_TT_CDATA);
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


void
side_lift(int count)
{
    mrb->c->ci -= count;
}

#define CLOSED_SIZE (1 << 16)
#define CLOSED_COUNT 256
static struct { const char *name; char text[128]; } closed[CLOSED_COUNT];
static char *closed_place;

static int (*guards[2])(void *);
static int guard_count;
static struct sigaction guard_before;

static void
guard_asked(int number, siginfo_t *info, void *context)
{
    int i;
    for (i = 0; i < guard_count; i++) if (guards[i](info->si_addr)) return;
    if (guard_before.sa_flags & SA_SIGINFO) guard_before.sa_sigaction(number, info, context);
    else sigaction(number, &guard_before, NULL);
}

void
side_faulted(int (*guard)(void *))
{
    struct sigaction action = {0};
    if (guard_count == sizeof(guards) / sizeof(*guards)) mrb_raise(mrb, E_RUNTIME_ERROR, "no room for a guard");
    guards[guard_count++] = guard;
    if (guard_count > 1) return;
    action.sa_sigaction = guard_asked;
    action.sa_flags = SA_SIGINFO | SA_NODEFER;
    sigemptyset(&action.sa_mask);
    sigaction(SIGSEGV, &action, &guard_before);
}

static int
closed_touched(void *place)
{
    char *at = place;
    if (closed_place && at >= closed_place && at < closed_place + (size_t)CLOSED_SIZE * CLOSED_COUNT) {
        char text[200];
        snprintf(text, sizeof(text), "content of %s for C is not on PicoRuby", closed[(at - closed_place) / CLOSED_SIZE].text);
        side_raise_named("NotImplementedError", text);
    }
    return 0;
}

void *
side_closed(const char *name)
{
    int i;
    if (!closed_place) {
        closed_place = mmap(NULL, (size_t)CLOSED_SIZE * CLOSED_COUNT, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
        if (closed_place == MAP_FAILED) mrb_raise(mrb, E_RUNTIME_ERROR, "no room for closed content");
        side_faulted(closed_touched);
    }
    for (i = 0; i < CLOSED_COUNT && closed[i].name && strcmp(closed[i].text, name); i++) ;
    if (i == CLOSED_COUNT) mrb_raise(mrb, E_RUNTIME_ERROR, "no room for closed content");
    if (!closed[i].name) {
        snprintf(closed[i].text, sizeof(closed[i].text), "%s", name);
        closed[i].name = closed[i].text;
    }
    return closed_place + (size_t)i * CLOSED_SIZE;
}

void side_stack_check(void) { mrb_c_stack_check(mrb); }
word side_scoped(enum scoped which) { return mrb_vm_svar_get(mrb, which == SCOPED_LINE ? MRB_SVAR_LASTLINE : MRB_SVAR_BACKREF).w; }
void side_scoped_set(enum scoped which, word v) { mrb_vm_svar_set(mrb, which == SCOPED_LINE ? MRB_SVAR_LASTLINE : MRB_SVAR_BACKREF, value(v)); }

int
side_class_filled(word klass)
{
    enum mrb_vtype type = MRB_INSTANCE_TT(KLASS(klass));
    return type == MRB_TT_CDATA || type == MRB_TT_OBJECT || type <= MRB_TT_CPTR;
}

void side_keep(word v) { mrb_gc_register(mrb, value(v)); }

void
side_hold(word v, const word *list, long count)
{
    struct RBasic *place = mrb_basic_ptr(value(v));
    mrb_sym name = mrb_intern_lit(mrb, "__held__");
    unsigned int frozen = place->frozen;
    int arena = mrb_gc_arena_save(mrb);
    place->frozen = 0;
    mrb_iv_set(mrb, value(v), name, mrb_ary_new_from_values(mrb, count, LIST(list)));
    place->frozen = frozen;
    mrb_gc_arena_restore(mrb, arena);
}

void side_shield(word v) { kept(value(v)); }
int side_arena(void) { return mrb_gc_arena_save(mrb); }

void
side_arena_back(int arena, word v)
{
    mrb_gc_arena_restore(mrb, arena);
    kept(value(v));
}

int side_frozen(word v) { return mrb_basic_ptr(value(v))->frozen; }
void
side_freeze(word v)
{
    struct RBasic *basic = mrb_basic_ptr(value(v));
    basic->frozen = 1;
    if (basic->c && basic->c->tt == MRB_TT_SCLASS) basic->c->frozen = 1;
}

word side_class_of(word v) { return klass_word(mrb_class(mrb, value(v))); }
void side_class_set(word v, word klass) { mrb_basic_ptr(value(v))->c = KLASS(klass); }

#define READING_SHIFT (MRB_STR_ENCODING_SHIFT + MRB_STR_ENCODING_BITS)
#define READING_MASK ((MRB_FL_HAS_GIV - 1) >> READING_SHIFT << READING_SHIFT)
#define READING_BESIDE (READING_MASK >> READING_SHIFT)
mrb_static_assert(!(READING_MASK & MRB_FL_HAS_GIV) && READING_BESIDE > 0);

static mrb_sym reading_name(void) { return mrb_intern_lit(mrb, "__reading__"); }

static int
reading_of(struct RString *str)
{
    int reading = (str->flags & READING_MASK) >> READING_SHIFT;
    mrb_value beside;
    if (!RSTR_BINARY_P(str)) return READING_TEXT;
    if (reading < READING_BESIDE) return reading;
    beside = mrb_iv_get(mrb, mrb_obj_value(str), reading_name());
    if (!mrb_integer_p(beside)) mrb_raise(mrb, E_NOTIMP_ERROR, "the encoding of a String is lost");
    return (int)mrb_integer(beside);
}

static void
reading_set(struct RString *str, int reading)
{
    int inside = reading == READING_TEXT ? 0 : reading < READING_BESIDE ? reading : READING_BESIDE;
    RSTR_ENCODING_SET(str, reading == READING_TEXT ? MRB_STR_ENCODING_UTF8 : MRB_STR_ENCODING_BINARY);
    str->flags = (str->flags & ~READING_MASK) | (uint32_t)inside << READING_SHIFT;
    if (inside == READING_BESIDE) side_variable_set(mrb_obj_value(str).w, reading_name(), mrb_int_value(mrb, reading).w);
}

static int lending;

void side_text_lend(void) { lending = 1; }

static char *
text_room(const char *from, size_t length, size_t *room)
{
    char *place;
    *room = length < ROOM_LEAST ? ROOM_LEAST : length;
    place = mrb_malloc(mrb, *room + ROOM_AFTER);
    if (length) memcpy(place, from, length);
    memset(place + length, 0, *room + ROOM_AFTER - length);
    return place;
}

static void
text_settle(struct RString *str)
{
    size_t length = RSTR_EMBED_P(str) ? RSTR_EMBED_LEN(str) : 0, room;
    char *place = text_room(RSTR_EMBED_PTR(str), length, &room);
    RSTR_SET_TYPE(str, NORMAL);
    str->as.heap.ptr = place;
    str->as.heap.len = length;
    str->as.heap.aux.capa = room;
}

void
side_text(word v, struct bytes *bytes)
{
    struct RString *str = mrb_str_ptr(value(v));
    bytes->lent = lending && !RSTR_EMBED_P(str) && (RSTR_SHARED_P(str) || RSTR_FSHARED_P(str)) && !str->as.heap.ptr[str->as.heap.len];
    if (!bytes->lent && !RSTR_EMBED_P(str) && (str->flags & MRB_STR_TYPE_MASK) != MRB_STR_NORMAL) {
        unsigned int frozen = str->frozen, range = RSTR_CODERANGE(str);
        str->frozen = 0;
        mrb_str_modify(mrb, str);
        RSTR_CODERANGE_SET(str, range);
        str->frozen = frozen;
    }
    if (RSTR_EMBED_P(str) || !RSTR_PTR(str)) text_settle(str);
    else if (!bytes->lent && str->as.heap.aux.capa < ROOM_LEAST) {
        str->as.heap.ptr = mrb_realloc(mrb, str->as.heap.ptr, ROOM_LEAST + ROOM_AFTER);
        memset(str->as.heap.ptr + str->as.heap.len, 0, ROOM_LEAST + ROOM_AFTER - str->as.heap.len);
        str->as.heap.aux.capa = ROOM_LEAST;
    }
    bytes->place = RSTR_PTR(str);
    bytes->length = RSTR_LEN(str);
    bytes->room = bytes->lent ? RSTR_LEN(str) : RSTR_CAPA(str);
    bytes->reading = reading_of(str);
}

static void
text_marks(struct RString *str, const struct bytes *bytes)
{
    reading_set(str, bytes->reading);
    RSTR_CODERANGE_SET(str, MRB_STR_CODERANGE_UNKNOWN);
}

static struct RString *
text_holder(struct RString *str)
{
    struct RString *holder = mrb_str_ptr(mrb_str_new(mrb, NULL, 0));
    uint32_t type = str->flags & MRB_STR_TYPE_MASK;
    holder->as.heap = str->as.heap;
    RSTR_SET_TYPE(holder, NORMAL);
    holder->flags |= type;
    holder->frozen = 1;
    if (type == MRB_STR_FSHARED) mrb_field_write_barrier(mrb, (struct RBasic *)holder, (struct RBasic *)holder->as.heap.aux.fshared);
    return holder;
}

int
side_text_leave(word v)
{
    struct RString *str = mrb_str_ptr(value(v));
    if (RSTR_EMBED_P(str) || (!RSTR_SHARED_P(str) && !RSTR_FSHARED_P(str))) return 0;
    if (RSTR_SHARED_P(str)) text_holder(str);
    RSTR_SET_TYPE(str, EMBED);
    RSTR_SET_EMBED_LEN(str, 0);
    return 1;
}

void
side_text_share(word v, word from, long skipped, const struct bytes *bytes)
{
    struct RString *str = mrb_str_ptr(value(v)), *whole = mrb_str_ptr(value(from)), *holder;
    int arena = mrb_gc_arena_save(mrb);
    char *place = whole->as.heap.ptr + skipped;
    if (RSTR_FSHARED_P(whole)) holder = whole->as.heap.aux.fshared;
    else {
        holder = text_holder(whole);
        RSTR_SET_TYPE(whole, FSHARED);
        whole->as.heap.aux.fshared = holder;
        mrb_field_write_barrier(mrb, (struct RBasic *)whole, (struct RBasic *)holder);
    }
    side_text_leave(v);
    RSTR_SET_TYPE(str, FSHARED);
    str->as.heap.ptr = place;
    str->as.heap.len = bytes->length;
    str->as.heap.aux.fshared = holder;
    mrb_field_write_barrier(mrb, (struct RBasic *)str, (struct RBasic *)holder);
    text_marks(str, bytes);
    mrb_gc_arena_restore(mrb, arena);
}

void
side_text_adopt(word v, const struct bytes *bytes)
{
    struct RString *str = mrb_str_ptr(value(v));
    side_text_leave(v);
    RSTR_SET_TYPE(str, NORMAL);
    str->as.heap.ptr = bytes->place;
    str->as.heap.len = bytes->length;
    str->as.heap.aux.capa = bytes->room;
    text_marks(str, bytes);
}

void
side_text_copy(word v, const struct bytes *bytes)
{
    struct bytes copy = *bytes;
    size_t room;
    copy.place = text_room(bytes->place, bytes->length, &room);
    copy.room = room;
    side_text_adopt(v, &copy);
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

void
side_list_length(word v, long length)
{
    struct RArray *ary = mrb_ary_ptr(value(v));
    unsigned int frozen = ary->frozen;
    if (length == ARY_LEN(ary)) return;
    ary->frozen = 0;
    mrb_ary_resize(mrb, value(v), length);
    ary->frozen = frozen;
}

void
side_list_put(word v, long place, const word *values, long count)
{
    struct RArray *ary = mrb_ary_ptr(value(v));
    unsigned int frozen = ary->frozen;
    long i;
    ary->frozen = 0;
    mrb_ary_modify(mrb, ary);
    ary->frozen = frozen;
    for (i = 0; i < count; i++) ARY_PTR(ary)[place + i] = value(values[i]);
    mrb_write_barrier(mrb, (struct RBasic *)ary);
}

size_t side_integer_bytes(word v, uint8_t *bytes, size_t length, int *sign) { return mrb_integer_to_bytes(mrb, value(v), bytes, length, sign); }
word side_integer_new(const uint8_t *bytes, size_t length, int sign) { return kept(mrb_integer_from_bytes(mrb, bytes, length, sign)); }

static mrb_value
pass(mrb_value self, uint32_t name, long argc, const word *argv, mrb_value words, mrb_value block)
{
    static mrb_value way;
    static int made;
    mrb_value list[5] = {self, mrb_symbol_value(name), mrb_ary_new_from_values(mrb, argc, LIST(argv)), words, block};
    if (!made) {
        way = mrb_load_string(mrb, "->(a, b, c, d, e) { a.__send__(b, *c, **d, &e) }");
        if (mrb->exc) mrb_exc_raise(mrb, mrb_obj_value(mrb->exc));
        mrb_gc_register(mrb, way);
        made = 1;
    }
    return mrb_yield_argv(mrb, way, 5, list);
}

word
side_send(word self, uint32_t name, long argc, const word *argv, word block, int keywords)
{
    mrb_value given = value(block);
    if (keywords && argc > 0 && mrb_hash_p(value(argv[argc - 1]))) {
        if (!mrb_nil_p(given)) return kept(pass(value(self), name, argc - 1, argv, value(argv[argc - 1]), given));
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
    mrb_static_assert(sizeof(struct guard) <= sizeof(long) * 58);
    guard->outer = mrb->jmp;
    guard->level = mrb->c->ci - mrb->c->cibase;
    mrb->jmp = &guard->place;
    return guard->place.impl;
}

struct unwinding {
    ptrdiff_t high;
    mrb_value error;
};

static mrb_value
unwind_body(mrb_state *state, void *data)
{
    struct unwinding *unwinding = data;
    mrb->c->ci = mrb->c->cibase + unwinding->high;
    mrb_exc_raise(mrb, unwinding->error);
    return mrb_nil_value();
}

static void
unwind(ptrdiff_t level, mrb_value error)
{
    struct unwinding unwinding = {mrb->c->ci - mrb->c->cibase, error};
    mrb_bool failed;
    if (unwinding.high <= level) return;
    mrb->c->ci = mrb->c->cibase + level;
    mrb_protect_error(mrb, unwind_body, &unwinding, &failed);
}

word
side_unguard(void *room)
{
    struct guard *guard = room;
    mrb_value error = mrb->exc ? mrb_obj_value(mrb->exc) : mrb_nil_value();
    mrb->exc = NULL;
    mrb->jmp = guard->outer;
    kept(error);
    unwind(guard->level, error);
    return error.w;
}


static void (*finishing)(void);
static int final_status;

static void finish_body(mrb_state *state) { finishing(); }

void
side_finish(void (*body)(void))
{
    finishing = body;
    mrb_state_atexit(mrb, finish_body);
}

static void
status_leave(void)
{
    fflush(NULL);
    _exit(final_status);
}

void
side_status(int status)
{
    final_status = status;
    atexit(status_leave);
}

void
side_ending(word v, int status)
{
    mrb_exc_ptr(value(v))->flags |= MRB_EXC_EXIT;
    mrb_iv_set(mrb, value(v), mrb_intern_lit(mrb, "@status"), mrb_int_value(mrb, status));
}

void side_raise(word v) { mrb_exc_raise(mrb, value(v)); }
static struct lent { struct mrb_context *context; struct RObject *error; struct lent *next; } *lents;

void
side_error_lend(word v)
{
    struct RObject *given = mrb_exception_p(value(v)) ? mrb_obj_ptr(value(v)) : NULL;
    struct lent **place = &lents, *held;
    while (*place && (*place)->context != mrb->c) place = &(*place)->next;
    held = *place;
    if (!held && !given) return;
    if (mrb->c->errinfo && (!held || mrb->c->errinfo != held->error)) return;
    mrb->c->errinfo = given;
    if (held && held->error == given) return;
    if (given) mrb_gc_register(mrb, mrb_obj_value(given));
    if (held) mrb_gc_unregister(mrb, mrb_obj_value(held->error));
    if (!held) {
        held = *place = mrb_malloc_simple(mrb, sizeof(struct lent));
        if (!held) side_no_memory();
        held->context = mrb->c;
        held->next = NULL;
    }
    held->error = given;
    if (given) return;
    *place = held->next;
    mrb_free(mrb, held);
}

void side_raise_named(const char *klass, const char *text) { mrb_raise(mrb, mrb_class_get(mrb, klass), text); }
void side_argument_count(long given, int least, int most) { mrb_argnum_error(mrb, given, least, most); }
void side_no_memory(void) { mrb_exc_raise(mrb, mrb_obj_value(mrb->nomem_err)); }
word side_error_new(void) { return kept(mrb_obj_value(mrb_obj_alloc(mrb, MRB_TT_EXCEPTION, mrb->eException_class))); }
word side_top(void) { return mrb_top_self(mrb).w; }

void *side_allocate(size_t size) { return mrb_malloc_simple(mrb, size); }
void *side_reallocate(void *place, size_t size) { return mrb_realloc_simple(mrb, place, size); }
void side_release(void *place) { mrb_free(mrb, place); }
void side_barrier(word v) { mrb_write_barrier(mrb, mrb_basic_ptr(value(v))); }
#define STRAND_ROOM ((size_t)1 << 22)

struct strand {
    ucontext_t here, back;
    char *stack;
    mrb_value fiber, given, told;
    void (*begin)(void (*)(void *), void *, word);
    struct strand *outer, *next, **place;
    struct stack *parked;
    struct mrb_jmpbuf *jmp;
    struct RBasic **arena;
    int capacity, index, ended, failed, keywords;
};

static struct strand *strand, *strands;

void
side_strands_renew(void)
{
    struct strand *held;
    for (held = strands; held; held = held->next) if (held->parked) far_stack_renew(held->parked);
}

static void
strands_gather(void)
{
    struct strand *held;
    for (held = strands; held; held = held->next) {
        const word *words = NULL;
        long count = held->parked ? far_stack(held->parked, &words) : 0;
        int arena = mrb_gc_arena_save(mrb);
        mrb_iv_set(mrb, held->fiber, mrb_intern_lit(mrb, "__stack__"), mrb_ary_new_from_values(mrb, count, LIST(words)));
        mrb_gc_arena_restore(mrb, arena);
    }
}

static struct { word from, to; } *spans;
static long span_count, span_room;
static int stopped;
static char *ceiling;

#define LEAST_GROWTH ((size_t)1 << 24)
#define STRAND_COST ((size_t)1 << 16)

static void
ceiling_set(void)
{
    struct mallinfo2 held = mallinfo2();
    size_t growth = held.uordblks > held.fordblks ? held.uordblks - held.fordblks : 0;
    ceiling = (char *)sbrk(0) + (growth > LEAST_GROWTH ? growth : LEAST_GROWTH);
}

static int
span_step(mrb_state *state, struct RBasic *at, void *data)
{
    word from = (word)at, to = from + mrb_objspace_page_slot_size();
    if (span_count && spans[span_count - 1].to == from) spans[span_count - 1].to = to;
    else {
        if (span_count == span_room) spans = realloc(spans, (span_room = span_room * 2 + 256) * sizeof(*spans));
        spans[span_count].from = from;
        spans[span_count++].to = to;
    }
    return MRB_EACH_OBJ_OK;
}

static int span_order(const void *one, const void *two) { word a = *(const word *)one, b = *(const word *)two; return (a > b) - (a < b); }

void
side_spans(void)
{
    span_count = 0;
    mrb_objspace_each_objects(mrb, span_step, NULL);
    qsort(spans, span_count, sizeof(*spans), span_order);
}

int
side_within(word v)
{
    long low = 0, high = span_count, middle;
    while (low < high) {
        middle = (low + high) / 2;
        if (spans[middle].from <= v) low = middle + 1;
        else high = middle;
    }
    return low && v < spans[low - 1].to && (v - spans[low - 1].from) % mrb_objspace_page_slot_size() == 0 && ((struct RBasic *)v)->tt != MRB_TT_FREE;
}

int side_dead(word v) { return !side_within(v) && mrb_object_dead_p(mrb, mrb_basic_ptr(value(v))); }

void
side_collect(const word *words, long count)
{
    int held = mrb->gc.arena_idx;
    for (; count > 0; count--) mrb_gc_protect(mrb, value(*words++));
    strands_gather();
    span_count = 0;
    mrb->gc.disabled = FALSE;
    mrb_full_gc(mrb);
    mrb->gc.disabled = TRUE;
    side_spans();
    mrb_gc_arena_restore(mrb, held);
    ceiling_set();
}

static int overdue(void) { return (char *)sbrk(0) > ceiling && !stopped; }

int
side_collect_stop(int stop)
{
    int held = stopped;
    if (stop >= 0) stopped = stop;
    return held;
}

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

int
side_arity(word klass, uint32_t name)
{
    struct RClass *home = KLASS(klass);
    mrb_method_t method = mrb_method_search_vm(mrb, &home, name);
    return MRB_METHOD_UNDEF_P(method) || !MRB_METHOD_PROC_P(method) ? -1 : (int)mrb_proc_arity(MRB_METHOD_PROC(method));
}

static mrb_value method_entry(mrb_state *state, mrb_value self);

int
side_method(word klass, uint32_t name, void **body, word *home)
{
    struct RClass *place = KLASS(klass);
    mrb_method_t method = mrb_method_search_vm(mrb, &place, name);
    if (MRB_METHOD_UNDEF_P(method)) return 0;
    *home = klass_word(place->tt == MRB_TT_ICLASS ? place->c : place);
    *body = NULL;
    if (MRB_METHOD_PROC_P(method)) {
        struct RProc *proc = (struct RProc *)MRB_METHOD_PROC(method);
        if (MRB_PROC_CFUNC_P(proc) && MRB_PROC_CFUNC(proc) == method_entry) *body = (void *)(uintptr_t)mrb_integer(MRB_PROC_ENV(proc)->stack[0]);
    }
    return 1;
}

static struct native { struct native *next; mrb_sym name; void *body; int argc; } *natives[256];
static struct RObject *unset;

void
side_native_add(const char *name, void *body, int argc)
{
    struct native *native = malloc(sizeof(struct native));
    native->name = mrb_intern_cstr(mrb, name);
    native->body = body;
    native->argc = argc;
    native->next = natives[native->name % 256];
    natives[native->name % 256] = native;
}

static mrb_value
native_entry(mrb_state *state, mrb_value self)
{
    struct call call = {0};
    struct native *native;
    mrb_value *argv, block, given[16], own;
    mrb_int argc, i;
    mrb_sym name;
    mrb_get_args(mrb, "no*&", &name, &own, &argv, &argc, &block);
    for (native = natives[name % 256]; native && native->name != name; native = native->next) ;
    if (!native || argc > 16) mrb_raisef(mrb, mrb_class_get(mrb, "NotImplementedError"), "%n is not on PicoRuby", name);
    for (i = 0; i < argc; i++) given[i] = mrb_object_p(argv[i]) && mrb_obj_ptr(argv[i]) == unset ? mrb_undef_value() : argv[i];
    call.native = 1;
    call.body = native->body;
    call.name = mrb->c->ci[-1].mid;
    call.home = klass_word(mrb_vm_ci_target_class(mrb->c->ci - 1));
    call.self = own.w;
    call.given = block.w;
    call.argc = argc;
    call.argv = (const word *)given;
    return value(far_call(&call));
}

static mrb_value
alias_entry(mrb_state *state, mrb_value self)
{
    mrb_sym made, from;
    mrb_get_args(mrb, "nn", &made, &from);
    far_alias(made, from);
    return mrb_nil_value();
}

static mrb_value unset_entry(mrb_state *state, mrb_value self) { return mrb_obj_value(unset); }

static mrb_value method_entry(mrb_state *state, mrb_value self);

static struct cover { struct RClass *klass; mrb_sym name; mrb_method_t method; } *covers;
static int cover_count;

static const mrb_value *
made_here(mrb_method_t method)
{
    struct RProc *proc = MRB_METHOD_UNDEF_P(method) || MRB_METHOD_FUNC_P(method) ? NULL : MRB_METHOD_PROC(method);
    return proc && MRB_PROC_CFUNC_P(proc) && MRB_PROC_CFUNC(proc) == method_entry ? MRB_PROC_ENV(proc)->stack : NULL;
}

struct uncovering {
    struct RClass *klass;
    int (*hides)(word, uint32_t, void *);
};

static int
cover_note(mrb_state *state, mrb_sym name, mrb_method_t method, void *data)
{
    struct uncovering *given = data;
    struct RClass *home = given->klass->super;
    const mrb_value *env;
    if (MRB_METHOD_UNDEF_P(method) || MRB_METHOD_VISIBILITY(method) != MRB_METHOD_PUBLIC_FL || made_here(method)) return 0;
    if (!(env = made_here(mrb_method_search_vm(state, &home, name))) || !given->hides(mrb_obj_value(given->klass).w, name, (void *)(uintptr_t)mrb_integer(env[0]))) return 0;
    covers = realloc(covers, (cover_count + 1) * sizeof(*covers));
    covers[cover_count++] = (struct cover){given->klass, name, method};
    return 0;
}

void
side_cover(word klass, int (*hides)(word, uint32_t, void *))
{
    struct uncovering given = {KLASS(klass), hides};
    mrb_mt_foreach(mrb, given.klass, cover_note, &given);
}

static void
cover_keep(struct RClass *klass, mrb_sym name)
{
    int i;
    for (i = 0; i < cover_count; i++) if (covers[i].klass == klass && covers[i].name == name) covers[i].klass = NULL;
}

void
side_uncover(void)
{
    int i;
    for (i = 0; i < cover_count; i++) {
        struct RClass *home = covers[i].klass;
        mrb_method_t method;
        if (!home) continue;
        method = mrb_method_search_vm(mrb, &home, covers[i].name);
        if (home == covers[i].klass && method.flags == covers[i].method.flags && method.as.proc == covers[i].method.as.proc) mrb_remove_method(mrb, home, covers[i].name);
    }
    free(covers);
    covers = NULL;
    cover_count = 0;
}

static int (*mixes)(word);

void side_mixes(int (*ask)(word)) { mixes = ask; }

static mrb_value
held_entry(mrb_state *state, mrb_value self)
{
    mrb_sym name;
    mrb_bool single, works = FALSE;
    mrb_value own;
    word home;
    mrb_get_args(mrb, "onb|b", &own, &name, &single, &works);
    home = single ? mrb_singleton_class(mrb, own).w : own.w;
    if (!side_defined_here(home, name) || (works && mixes(own.w))) return mrb_false_value();
    if (!single) cover_keep(mrb_class_ptr(own), name);
    return mrb_true_value();
}

static void
natives_begin(void)
{
    mrb_value door = mrb_obj_new(mrb, mrb->object_class, 0, NULL);
    unset = mrb_obj_ptr(mrb_obj_new(mrb, mrb->object_class, 0, NULL));
    mrb_gc_register(mrb, mrb_obj_value(unset));
    mrb_define_singleton_method(mrb, mrb_obj_ptr(door), "__native", native_entry, MRB_ARGS_ANY());
    mrb_define_singleton_method(mrb, mrb_obj_ptr(door), "__unset", unset_entry, MRB_ARGS_NONE());
    mrb_define_singleton_method(mrb, mrb_obj_ptr(door), "__held", held_entry, MRB_ARGS_ARG(3, 1));
    mrb_define_singleton_method(mrb, mrb_obj_ptr(door), "__alias", alias_entry, MRB_ARGS_REQ(2));
    mrb_gv_set(mrb, mrb_intern_cstr(mrb, "$__core"), door);
}

static const mrb_irep **passing;
static size_t passing_room, passing_count;

static int
passes(const mrb_irep *irep)
{
    size_t place;
    if (!passing_count) return 0;
    for (place = ((uintptr_t)irep >> 4) % passing_room; passing[place]; place = (place + 1) % passing_room) if (passing[place] == irep) return 1;
    return 0;
}

static void
pass_add(const mrb_irep *irep)
{
    size_t place;
    if (passes(irep)) return;
    if (passing_count * 2 >= passing_room) {
        const mrb_irep **was = passing;
        size_t room = passing_room, i;
        passing_room = room * 2 + 1021;
        passing = calloc(passing_room, sizeof(*passing));
        passing_count = 0;
        for (i = 0; i < room; i++) if (was[i]) pass_add(was[i]);
        free(was);
    }
    for (place = ((uintptr_t)irep >> 4) % passing_room; passing[place]; place = (place + 1) % passing_room) ;
    passing[place] = irep;
    passing_count++;
}

int
side_pass(word v, uint32_t name)
{
    const struct RProc *proc;
    const mrb_irep *irep;
    uint32_t held;
    if (name) {
        struct RClass *place = KLASS(v);
        mrb_method_t method = mrb_method_search_vm(mrb, &place, name);
        if (MRB_METHOD_UNDEF_P(method)) return -1;
        if ((place->tt == MRB_TT_ICLASS ? place->c : place) != KLASS(v) || !MRB_METHOD_PROC_P(method)) return 0;
        proc = MRB_METHOD_PROC(method);
    }
    else proc = mrb_proc_ptr(value(v));
    if (MRB_PROC_CFUNC_P(proc)) return 0;
    if (MRB_PROC_ALIAS_P(proc)) proc = proc->upper;
    irep = proc->body.irep;
    if (irep->iseq[0] != OP_ENTER) return 0;
    held = mrb_decode_insn(irep->iseq).a;
    if (!MRB_ASPEC_REST(held) || MRB_ASPEC_POST(held) || MRB_ASPEC_KEY(held) || MRB_ASPEC_KDICT(held)) return 0;
    if (!passes(irep)) mrb_irep_incref(mrb, (mrb_irep *)irep);
    pass_add(irep);
    return 1;
}

static int
unpass(mrb_callinfo *ci, int keyed)
{
    mrb_value list = ci->stack[1], hash, block = ci->stack[2];
    mrb_int count;
    if (!mrb_array_p(list) || !(count = RARRAY_LEN(list)) || !mrb_hash_p(hash = RARRAY_PTR(list)[count - 1]) || !far_passed(hash.w)) return 0;
    mrb_gc_protect(mrb, block);
    hash = mrb_hash_dup(mrb, hash);
    list = mrb_ary_new_from_values(mrb, count - 1, RARRAY_PTR(list));
    ci = mrb->c->ci;
    if (!mrb_hash_empty_p(mrb, hash)) {
        if (!keyed) mrb_ary_push(mrb, list, hash);
        else {
            ci->stack[3] = block;
            ci->stack[2] = hash;
            ci->kw = TRUE;
        }
    }
    ci->stack[1] = list;
    return 1;
}

static void choose(void);
static void over(void);

static void
pass_step(mrb_state *state, const mrb_irep *irep, const mrb_code *pc, mrb_value *regs)
{
    mrb_callinfo *ci;
    uint32_t held;
    int keyed;
    if (pc != irep->iseq) {
        if (__builtin_expect(overdue(), 0)) far_collect();
    }
    else {
        ci = mrb->c->ci;
        if (ci->cci && ci > mrb->c->cibase && MRB_CI_GIVEN_CLASS_P(ci - 1) && mrb_vm_ci_target_class(ci) == mrb_vm_ci_target_class(ci - 1)) {
            MRB_CI_SET_VISIBILITY_BREAK(ci);
            MRB_CI_SET_GIVEN_CLASS(ci);
        }
    }
    if (__builtin_expect(mrb->c->ci == mrb->c->cibase, 0) && MADE_ENDS(*pc)) over();
    if (__builtin_expect(*pc != OP_ENTER, 1)) return;
    ci = mrb->c->ci;
    if (__builtin_expect(!ci->kw && ci->n != PACKED, 1)) return;
    held = mrb_decode_insn(pc).a;
    keyed = MRB_ASPEC_KEY(held) || MRB_ASPEC_KDICT(held);
    if (!ci->kw) {
        if (!passes(irep)) unpass(ci, keyed);
    }
    else if (!keyed && passes(irep)) {
        int place = mrb_ci_bidx(ci) - 1;
        mrb_value hash = ci->stack[place];
        if (!mrb_hash_p(hash) || mrb_hash_empty_p(mrb, hash)) return;
        hash = mrb_hash_dup(mrb, hash);
        ci->stack[place] = hash;
        far_pass(hash.w);
    }
}

void side_passes(void) { mrb->code_fetch_hook = pass_step; }

static struct pair { struct pair *next; const mrb_irep *irep; int (*teller)(void); } *paired;

void
side_pair_note(word home, uint32_t name, int (*teller)(void))
{
    struct RClass *place = KLASS(home);
    mrb_method_t method = mrb_method_search_vm(mrb, &place, name);
    const struct RProc *proc = MRB_METHOD_UNDEF_P(method) || !MRB_METHOD_PROC_P(method) ? NULL : MRB_METHOD_PROC(method);
    struct pair *pair;
    while (proc && MRB_PROC_ALIAS_P(proc)) proc = proc->upper;
    if (!proc || MRB_PROC_CFUNC_P(proc)) return;
    pair = malloc(sizeof(struct pair));
    *pair = (struct pair){paired, proc->body.irep, teller};
    paired = pair;
}

static int
pair_apart(const mrb_callinfo *ci)
{
    const struct RProc *from = ci > mrb->c->cibase ? ci[-1].proc : NULL;
    const struct pair *pair;
    mrb_value block = mrb_obj_value((void *)ci->proc);
    int marks;
    if (!from || MRB_PROC_CFUNC_P(from)) return 0;
    for (pair = paired; pair && pair->irep != from->body.irep; pair = pair->next) ;
    if (!pair) return 0;
    marks = side_block_marks(block.w, 0);
    if (!(marks & BLOCK_ASKED)) marks = side_block_marks(block.w, BLOCK_ASKED | (far_asks(pair->teller, block.w) ? BLOCK_APART : 0));
    return marks & BLOCK_APART;
}

static mrb_value
enter(struct call *call, mrb_value self)
{
    mrb_value *argv, block = mrb_nil_value();
    mrb_int argc;
    mrb_callinfo *ci = mrb->c->ci;
    choose();
    if (ci->n == PACKED && !ci->kw) unpass(ci, 1);
    call->keywords = ci->kw && !mrb_hash_empty_p(mrb, ci->stack[mrb_ci_bidx(ci) - 1]);
    if (!call->block) mrb_get_args(mrb, "*&", &argv, &argc, &block);
    else mrb_get_args(mrb, "*", &argv, &argc);
    if (call->block && ci->blk) block = mrb_obj_value(ci->blk);
    if (!call->block && call->arity >= 0 && argc != call->arity) mrb_argnum_error(mrb, argc, call->arity, call->arity);
    if (call->block && argc == 1 && mrb_array_p(*argv) && pair_apart(ci)) {
        mrb_value whole = *argv;
        argc = RARRAY_LEN(whole);
        argv = RARRAY_PTR(whole);
    }
    call->self = self.w;
    call->given = block.w;
    call->argc = argc;
    call->argv = (const word *)argv;
    return value(far_call(call));
}

struct literal {
    const mrb_code *at;
    mrb_irep *irep;
    long next;
};

struct step {
    int op, at;
    const char *name;
    int may;
};

static const struct step made_steps[] = { MADE_LITERALS };
static mrb_sym step_names[sizeof(made_steps) / sizeof(made_steps[0])];
union longest {
#define OPCODE(name, given) char name[2 + 3 * (sizeof(#given) - 1)];
#include <mruby/ops.h>
#undef OPCODE
};
static struct literal *literals;
static long literal_lines[1 << 10], literal_count, literal_room, literal_spare = -1;
static mrb_value literal_values;

static int
literal_written(const mrb_irep *irep, const mrb_code *end, long first, long last)
{
    const mrb_code *from, *pc;
    long i;
    for (from = end - 1; from >= irep->iseq && end - from <= (last - first) * (long)sizeof(union longest); from--) {
        for (pc = from, i = first; i < last && pc < end; i++) {
            struct mrb_insn_data one = mrb_decode_insn(pc);
            uint32_t given = made_steps[i].at == 0 ? one.a : made_steps[i].at == 1 ? one.b : one.c;
            if (one.insn == made_steps[i].op && (!made_steps[i].name || irep->syms[given] == step_names[i])) pc = one.next;
            else if (!made_steps[i].may) break;
        }
        if (i == last && pc == end) return 1;
    }
    return 0;
}

static long *literal_line(const mrb_code *at) { return &literal_lines[((uintptr_t)at * 2654435761UL >> 12) % (sizeof(literal_lines) / sizeof(literal_lines[0]))]; }

static int
literal_kept(const mrb_code *at, mrb_value *made)
{
    long place;
    for (place = *literal_line(at); place >= 0; place = literals[place].next) {
        if (literals[place].at != at) continue;
        *made = RARRAY_PTR(literal_values)[place];
        return 1;
    }
    return 0;
}

static void
literal_keep(mrb_irep *irep, const mrb_code *at, mrb_value made)
{
    long place = literal_spare, *line = literal_line(at);
    mrb_obj_freeze(mrb, made);
    mrb_irep_incref(mrb, irep);
    if (place >= 0) literal_spare = literals[place].next;
    else {
        if (literal_count == literal_room) literals = realloc(literals, (literal_room = literal_room * 2 + 64) * sizeof(*literals));
        place = literal_count++;
    }
    literals[place] = (struct literal){at, irep, *line};
    *line = place;
    mrb_ary_set(mrb, literal_values, place, made);
}

void
side_literals_drop(void)
{
    size_t i;
    for (i = 0; i < sizeof(literal_lines) / sizeof(literal_lines[0]); i++) {
        long *line = &literal_lines[i];
        while (*line >= 0) {
            long place = *line;
            struct literal *literal = &literals[place];
            if (literal->irep->flags & MRB_IREP_NO_FREE || literal->irep->refcnt > 1) {
                line = &literal->next;
                continue;
            }
            *line = literal->next;
            mrb_ary_set(mrb, literal_values, place, mrb_nil_value());
            mrb_irep_decref(mrb, literal->irep);
            literal->next = literal_spare;
            literal_spare = place;
        }
    }
}

static mrb_irep *
literal_at(mrb_callinfo *ci, mrb_value self)
{
    const struct RProc *around;
    long first = 0, last;
    if (ci == mrb->c->cibase || ci->kw || !mrb_class_p(self)) return NULL;
    for (last = 0; ; last++) {
        if (last == sizeof(made_steps) / sizeof(made_steps[0])) return NULL;
        if (made_steps[last].op >= 0) continue;
        if (step_names[last - 1] == ci->mid) break;
        first = last + 1;
    }
    around = ci[-1].proc;
    if (!around || MRB_PROC_CFUNC_P(around) || !literal_written(around->body.irep, ci[-1].pc, first, last)) return NULL;
    return (mrb_irep *)around->body.irep;
}

static void
literals_open(void)
{
    size_t i;
    for (i = 0; i < sizeof(made_steps) / sizeof(made_steps[0]); i++) step_names[i] = made_steps[i].name ? mrb_intern_cstr(mrb, made_steps[i].name) : 0;
    for (i = 0; i < sizeof(literal_lines) / sizeof(literal_lines[0]); i++) literal_lines[i] = -1;
    literal_values = mrb_ary_new(mrb);
    mrb_gc_register(mrb, literal_values);
}

static mrb_value
method_entry(mrb_state *state, mrb_value self)
{
    struct call call = {0};
    mrb_irep *irep = literal_at(mrb->c->ci, self);
    const mrb_code *at = irep ? mrb->c->ci[-1].pc : NULL;
    mrb_value made;
    if (irep && literal_kept(at, &made)) return made;
    call.home = klass_word(mrb_vm_ci_target_class(mrb->c->ci));
    call.body = (void *)(uintptr_t)mrb_integer(mrb_proc_cfunc_env_get(mrb, 0));
    call.arity = (int)mrb_integer(mrb_proc_cfunc_env_get(mrb, 1));
    call.name = mrb_symbol(mrb_proc_cfunc_env_get(mrb, 2));
    call.index = mrb_integer(mrb_proc_cfunc_env_get(mrb, 3));
    made = enter(&call, self);
    if (irep && !mrb_immediate_p(made)) literal_keep(irep, at, made);
    return made;
}

static mrb_value
block_entry(mrb_state *state, mrb_value self)
{
    struct call call = {0};
    mrb_value result;
    call.home = mrb_nil_value().w;
    call.body = (void *)(uintptr_t)mrb_integer(mrb_proc_cfunc_env_get(mrb, 0));
    call.extra = mrb_proc_cfunc_env_get(mrb, 1).w;
    call.name = mrb_symbol(mrb_proc_cfunc_env_get(mrb, 2));
    call.outer = mrb_proc_cfunc_env_get(mrb, 3).w;
    call.block = 1;
    call.arity = -1;
    result = enter(&call, self);
    if (call.changed) {
        struct REnv *env = MRB_PROC_ENV(mrb->c->ci->proc);
        env->stack[1] = value(call.extra);
        mrb_write_barrier(mrb, (struct RBasic *)env);
    }
    return result;
}

static int
counted_most(mrb_aspec asked)
{
    mrb_aspec held = mrb_proc_decompress_caspec(mrb_proc_compress_aspec(asked));
    return MRB_ASPEC_REQ(held) + MRB_ASPEC_OPT(held);
}

void
side_define(word klass, uint32_t name, void *body, int arity, enum access access, long index)
{
    mrb_value env[4];
    struct RProc *proc;
    mrb_method_t method;
    env[0] = mrb_int_value(mrb, (mrb_int)(uintptr_t)body);
    env[1] = mrb_fixnum_value(arity);
    env[2] = mrb_symbol_value(name);
    env[3] = mrb_fixnum_value(index);
    proc = mrb_proc_new_cfunc_with_env(mrb, method_entry, 4, env);
    if (arity >= 0) {
        int first = arity < counted_most(MRB_ARGS_REQ(31)) ? arity : counted_most(MRB_ARGS_REQ(31));
        mrb_aspec asked = MRB_ARGS_REQ(first) | MRB_ARGS_POST(arity - first);
        if (mrb_proc_decompress_caspec(mrb_proc_compress_aspec(asked)) == asked) mrb_proc_set_cfunc_aspec(proc, asked);
    }
    MRB_METHOD_FROM_PROC(method, proc);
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
side_block(void *body, word extra, uint32_t name, word given)
{
    mrb_value env[7];
    env[0] = mrb_int_value(mrb, (mrb_int)(uintptr_t)body);
    env[1] = value(extra);
    env[2] = mrb_symbol_value(name);
    env[3] = value(given);
    env[4] = mrb_fixnum_value(0);
    env[5] = mrb_fixnum_value(-1);
    env[6] = mrb_fixnum_value(0);
    return kept(mrb_obj_value(mrb_proc_new_cfunc_with_env(mrb, block_entry, 7, env)));
}

int
side_block_marks(word block, int more)
{
    struct RProc *proc = mrb_proc_ptr(value(block));
    mrb_value *marks;
    if (!MRB_PROC_CFUNC_P(proc) || MRB_PROC_ALIAS_P(proc) || proc->body.func != block_entry) return 0;
    marks = &MRB_PROC_ENV(proc)->stack[6];
    *marks = mrb_fixnum_value(mrb_fixnum(*marks) | more);
    return (int)mrb_fixnum(*marks) | BLOCK_OWN;
}

void
side_block_count(word block, int least, int most, int strict)
{
    struct RProc *proc = mrb_proc_ptr(value(block));
    struct REnv *env = MRB_PROC_ENV(proc);
    env->stack[4] = mrb_fixnum_value(least);
    env->stack[5] = mrb_fixnum_value(most);
    if (!strict) return;
    proc->flags |= MRB_PROC_STRICT;
    if (least <= counted_most(MRB_ARGS_REQ(31)) && most - least <= counted_most(MRB_ARGS_OPT(31))) mrb_proc_set_cfunc_aspec(proc, MRB_ARGS_REQ(least) | (most < 0 ? MRB_ARGS_REST() : MRB_ARGS_OPT(most - least)));
}

int side_block_p(word v) { return mrb_proc_p(value(v)); }

word
side_super(word home_word, word self, uint32_t name, long argc, const word *argv, word block, int keywords)
{
    struct RClass *place;
    char text[256];
    mrb_sym other;
    mrb_method_t method;
    if (mrb_nil_p(value(home_word))) side_raise_named("RuntimeError", "super called outside of method");
    place = KLASS(home_word);
    if (place->tt == MRB_TT_MODULE) for (place = mrb_class(mrb, value(self)); place && !(place->tt == MRB_TT_ICLASS && place->c == KLASS(home_word) && !(place->flags & MRB_FL_CLASS_IS_ORIGIN)); place = place->super) ;
    else MRB_CLASS_ORIGIN(place);
    if (!place || !(place = place->super)) side_raise_named("RuntimeError", "super called outside of method");
    method = mrb_method_search_vm(mrb, &place, name);
    if (MRB_METHOD_UNDEF_P(method)) mrb_raisef(mrb, mrb_class_get(mrb, "NoMethodError"), "super: no superclass method '%n'", name);
    if (place->tt == MRB_TT_ICLASS && !(place->flags & MRB_FL_CLASS_IS_ORIGIN)) place = place->c;
    snprintf(text, sizeof(text), "__up_%p_%s", (void *)place, mrb_sym_name(mrb, name));
    other = mrb_intern_cstr(mrb, text);
    if (!mrb_obj_respond_to(mrb, place, other)) mrb_alias_method(mrb, place, other, name);
    return side_send(self, other, argc, argv, block, keywords);
}

struct place { struct RClass *space; mrb_sym name; };

static mrb_value
place_read(mrb_state *state, void *room)
{
    struct place *place = room;
    return mrb_const_get(mrb, mrb_obj_value(place->space), place->name);
}

word
side_class_at(word outer, uint32_t name, word super, int module)
{
    struct RClass *space = mrb_nil_p(value(outer)) ? mrb->object_class : KLASS(outer), *base, *made;
    if (mrb_const_defined_at(mrb, mrb_obj_value(space), name)) {
        struct place place = {space, name};
        mrb_bool failed = FALSE;
        mrb_value held = mrb_protect_error(mrb, place_read, &place, &failed);
        if (!failed && (mrb_class_p(held) || mrb_module_p(held))) return kept(held);
        if (failed && mrb_const_defined_at(mrb, mrb_obj_value(space), name)) mrb_exc_raise(mrb, held);
        if (!failed) mrb_raisef(mrb, mrb_class_get(mrb, "TypeError"), "%n is not a %s", name, module ? "module" : "class");
    }
    base = mrb_nil_p(value(super)) ? mrb->object_class : KLASS(super);
    if (space == mrb->object_class) made = module ? mrb_define_module_id(mrb, name) : mrb_define_class_id(mrb, name, base);
    else made = module ? mrb_define_module_under_id(mrb, space, name) : mrb_define_class_under_id(mrb, space, name, base);
    return klass_word(made);
}

int
side_class_made(word klass)
{
    static const size_t places[] = { MADE_PLACES };
    static const enum mrb_vtype types[] = { MADE_TYPES };
    struct RClass *home;
    size_t i;
    for (home = KLASS(klass); home && home != mrb->object_class; home = home->super)
        for (i = 0; i < sizeof(places) / sizeof(*places); i++) if (*(struct RClass **)((char *)mrb + places[i]) == home) return 1;
    for (i = 0; i < sizeof(types) / sizeof(*types); i++) if (MRB_INSTANCE_TT(KLASS(klass)) == types[i]) return 1;
    return KLASS(klass) == mrb->object_class;
}

int side_foreign_p(word v) { return mrb_type(value(v)) == MRB_TT_CDATA && DATA_TYPE(value(v)) == &foreign_type; }

static int
method_note(mrb_state *state, mrb_sym name, mrb_method_t method, void *list)
{
    if (!MRB_METHOD_UNDEF_P(method)) mrb_ary_push(state, *(mrb_value *)list, mrb_symbol_value(name));
    return 0;
}

static void
methods_drop(struct RClass *home)
{
    mrb_value list = mrb_ary_new(mrb);
    mrb_int i;
    mrb_mt_foreach(mrb, home, method_note, &list);
    for (i = 0; i < RARRAY_LEN(list); i++) mrb_remove_method(mrb, home, mrb_symbol(RARRAY_PTR(list)[i]));
}

void
side_class_take(word klass, word super)
{
    struct RClass *home = KLASS(klass);
    if (!mrb_nil_p(value(super))) {
        struct RClass *above = KLASS(super), *own = mrb_class_ptr(mrb_singleton_class(mrb, value(klass))), *way = mrb_class_ptr(mrb_singleton_class(mrb, value(super)));
        mrb_mc_clear_by_class(mrb, home);
        mrb_mc_clear_by_class(mrb, own);
        home->super = above;
        own->super = way;
        above->flags |= MRB_FL_CLASS_IS_INHERITED;
        way->flags |= MRB_FL_CLASS_IS_INHERITED;
        mrb_field_write_barrier(mrb, (struct RBasic *)home, (struct RBasic *)above);
        mrb_field_write_barrier(mrb, (struct RBasic *)own, (struct RBasic *)way);
    }
    methods_drop(home);
    if (home->c->tt == MRB_TT_SCLASS) methods_drop(home->c);
    MRB_SET_INSTANCE_TT(home, MRB_TT_CDATA);
    MRB_DEFINE_ALLOCATOR(home);
}

int
side_block_range(word block, int *most)
{
    const struct RProc *proc = mrb_proc_ptr(value(block));
    const mrb_code *code;
    mrb_aspec told;
    int least;
    *most = -1;
    if (MRB_PROC_ALIAS_P(proc)) return 0;
    if (MRB_PROC_CFUNC_P(proc)) {
        if (proc->body.func != block_entry) return 0;
        *most = (int)mrb_fixnum(MRB_PROC_ENV(proc)->stack[5]);
        return (int)mrb_fixnum(MRB_PROC_ENV(proc)->stack[4]);
    }
    *most = 0;
    if (!proc->body.irep || !proc->body.irep->ilen) return 0;
    code = proc->body.irep->iseq;
    if (*code != OP_ENTER) return 0;
    told = mrb_decode_insn(code).a;
    least = MRB_ASPEC_REQ(told) + MRB_ASPEC_POST(told);
    *most = MRB_ASPEC_REST(told) ? -1 : least + MRB_ASPEC_OPT(told);
    return least;
}

int side_singleton_p(word klass) { return KLASS(klass)->tt == MRB_TT_SCLASS; }

word side_class_new(word super, int module) { return kept(mrb_obj_value(module ? mrb_module_new(mrb) : mrb_class_new(mrb, KLASS(super)))); }
word side_single(word v) { return kept(mrb_singleton_class(mrb, value(v))); }
word side_bearer(word klass) { return KLASS(klass)->tt == MRB_TT_SCLASS ? mrb_iv_get(mrb, value(klass), mrb_intern_lit(mrb, "__attached__")).w : klass; }
int
side_class_put(word object, word klass)
{
    struct RBasic *basic = mrb_basic_ptr(value(object));
    struct RClass *made = KLASS(klass);
    if (basic->c->tt == MRB_TT_SCLASS || made->tt != MRB_TT_CLASS) return 0;
    basic->c = made;
    mrb_field_write_barrier(mrb, basic, (struct RBasic *)made);
    return 1;
}

word
side_script(void)
{
    mrb_callinfo *ci;
    for (ci = mrb->c->ci; ci >= mrb->c->cibase; ci--) {
        const struct mrb_irep *irep;
        const char *file;
        if (!ci->proc || MRB_PROC_CFUNC_P(ci->proc) || !(irep = ci->proc->body.irep) || !ci->pc) continue;
        file = mrb_debug_get_filename(mrb, irep, ci->pc > irep->iseq ? ci->pc - irep->iseq - 1 : 0);
        return file && strncmp(file, "(eval", 5) ? kept(mrb_str_new_cstr(mrb, file)) : mrb_nil_value().w;
    }
    return mrb_nil_value().w;
}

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

static struct RClass *zone;
static struct RProc *scope;

void
side_zone_keep(uint32_t name, word v)
{
    mrb_const_set(mrb, mrb_obj_value(zone), name, value(v));
}

static int
zone_enter(mrb_state *state, struct RBasic *object, void *data)
{
    struct RProc *proc = (struct RProc *)object;
    if (object->tt != MRB_TT_PROC || proc == scope || MRB_PROC_CFUNC_P(proc) || MRB_PROC_ALIAS_P(proc)) return MRB_EACH_OBJ_OK;
    if (!proc->upper || proc->upper->upper || MRB_PROC_CFUNC_P(proc->upper)) return MRB_EACH_OBJ_OK;
    if (!scope->upper) scope->upper = proc->upper;
    proc->upper = scope;
    mrb_field_write_barrier(mrb, object, (struct RBasic *)scope);
    return MRB_EACH_OBJ_OK;
}

void
side_zone_open(void)
{
    zone = mrb_module_new(mrb);
    mrb_gc_register(mrb, mrb_obj_value(zone));
    scope = mrb_proc_new(mrb, NULL);
    mrb_gc_register(mrb, mrb_obj_value(scope));
    scope->upper = NULL;
    scope->flags = MRB_PROC_SCOPE | MRB_PROC_CREF;
    scope->e.target_class = zone;
    mrb_objspace_each_objects(mrb, zone_enter, NULL);
}

word side_variable(word v, uint32_t name) { return kept(mrb_iv_get(mrb, value(v), name)); }
int side_variable_p(word v, uint32_t name) { return mrb_iv_defined(mrb, value(v), name); }
void
side_variable_set(word v, uint32_t name, word held)
{
    struct RObject *object = mrb_obj_ptr(value(v));
    unsigned frozen = object->frozen;
    object->frozen = 0;
    mrb_iv_set(mrb, value(v), name, value(held));
    object->frozen = frozen;
}
word side_variable_remove(word v, uint32_t name) { return kept(mrb_iv_remove(mrb, value(v), name)); }

struct walking {
    int (*step)(uint32_t, word, void *);
    void *data;
};

static int
walking_step(mrb_state *state, mrb_sym name, mrb_value held, void *data)
{
    struct walking *walking = data;
    if (name == reading_name() || (!mrb_immediate_p(held) && !mrb_basic_ptr(held)->c)) return 0;
    return walking->step(name, held.w, walking->data);
}

void
side_variable_each(word v, int (*step)(uint32_t, word, void *), void *data)
{
    struct walking walking = {step, data};
    mrb_iv_foreach(mrb, value(v), walking_step, &walking);
}

void
side_variable_copy(word target, word source)
{
    int text = mrb_string_p(value(target)), reading = text ? reading_of(mrb_str_ptr(value(target))) : 0;
    mrb_iv_copy(mrb, value(target), value(source));
    if (text) reading_set(mrb_str_ptr(value(target)), reading);
}
word side_constant_missing(word space, uint32_t name) { return kept(mrb_const_missing(mrb, value(space), name)); }
word side_constant_get(word space, uint32_t name) { return kept(mrb_const_get(mrb, value(space), name)); }
int side_constant_p(word space, uint32_t name, int here) { return here ? mrb_const_defined_at(mrb, value(space), name) : mrb_const_defined(mrb, value(space), name); }

void side_constant_set(word space, uint32_t name, word held) { mrb_const_set(mrb, value(space), name, value(held)); }
int side_constant_late(word space, uint32_t name) { return !mrb_nil_p(mrb_autoload_path(mrb, KLASS(space), name, FALSE)); }
void side_constant_remove(word space, uint32_t name) { mrb_const_remove(mrb, value(space), name); }
word side_shared(word space, uint32_t name) { return kept(mrb_cv_get(mrb, value(space), name)); }
int side_shared_p(word space, uint32_t name) { return mrb_cv_defined(mrb, value(space), name); }
void side_shared_set(word space, uint32_t name, word held) { mrb_cv_set(mrb, value(space), name, value(held)); }
static int
script_read(FILE *file, struct script *script)
{
    size_t room = 0, part;
    do {
        if (script->length + 65 > room) script->text = realloc(script->text, room = room * 2 + 65536);
        part = fread(script->text + script->length, 1, room - script->length - 64, file);
        script->length += part;
    } while (part);
    return !ferror(file) && !(script->length >= 4 && !memcmp(script->text, "RITE", 4));
}

void
side_load(const char *path)
{
    mrb_ccontext *context = mrb_ccontext_new(mrb);
    FILE *file = fopen(path, "rb");
    struct script script = {0};
    struct RObject *error;
    mrb_ccontext_filename(mrb, context, path);
    context->capture_errors = TRUE;
    if (!file) mrb_sys_fail(mrb, path);
    if (script_read(file, &script)) {
        script_turn(mrb, &script);
        mrb_load_nstring_cxt(mrb, script.text, script.length, context);
    }
    else {
        rewind(file);
        mrb_load_detect_file_cxt(mrb, file, context);
    }
    free(script.text);
    fclose(file);
    mrb_ccontext_free(mrb, context);
    error = mrb->exc;
    mrb->exc = NULL;
    if (error) mrb_exc_raise(mrb, mrb_obj_value(error));
}

word side_global(uint32_t name) { return kept(mrb_gv_get(mrb, name)); }
word side_globals(void) { return kept(mrb_f_global_variables(mrb, mrb_top_self(mrb))); }
void side_global_set(uint32_t name, word held) { mrb_gv_set(mrb, name, value(held)); }

static struct bound { uint32_t name; void *read, *write; } bounds[256];

static mrb_value
bound_call(int place, void *body, int arity, mrb_value held)
{
    struct call call = {0};
    call.self = mrb_symbol_value(bounds[place].name).w;
    call.home = call.given = mrb_nil_value().w;
    call.body = body;
    call.arity = call.argc = arity;
    call.argv = (const word *)&held;
    return value(far_call(&call));
}

#define BOUND(n) \
    static mrb_value bound_read_##n(mrb_state *state) { return bound_call(0x##n, bounds[0x##n].read, 0, mrb_nil_value()); } \
    static void bound_write_##n(mrb_state *state, mrb_value held) { bound_call(0x##n, bounds[0x##n].write, 1, held); }
#define PAIR(n) { bound_read_##n, bound_write_##n },
#define SIXTEEN(each, n) each(n##0) each(n##1) each(n##2) each(n##3) each(n##4) each(n##5) each(n##6) each(n##7) each(n##8) each(n##9) each(n##a) each(n##b) each(n##c) each(n##d) each(n##e) each(n##f)
#define WHOLE(each) SIXTEEN(each, 0) SIXTEEN(each, 1) SIXTEEN(each, 2) SIXTEEN(each, 3) SIXTEEN(each, 4) SIXTEEN(each, 5) SIXTEEN(each, 6) SIXTEEN(each, 7) SIXTEEN(each, 8) SIXTEEN(each, 9) SIXTEEN(each, a) SIXTEEN(each, b) SIXTEEN(each, c) SIXTEEN(each, d) SIXTEEN(each, e) SIXTEEN(each, f)

WHOLE(BOUND)

static const struct { mrb_value (*read)(mrb_state *); void (*write)(mrb_state *, mrb_value); } pairs[] = { WHOLE(PAIR) };

int
side_global_bound(uint32_t name)
{
    int i;
    for (i = 0; i < 256 && bounds[i].name; i++) if (bounds[i].name == name) return 1;
    return 0;
}

void
side_global_bind(uint32_t name, void *read, void *write)
{
    int i = 0;
    while (i < 256 && bounds[i].name && bounds[i].name != name) i++;
    if (i == 256) mrb_raisef(mrb, mrb_class_get(mrb, "NotImplementedError"), "more than 256 global variables of C: %n", name);
    bounds[i] = (struct bound){ name, read, write };
    mrb_gv_define_virtual(mrb, name, pairs[i].read, pairs[i].write);
}

static void
strand_free(mrb_state *state, void *data)
{
    struct strand *held = data;
    if ((*held->place = held->next)) held->next->place = held->place;
    if (held->parked) far_stack_drop(held->parked);
    if (held->stack) munmap(held->stack, STRAND_ROOM);
    mrb_free(state, held->arena);
    mrb_free(state, held);
}

static const struct mrb_data_type strand_type = {"strand", strand_free};

static struct strand *
strand_of(mrb_value fiber)
{
    mrb_value held = mrb_iv_get(mrb, fiber, mrb_intern_lit(mrb, "__strand__"));
    return mrb_nil_p(held) ? NULL : DATA_PTR(held);
}

static struct strand *
strand_made(mrb_value fiber)
{
    struct RData *data = mrb_data_object_alloc(mrb, mrb->object_class, NULL, &strand_type);
    struct strand *made = mrb_calloc(mrb, 1, sizeof(*made));
    data->data = made;
    made->place = &strands;
    if ((made->next = strands)) strands->place = &made->next;
    strands = made;
    made->fiber = fiber;
    made->given = made->told = mrb_nil_value();
    mrb_iv_set(mrb, fiber, mrb_intern_lit(mrb, "__strand__"), mrb_obj_value(data));
    return made;
}

word
side_strand_new(word body)
{
    static mrb_value wrap;
    mrb_value fiber, inner, given = value(body);
    if (!mrb_test(wrap)) {
        wrap = mrb_load_string(mrb, "->(held) { ->(*given) { held.call(*given) } }");
        mrb_gc_register(mrb, wrap);
    }
    inner = mrb_funcall_argv(mrb, wrap, mrb_intern_lit(mrb, "call"), 1, &given);
    fiber = mrb_funcall_with_block(mrb, mrb_obj_value(mrb_class_get(mrb, "Fiber")), mrb_intern_lit(mrb, "new"), 0, NULL, inner);
    strand_made(fiber);
    return kept(fiber);
}

static void
strand_turn(struct strand *held, const char *name)
{
    mrb_gc *gc = &mrb->gc;
    mrb_value list = mrb_ary_new_capa(mrb, gc->arena_idx);
    struct RBasic **arena;
    int i, capacity, index;
    for (i = 0; i < gc->arena_idx; i++) if (gc->arena[i]) mrb_ary_push(mrb, list, mrb_obj_value(gc->arena[i]));
    mrb_iv_set(mrb, held->fiber, mrb_intern_cstr(mrb, name), list);
    arena = gc->arena, capacity = gc->arena_capa, index = gc->arena_idx;
    gc->arena = held->arena, gc->arena_capa = held->capacity, gc->arena_idx = held->index;
    held->arena = arena, held->capacity = capacity, held->index = index;
}

static mrb_value
strand_first(mrb_state *state, void *data)
{
    struct strand *held = data;
    mrb_int count = RARRAY_LEN(held->given) - held->keywords;
    if (held->keywords) {
        struct mrb_context *inner = ((struct RFiber *)mrb_ptr(held->fiber))->cxt;
        inner->cibase->kw = TRUE;
        inner->stbase[count < PACKED ? count + 1 : 2] = mrb_hash_dup(state, RARRAY_PTR(held->given)[count]);
    }
    return mrb_fiber_resume(state, held->fiber, count, RARRAY_PTR(held->given));
}

static void
strand_step(void *data)
{
    struct strand *held = data;
    mrb_bool failed;
    held->told = mrb_protect_error(mrb, strand_first, held, &failed);
    held->failed = failed;
}

static void
strand_run(void)
{
    struct strand *held = strand;
    held->begin(strand_step, held, (word)held->stack + STRAND_ROOM);
    held->ended = 1;
    swapcontext(&held->here, &held->back);
}

word
side_strand_resume(word fiber, int argc, const word *argv, int keywords, void (*begin)(void (*)(void *), void *, word), int *failed)
{
    struct strand *held = strand_of(value(fiber));
    struct mrb_jmpbuf *jmp = mrb->jmp;
    struct mrb_context *context = mrb->c, *inner;
    struct stack here;
    mrb_value told;
    __builtin_unwind_init();
    inner = ((struct RFiber *)mrb_ptr(value(fiber)))->cxt;
    if (!held && inner && inner->status == MRB_FIBER_CREATED && !MRB_FLAG_TEST(mrb_basic_ptr(value(fiber)), MRB_FL_FIBER_BORROWED)) held = strand_made(value(fiber));
    if (!held || (!held->ended && inner->status != MRB_FIBER_CREATED && inner->status != MRB_FIBER_SUSPENDED)) {
        *failed = 0;
        return kept(mrb_fiber_resume(mrb, value(fiber), argc, LIST(argv)));
    }
    if (held->ended) mrb_raise(mrb, mrb_class_get(mrb, "FiberError"), "attempt to resume a terminated fiber");
    held->given = mrb_ary_new_from_values(mrb, argc, LIST(argv));
    held->keywords = keywords && argc > 0 && mrb_hash_p(value(argv[argc - 1]));
    mrb_iv_set(mrb, held->fiber, mrb_intern_lit(mrb, "__given__"), held->given);
    held->outer = strand;
    held->failed = 0;
    strand = held;
    if (!held->stack) {
        ceiling -= STRAND_COST;
        held->stack = mmap(NULL, STRAND_ROOM, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_STACK, -1, 0);
        if (held->stack == MAP_FAILED) {
            held->stack = NULL;
            strand = held->outer;
            mrb_raise(mrb, mrb_class_get(mrb, "FiberError"), "no room for a fiber");
        }
        held->begin = begin;
        held->capacity = 256;
        held->arena = mrb_calloc(mrb, held->capacity, sizeof(*held->arena));
        strand_turn(held, "__outer__");
        getcontext(&held->here);
        held->here.uc_stack.ss_sp = held->stack;
        held->here.uc_stack.ss_size = STRAND_ROOM;
        held->here.uc_link = NULL;
        makecontext(&held->here, strand_run, 0);
    }
    else {
        strand_turn(held, "__outer__");
        inner->prev = context;
        context->status = MRB_FIBER_RESUMED;
        inner->status = MRB_FIBER_RUNNING;
        mrb->c = inner;
        mrb->jmp = held->jmp;
    }
    root_keep(&here);
    held->parked = NULL;
    swapcontext(&held->back, &held->here);
    root_back(&here);
    strand = held->outer;
    mrb->c = context;
    context->status = MRB_FIBER_RUNNING;
    mrb->jmp = jmp;
    strand_turn(held, "__arena__");
    told = held->told;
    if (held->ended) {
        munmap(held->stack, STRAND_ROOM);
        held->stack = NULL;
        mrb_free(mrb, held->arena);
        held->arena = NULL;
    }
    *failed = held->failed;
    return kept(told);
}

word
side_strand_yield(int argc, const word *argv)
{
    struct strand *held = strand;
    struct mrb_context *context = mrb->c;
    struct stack here;
    uint8_t mark = context->ci->cci;
    __builtin_unwind_init();
    if (!held || context != ((struct RFiber *)mrb_ptr(held->fiber))->cxt) mrb_raise(mrb, mrb_class_get(mrb, "FiberError"), "can't yield from root fiber");
    held->told = argc == 0 ? mrb_nil_value() : argc == 1 ? value(argv[0]) : mrb_ary_new_from_values(mrb, argc, LIST(argv));
    mrb_iv_set(mrb, held->fiber, mrb_intern_lit(mrb, "__told__"), held->told);
    held->jmp = mrb->jmp;
    context->status = MRB_FIBER_SUSPENDED;
    context->prev = NULL;
    mrb_write_barrier(mrb, mrb_basic_ptr(held->fiber));
    root_stack(&here);
    held->parked = &here;
    context->ci->cci = 1;
    swapcontext(&held->here, &held->back);
    context->ci->cci = mark;
    root_unstack(&here);
    return kept(RARRAY_LEN(held->given) == 1 ? RARRAY_PTR(held->given)[0] : RARRAY_LEN(held->given) ? held->given : mrb_nil_value());
}

word side_strand_now(void) { return kept(mrb_funcall_argv(mrb, mrb_obj_value(mrb_class_get(mrb, "Fiber")), mrb_intern_lit(mrb, "current"), 0, NULL)); }

int
side_strand_alive(word fiber)
{
    struct strand *held = strand_of(value(fiber));
    return held ? !held->ended : mrb_test(mrb_fiber_alive_p(mrb, value(fiber)));
}

#include "seat.h"
