#include "window.h"
#include "ruby/ruby.h"
#include "ruby/encoding.h"
#include "ruby/st.h"
#include "ruby/thread.h"
#include "gc/gc.h"
#include "gc/gc_impl.h"
#include <dlfcn.h>
#include <errno.h>
#include <locale.h>
#include <malloc.h>
#include <signal.h>
#include <stdio.h>
#include <sys/mman.h>
#include "seam.h"

#define REGION 0x200000000000UL
#define SPAN 0x1000000000UL
#define UNIT 64
#define BODY(view) ((VALUE)((view) + 1))
#define VIEW(body) ((struct view *)(body) - 1)
#define RAISED 6
#define COUNT(list) (sizeof(list) / sizeof(*(list)))
#define TRUTH(v) ((v) ? Qtrue : Qfalse)

struct view {
    struct view *next;
    struct view *line;
    unsigned long holder;
    struct bytes seen;
    struct view *near, **nearer;
    int freed;
    word *copy;
    long count;
    size_t size;
    unsigned long epoch;
    enum kind kind;
    int fresh;
    int born;
    int lasts;
    int stale;
    VALUE marks;
    struct {
        word space[UNIT / sizeof(word) - 1];
        word object;
    } __attribute__((aligned(UNIT)));
} __attribute__((aligned(UNIT)));

_Static_assert(offsetof(struct view, object) + sizeof(word) == sizeof(struct view), "root_name reads the object right before the body");

struct frame {
    struct frame *below;
    struct call *call;
    unsigned long serial;
    struct view *views;
    struct scrap *scraps;
    word *touched;
    long touched_count, touched_room;
    int arena;
};

struct scrap {
    struct scrap *next;
    void *place;
};

struct leap {
    struct leap *outer;
    struct frame *frame;
    word token;
    VALUE value;
    VALUE tag;
};


static struct frame ground = { .serial = -1 };
static struct frame *now = &ground;
static struct leap *leaps;
static struct view *table[1 << 14];
static struct view *spare[1025];
static char *edge;
static unsigned long epoch = 1;
static int bare, inner;
static int starting, ready;
static struct stack *stacks;
static word *stales;
static long stale_count, stale_room;
static word adopting;
static int gathering;
static word *gathered;
static long gathered_count, gathered_room;
static VALUE **addresses;
static long address_count, address_room;
static ID *near_names;
static size_t near_room;
static struct { ID id; uint32_t name; } *far_names;
static size_t far_count, far_room;

static word stack_end;

static struct view *halves[1 << 12];
static struct { word from, into; } *forwards;
static long forward_count;
extern VALUE root_half(VALUE super);
extern const struct root_lean { void *const *maker; VALUE *home; } root_leans[];
extern const char *const root_spaces[], *const root_waits[], *const root_frames[], *const root_titles[];
VALUE rb_yield_splat(VALUE ary);

static uint32_t maker(void) { return side_intern("__make__", 8); }
static int inside(word v) { return v - REGION < SPAN && !(v % UNIT); }
static int loose(word v) { return inside(v) || (!(v % sizeof(VALUE)) && v - (word)__builtin_frame_address(0) < stack_end - (word)__builtin_frame_address(0)); }

void
absent(const char *name)
{
    char text[256];
    snprintf(text, sizeof(text), "%s is not on PicoRuby", name);
    side_raise_named("NotImplementedError", text);
}

static uint32_t
far_name(ID id)
{
    char nameless[32];
    size_t at;
    const char *text;
    if (far_count * 2 >= far_room) {
        size_t held = far_room, i;
        __typeof__(far_names) old = far_names;
        far_room = held ? held * 2 : 1 << 14;
        far_names = calloc(far_room, sizeof(*far_names));
        for (i = 0; i < held; i++) {
            if (!old[i].id) continue;
            for (at = (old[i].id * 11400714819323198485UL >> 20) % far_room; far_names[at].id; at = (at + 1) % far_room) ;
            far_names[at] = old[i];
        }
        free(old);
    }
    for (at = (id * 11400714819323198485UL >> 20) % far_room; far_names[at].id; at = (at + 1) % far_room) if (far_names[at].id == id) return far_names[at].name;
    text = rb_id2name(id);
    if (!text) {
        snprintf(nameless, sizeof(nameless), "__own_%lx", (unsigned long)id);
        text = nameless;
    }
    far_names[at].name = side_intern(text, (long)strlen(text));
    far_names[at].id = id;
    far_count++;
    return far_names[at].name;
}

static ID near_name(uint32_t name);

static int finalized;

static void
names_meet(void)
{
    static uint32_t met;
    if (finalized || (starting && !ready)) return;
    while (met < side_names()) {
        long length;
        const char *text = side_spelling(++met, &length);
        int range = 0;
        rb_str_coderange_scan_restartable(text, text + length, rb_utf8_encoding(), &range);
        if (range != ENC_CODERANGE_BROKEN) near_name(met);
    }
}

static ID
near_name(uint32_t name)
{
    long length;
    const char *text;
    if (name >= near_room) {
        size_t room = (size_t)name * 2 + 4096;
        near_names = realloc(near_names, room * sizeof(ID));
        memset(near_names + near_room, 0, (room - near_room) * sizeof(ID));
        near_room = room;
    }
    if (near_names[name]) return near_names[name];
    text = side_spelling(name, &length);
    return near_names[name] = rb_intern3(text, length, rb_utf8_encoding());
}

static void
text_reading(VALUE raw, struct bytes *bytes)
{
    int index = RB_ENCODING_GET_INLINED(raw);
    _Static_assert(ENCODING_INLINE_MAX == READING_MOST, "room for the encoding");
    bytes->reading = index == rb_utf8_encindex() ? READING_TEXT : index;
}

static word
loose_out(VALUE raw)
{
    struct RString *str = (struct RString *)raw;
    struct bytes bytes = {0};
    word made;
    if (RB_BUILTIN_TYPE(raw) != T_STRING) absent("object on the stack");
    bytes.place = str->basic.flags & RSTRING_NOEMBED ? str->as.heap.ptr : str->as.embed.ary;
    bytes.length = str->len;
    text_reading(raw, &bytes);
    made = side_make(KIND_TEXT, side_constant(KIND_NIL));
    side_text_copy(made, &bytes);
    return made;
}

static word
out(VALUE v)
{
    if (inside(v)) return VIEW(v)->object;
    if (!SPECIAL_CONST_P(v) && loose(v)) return loose_out(v);
    if (!SPECIAL_CONST_P(v)) return v;
    if (FIXNUM_P(v)) return v;
    if (v == Qnil) return side_constant(KIND_NIL);
    if (v == Qfalse) return side_constant(KIND_FALSE);
    if (v == Qtrue) return side_constant(KIND_TRUE);
    if (v == Qundef) return side_constant(KIND_UNDEF);
    if (FLONUM_P(v)) return side_real_new(rb_float_value(v));
    if (STATIC_SYM_P(v)) return side_name(far_name(RB_SYM2ID(v)));
    absent("value");
}

static void view_free(struct view *view);

static VALUE
in(word v)
{
    VALUE made;
    switch (side_kind(v)) {
      case KIND_SMALL: return v;
      case KIND_NIL: return Qnil;
      case KIND_FALSE: return Qfalse;
      case KIND_TRUE: return Qtrue;
      case KIND_UNDEF: return Qundef;
      case KIND_NAME: return RB_ID2SYM(near_name(side_name_of(v)));
      case KIND_REAL: return rb_float_new(side_real(v));
      case KIND_FLOAT:
        bare = 1;
        made = rb_float_new(side_real(v));
        bare = 0;
        if (FLONUM_P(made)) return made;
        view_free(VIEW(made));
        return v;
      default: return v;
    }
}

static struct view *adopt(word v);
static int filled(word v);
static int far_filled(word v);
static struct view *foreign(word v) { return side_foreign(v) ? side_foreign(v) : adopt(v); }
static int ours(word v) { return side_kind(v) == KIND_FOREIGN && (side_foreign(v) || filled(v)); }

static word
outward(VALUE v)
{
    if (!SPECIAL_CONST_P(v) && !loose(v) && side_kind(v) == KIND_FOREIGN && side_foreign(v)) {
        VALUE body = BODY(side_foreign(v));
        if (RB_BUILTIN_TYPE(body) == T_SYMBOL) return side_name(far_name(rb_sym2id(v)));
    }
    if (forward_count) {
        word object = out(v);
        long i;
        for (i = 0; i < forward_count; i++) if (forwards[i].from == object) return forwards[i].into;
        return object;
    }
    return out(v);
}

static struct view *
view_new(size_t size)
{
    size_t room = ((size + sizeof(struct view) + UNIT - 1) / UNIT);
    struct view *view;
    if (!edge) {
        edge = mmap((void *)REGION, SPAN, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_FIXED_NOREPLACE, -1, 0);
        if (edge != (char *)REGION) rb_bug("no region");
    }
    if (room < COUNT(spare) && spare[room]) {
        view = spare[room];
        spare[room] = view->next;
        memset(view, 0, room * UNIT);
    }
    else {
        view = (struct view *)edge;
        edge += room * UNIT;
        if ((word)edge >= REGION + SPAN) side_no_memory();
    }
    view->size = room * UNIT - sizeof(struct view);
    return view;
}

static struct view *places[1 << 12];

static struct view **placed(const void *place) { return &places[((word)place >> 4) * 2654435761UL % COUNT(places)]; }

static void
seen_drop(struct view *view)
{
    if (!view->nearer) return;
    *view->nearer = view->near;
    if (view->near) view->near->nearer = view->nearer;
    view->nearer = NULL;
}

static void
seen_set(struct view *view, const struct bytes *bytes)
{
    struct view **line;
    if (view->seen.place != bytes->place || !view->nearer) {
        seen_drop(view);
        line = view->nearer = placed(bytes->place);
        view->near = *line;
        if (*line) (*line)->nearer = &view->near;
        *line = view;
    }
    view->seen = *bytes;
}

static void
view_free(struct view *view)
{
    seen_drop(view);
    size_t room = ((view->size + sizeof(struct view) + UNIT - 1) / UNIT);
    free(view->copy);
    if (room >= COUNT(spare)) {
        madvise(view, room * UNIT, MADV_DONTNEED);
        return;
    }
    memset(view, 0, sizeof(struct view));
    view->next = spare[room];
    spare[room] = view;
}

static struct view **
slot(word object)
{
    return &table[(object >> 4) * 2654435761UL % COUNT(table)];
}

static struct view *
find(word object)
{
    struct view *view;
    for (view = *slot(object); view; view = view->next) if (view->object == object) return view;
    return NULL;
}

static void
bind(struct view *view, word object, enum kind kind)
{
    view->object = object;
    view->kind = kind;
    view->epoch = epoch;
    if (kind == KIND_FOREIGN) return;
    view->next = *slot(object);
    *slot(object) = view;
    view->holder = now->serial;
    view->line = now->views;
    now->views = view;
    side_shield(object);
}

static struct view **waiting;
static long waiting_count, waiting_room;

static void
await(struct view *view)
{
    if (view->fresh) return;
    view->fresh = 1;
    if (waiting_count == waiting_room) {
        waiting_room = waiting_room * 2 + 256;
        waiting = realloc(waiting, waiting_room * sizeof(struct view *));
    }
    waiting[waiting_count++] = view;
}

static void
discard(void *place)
{
    struct scrap *scrap = malloc(sizeof(struct scrap));
    scrap->next = now->scraps;
    scrap->place = place;
    now->scraps = scrap;
}

static int releasing;

static void
touch(struct view *view)
{
    long i;
    if (releasing || gathering) return;
    for (i = now->touched_count; i > 0 && i > now->touched_count - 8; i--) if (now->touched[i - 1] == view->object) return;
    if (view->holder == now->serial) return;
    view->holder = now->serial;
    side_shield(view->object);
    if (now->touched_count == now->touched_room) {
        now->touched_room = now->touched_room * 2 + 16;
        now->touched = realloc(now->touched, now->touched_room * sizeof(word));
    }
    now->touched[now->touched_count++] = view->object;
}

static void
absent_content(word object)
{
    char text[200];
    snprintf(text, sizeof(text), "content of %s in C", side_type(object));
    absent(text);
}

static VALUE
klass_of(word object)
{
    return side_class_of(object);
}

static void
stamp(struct view *view, VALUE flags)
{
    struct RBasic *basic = (struct RBasic *)BODY(view);
    basic->flags = flags | (side_frozen(view->object) ? RUBY_FL_FREEZE : 0);
    *(VALUE *)&basic->klass = klass_of(view->object);
}

extern const VALUE root_locks;

#define MARKS (~(VALUE)0 << RUBY_FL_USHIFT)

#define APART(type, member) offsetof(type, member)
#define ROOM_MOST 640

_Static_assert(ROOT_APART > ROOM_MOST, "no object reaches the place that stands for one outside");

static size_t
room_at(enum kind kind)
{
    return kind == KIND_TEXT ? APART(struct RString, as.embed.ary) : kind == KIND_LIST ? APART(struct RArray, as.ary) : 0;
}

static VALUE lent_mark;

_Static_assert(sizeof(struct RString) - offsetof(struct RString, as.embed.ary) == ROOM_LEAST + 1, "the least room of a String");

static void
text_roomy(struct RString *str)
{
    if ((str->basic.flags & RSTRING_NOEMBED) && !(str->basic.flags & (RUBY_ELTS_SHARED | lent_mark)) && str->as.heap.ptr && str->as.heap.aux.capa < ROOM_LEAST) str->as.heap.aux.capa = ROOM_LEAST;
}

static void
lend(void)
{
    static const char text[] = "a text that is longer than what a String keeps inside itself, so that its bytes lie in another place";
    VALUE owned = rb_str_buf_new(sizeof(text) * 64), borrowed = rb_str_new_static(text, sizeof(text) - 1);
    lent_mark = ((struct RBasic *)root_view(borrowed, sizeof(struct RString)))->flags & ~((struct RBasic *)root_view(owned, sizeof(struct RString)))->flags & MARKS & (RUBY_FL_USER19 | (RUBY_FL_USER19 - 1)) & ~(RUBY_ENC_CODERANGE_MASK | RUBY_ENCODING_MASK);
    if (lent_mark) side_text_lend();
}

static void
text_open(struct view *view)
{
    VALUE raw = BODY(view);
    struct RString *str = (struct RString *)raw;
    int hidden;
    struct bytes now_held;
    memset(&now_held, 0, sizeof(now_held));
    side_text(view->object, &now_held);
    if (!view->freed && !memcmp(&now_held, &view->seen, sizeof(now_held))) {
        if (side_frozen(view->object)) str->basic.flags |= RUBY_FL_FREEZE;
        return;
    }
    hidden = str->basic.flags && !str->basic.klass;
    stamp(view, T_STRING | RSTRING_NOEMBED | (now_held.lent ? lent_mark : 0) | (str->basic.flags & root_locks));
    if (hidden) *(VALUE *)&str->basic.klass = 0;
    str->len = now_held.length;
    str->as.heap.ptr = now_held.place;
    str->as.heap.aux.capa = now_held.room;
    RB_ENCODING_SET_INLINED(raw, now_held.reading == READING_TEXT ? rb_utf8_encindex() : now_held.reading);
    seen_set(view, &now_held);
    view->freed = 0;
}

static void
marks_close(struct view *view)
{
    struct RBasic *basic = (struct RBasic *)BODY(view);
    if ((basic->flags & RUBY_FL_FREEZE) && !side_frozen(view->object)) side_freeze(view->object);
    if (basic->klass && basic->klass != klass_of(view->object)) side_class_set(view->object, basic->klass);
}

static int
borrowed(const void *place)
{
    Dl_info info;
    return dladdr(place, &info) != 0;
}

static struct view *
handed(struct view *view, const char *place, int born)
{
    struct frame *frame;
    struct view *other;
    for (frame = now; frame; frame = frame->below) {
        for (other = frame->views; other; other = other->line) {
            struct RString *str = (struct RString *)BODY(other);
            if (other != view && (born || !other->born) && other->kind == KIND_TEXT && (str->basic.flags & RSTRING_NOEMBED) && str->as.heap.ptr == place) return other;
        }
    }
    return NULL;
}

static struct view *
text_root(const struct RString *str)
{
    struct view *root = inside(str->as.heap.aux.shared) ? VIEW(str->as.heap.aux.shared) : find(str->as.heap.aux.shared);
    return root && root->kind == KIND_TEXT ? root : NULL;
}

static void
text_again(struct view *view, VALUE kept)
{
    struct RBasic *basic = (struct RBasic *)BODY(view);
    kept &= basic->flags;
    view->freed = 1;
    text_open(view);
    basic->flags |= kept;
}

static int
text_shared(struct view *view, const struct bytes *held, const struct bytes *bytes)
{
    struct RString *str = (struct RString *)BODY(view), *root;
    struct view *other;
    struct bytes given;
    if (!lent_mark || held->length != bytes->length || held->reading != bytes->reading || held->place[held->length]) return 0;
    other = text_root(str);
    if (!other) return 0;
    root = (struct RString *)BODY(other);
    if (!(root->basic.flags & RSTRING_NOEMBED) || root->as.heap.ptr != bytes->place) return 1;
    if (root->len != bytes->length) return 0;
    text_reading(BODY(other), &given);
    given.length = root->len;
    side_text_share(other->object, view->object, 0, &given);
    other->born = 0;
    text_again(other, RUBY_ENC_CODERANGE_MASK | RSTRING_FSTR | RUBY_FL_FREEZE);
    return 1;
}

static int
text_waits(const struct view *view)
{
    return view->kind == KIND_TEXT && view->born && ((struct RBasic *)BODY(view))->flags & RUBY_ELTS_SHARED;
}

static int
text_born(struct view *view, const struct bytes *bytes)
{
    struct RString *str = (struct RString *)BODY(view), *root;
    struct view *other;
    long from;
    if (!lent_mark || !text_waits(view) || !(other = text_root(str)) || other->born) return 0;
    root = (struct RString *)BODY(other);
    from = bytes->place - root->as.heap.ptr;
    if (from < 0 || from + bytes->length != root->len) return 0;
    side_text_share(view->object, other->object, from, bytes);
    text_again(other, RUBY_ENC_CODERANGE_MASK | RSTRING_FSTR | RUBY_FL_FREEZE);
    return 1;
}

static int
text_lent(struct view *view, const struct bytes *bytes)
{
    struct RString *str = (struct RString *)BODY(view);
    struct view *other;
    struct bytes held;
    if (!lent_mark || (str->basic.flags & (lent_mark | RUBY_ELTS_SHARED)) != lent_mark || !(other = handed(view, bytes->place, 0))) return 0;
    side_text(other->object, &held);
    if (!held.lent || held.place != bytes->place || held.length != bytes->length) return 0;
    side_text_share(view->object, other->object, 0, bytes);
    return 1;
}

static void
text_close(struct view *view)
{
    VALUE raw = BODY(view);
    struct RString *str = (struct RString *)raw;
    struct bytes held, bytes;
    int heap = !!(str->basic.flags & RSTRING_NOEMBED), shared = !!(str->basic.flags & RUBY_ELTS_SHARED), given;
    memset(&bytes, 0, sizeof(bytes));
    bytes.place = heap ? str->as.heap.ptr : str->as.embed.ary;
    bytes.length = str->len;
    text_reading(raw, &bytes);
    memset(&held, 0, sizeof(held));
    if (!view->born) side_text(view->object, &held);
    given = heap && shared && bytes.place == held.place;
    if (view->born && (text_born(view, &bytes) || text_lent(view, &bytes))) ;
    else if (given && text_shared(view, &held, &bytes)) ;
    else if (heap && !shared && held.lent && bytes.place == held.place && bytes.length == held.length && bytes.reading == held.reading) ;
    else if (heap && !shared && !held.lent && bytes.place && bytes.place == held.place) {
        text_roomy(str);
        bytes.room = str->as.heap.aux.capa;
        side_text_adopt(view->object, &bytes);
    }
    else if (heap && !shared && bytes.place && !(str->basic.flags & lent_mark) && !borrowed(bytes.place)) {
        text_roomy(str);
        bytes.room = str->as.heap.aux.capa;
        side_text_adopt(view->object, &bytes);
    }
    else if (given || view->born || view->freed || held.reading != bytes.reading || held.length != bytes.length || (bytes.length && memcmp(held.place, bytes.place, bytes.length))) {
        if (!heap && held.place && !side_text_leave(view->object) && !view->freed && !handed(view, held.place, 1)) side_release(held.place);
        side_text_copy(view->object, &bytes);
    }
    marks_close(view);
    text_again(view, RUBY_ENC_CODERANGE_MASK | RSTRING_FSTR);
    if (str->basic.flags & ~view->marks & RSTRING_FSTR) {
        view->marks |= RSTRING_FSTR;
        side_keep(view->object);
    }
}

static VALUE list_in(word object, long place, word *given);

#include "pages.h"

static int
lone(const struct RArray *ary)
{
    return ary->basic.flags && !(ary->basic.flags & (RARRAY_EMBED_FLAG | RUBY_ELTS_SHARED));
}

static struct sheet *
list_sheet(struct view *view)
{
    struct RArray *ary = (struct RArray *)BODY(view);
    struct sheet *sheet = lone(ary) ? sheet_of(ary->as.heap.ptr) : NULL;
    return sheet && sheet->object == view->object && sheet->place == ary->as.heap.ptr ? sheet : NULL;
}

static void
list_apart(struct view *view)
{
    struct RArray *ary = (struct RArray *)BODY(view);
    struct sheet *sheet;
    if (ary->basic.flags & RARRAY_EMBED_FLAG || list_sheet(view)) return;
    if ((sheet = sheet_of(ary->as.heap.ptr))) sheet_whole(sheet);
}

static void
list_stamp(struct view *view)
{
    struct RBasic *basic = (struct RBasic *)BODY(view);
    int hidden = basic->flags && !basic->klass;
    stamp(view, T_ARRAY);
    if (hidden) *(VALUE *)&basic->klass = 0;
}

static void
list_set(struct view *view, VALUE *place, long room, long count)
{
    struct RArray *ary = (struct RArray *)BODY(view);
    free(view->copy);
    view->copy = NULL;
    view->count = count;
    ary->as.heap.ptr = place;
    ary->as.heap.aux.capa = room;
    ary->as.heap.len = count;
    list_stamp(view);
}

static int
list_guarded(struct view *view, long count)
{
    struct RArray *ary = (struct RArray *)BODY(view);
    struct sheet *sheet = list_sheet(view);
    if (!sheet) return 0;
    if (sheet->dirty && sheet_waits(sheet)) sheet_send(sheet, RARRAY_LEN(BODY(view)));
    if (count <= sheet->room) {
        sheet_shut(sheet, count);
        list_set(view, sheet->place, ary->as.heap.aux.capa > count ? ary->as.heap.aux.capa : sheet->room, count);
        return 1;
    }
    sheet_whole(sheet);
    return 0;
}

static void
list_seen(struct view *view)
{
    const word *words;
    long count;
    side_list(view->object, &words, &count);
    view->copy = realloc(view->copy, (2 * count + 1) * sizeof(word));
    memcpy(view->copy, words, count * sizeof(word));
    view->count = count;
}

static void list_lent(struct view *view, const VALUE *values) { memcpy((word *)view->copy + view->count, values, view->count * sizeof(VALUE)); }

static VALUE
list_in(word object, long place, word *given)
{
    VALUE v = in(*given);
    if (SPECIAL_CONST_P(v) || side_kind(*given) != KIND_REAL) return v;
    *given = outward(v);
    side_list_put(object, place, given, 1);
    return v;
}

static void
list_open(struct view *view)
{
    struct sheet *sheet;
    struct RArray *ary = (struct RArray *)BODY(view);
    const word *words;
    VALUE *place;
    long count, i;
    side_list(view->object, &words, &count);
    if (list_guarded(view, count)) return;
    if (view->copy && view->count == count && !memcmp(view->copy, words, count * sizeof(word))) {
        if (side_frozen(view->object)) ary->basic.flags |= RUBY_FL_FREEZE;
        return;
    }
    if (count > LARGE) {
        if (lone(ary) && ary->as.heap.ptr) discard((void *)ary->as.heap.ptr);
        if ((sheet = sheet_spare(view->object, count))) {
            list_set(view, sheet->place, sheet->room < count + count / 4 ? sheet->room : count + count / 4, count);
            return;
        }
        place = pages((count + count / 4) * sizeof(VALUE));
        if (!place) side_no_memory();
        list_set(view, place, count + count / 4, count);
        if (!sheet_guards(place, view->object, count, 0)) rb_bug("no page for an Array");
        return;
    }
    list_seen(view);
    if (lone(ary) && ary->as.heap.aux.capa >= count) {
        place = (VALUE *)ary->as.heap.ptr;
    }
    else {
        if (lone(ary) && ary->as.heap.ptr) discard((void *)ary->as.heap.ptr);
        place = pages((count + 1) * sizeof(VALUE));
        if (!place) side_no_memory();
        ary->as.heap.aux.capa = count;
    }
    for (i = 0; i < count; i++) place[i] = list_in(view->object, i, &view->copy[i]);
    list_lent(view, place);
    ary->as.heap.ptr = place;
    ary->as.heap.len = count;
    list_stamp(view);
}

static word *
words_of(const VALUE *values, long count)
{
    word *words = malloc((count + 1) * sizeof(word));
    long i;
    for (i = 0; i < count; i++) words[i] = outward(values[i]);
    return words;
}

static void
list_send(struct view *view, const VALUE *values, long count)
{
    long held = view->count, both = held < count ? held : count, first = 0, last = count, i;
    VALUE *lent = (VALUE *)view->copy + held;
    if (!memcmp(lent, values, both * sizeof(VALUE))) first = both;
    else while (lent[first] == values[first]) first++;
    if (held == count) while (last > first && lent[last - 1] == values[last - 1]) last--;
    if (held != count) {
        if (count > held) view->copy = realloc(view->copy, (2 * count + 1) * sizeof(word)), lent = (VALUE *)view->copy + held;
        memmove(view->copy + count, lent, both * sizeof(VALUE));
        side_list_length(view->object, count);
        view->count = count;
    }
    if (last == first) return;
    for (i = first; i < last; i++) view->copy[i] = outward(values[i]);
    memcpy(view->copy + count + first, values + first, (last - first) * sizeof(VALUE));
    side_list_put(view->object, first, view->copy + first, last - first);
}

static void
list_close(struct view *view)
{
    VALUE raw = BODY(view);
    struct RArray *ary = (struct RArray *)raw;
    long count = RARRAY_LEN(raw);
    const VALUE *values = rb_array_const_ptr(raw);
    word *words;
    struct sheet *sheet = view->born ? NULL : list_sheet(view);
    if (sheet) {
        sheet_send(sheet, count);
        sheet->fresh = 1;
        view->count = count;
        marks_close(view);
        return;
    }
    if (!view->born && view->copy && !(ary->basic.flags & RUBY_ELTS_SHARED) && (count <= LARGE || !lone(ary))) {
        list_send(view, values, count);
        marks_close(view);
        return;
    }
    words = words_of(values, count);
    if (view->born || !view->copy || count != view->count || memcmp(words, view->copy, count * sizeof(word))) side_list_set(view->object, words, count);
    if (ary->basic.flags & RUBY_ELTS_SHARED) {
        VALUE *place = pages((count + 1) * sizeof(VALUE));
        if (!place) side_no_memory();
        memcpy(place, values, count * sizeof(VALUE));
        ary->basic.flags &= ~RUBY_ELTS_SHARED;
        ary->as.heap.ptr = place;
        ary->as.heap.aux.capa = count;
    }
    free(words);
    if (count > LARGE && lone(ary) && sheet_guards((VALUE *)ary->as.heap.ptr, view->object, count, 1)) {
        free(view->copy);
        view->copy = NULL;
        view->count = count;
    }
    else {
        list_seen(view);
        list_lent(view, rb_array_const_ptr(raw));
    }
    marks_close(view);
}

static VALUE
made_bare(VALUE made)
{
    bare = 0;
    if (!inside(made)) rb_bug("not a view");
    return made;
}

static struct view *
number_view(word object, enum kind kind)
{
    VALUE made;
    if (kind == KIND_INTEGER) {
        uint8_t small[64], *bytes = small;
        int sign;
        size_t length = side_integer_bytes(object, small, sizeof(small), &sign);
        if (length > sizeof(small)) {
            bytes = malloc(length);
            side_integer_bytes(object, bytes, length, &sign);
        }
        bare = 1;
        made = rb_integer_unpack(bytes, length, 1, 0, INTEGER_PACK_BIG_ENDIAN | INTEGER_PACK_FORCE_BIGNUM | (sign < 0 ? INTEGER_PACK_NEGATIVE : 0));
        if (bytes != small) free(bytes);
    }
    else {
        bare = 1;
        made = rb_float_new(side_real(object));
    }
    return VIEW(made_bare(made));
}

static void
number_close(struct view *view)
{
    VALUE raw = BODY(view);
    word made;
    size_t length;
    uint8_t *bytes;
    int sign;
    if (!view->born) return;
    if (view->kind == KIND_FLOAT) {
        side_real_set(view->object, RFLOAT_VALUE(raw));
        return;
    }
    length = rb_absint_size(raw, NULL);
    bytes = malloc(length + 1);
    sign = rb_integer_pack(raw, bytes, length, 1, 0, INTEGER_PACK_BIG_ENDIAN);
    made = side_integer_new(bytes, length, sign < 0 ? -1 : 1);
    free(bytes);
    if (side_kind(made) == view->kind) side_become(view->object, made);
}

static struct view **
half_slot(word object)
{
    return &halves[(object >> 4) * 2654435761UL % COUNT(halves)];
}

static VALUE type_of(word object);
extern const char *(*const root_type_name)(int);

static void
half_stamp(struct view *view)
{
    struct RBasic *basic = (struct RBasic *)BODY(view);
    if (side_heir_p(view->object) || !(basic->flags & T_MASK)) basic->flags = (basic->flags & ~(VALUE)(T_MASK | RUBY_FL_SINGLETON)) | type_of(view->object);
    basic->flags = basic->flags | (side_frozen(view->object) ? RUBY_FL_FREEZE : 0);
    *(VALUE *)&basic->klass = klass_of(view->object);
}

static struct view *
half_find(word object)
{
    struct view *view;
    for (view = *half_slot(object); view; view = view->next) if (view->object == object) return view;
    return NULL;
}

static void
half_drop(struct view *view)
{
    struct view **place;
    for (place = half_slot(view->object); *place && *place != view; place = &(*place)->next) ;
    if (*place) *place = view->next;
}

static void
half_bind(struct view *view, word object)
{
    view->object = object;
    view->kind = KIND_OTHER;
    view->lasts = 1;
    view->next = *half_slot(object);
    *half_slot(object) = view;
    side_variable_set(object, side_intern("__half__", 8), side_make_foreign(view, side_constant(KIND_NIL)));
}

static VALUE
type_of(word object)
{
    static struct { const char *name; VALUE type; } known[T_MASK + 1];
    const char *name = side_type(object);
    VALUE type;
    int i;
    if (side_single_p(object)) return T_CLASS | RUBY_FL_SINGLETON;
    for (i = 0; i <= T_MASK && known[i].name; i++) if (known[i].name == name && known[i].type) return known[i].type;
    for (type = 1; type < T_MASK; type++) {
        const char *near = root_type_name((int)type);
        if (!near || strcmp(near, name)) continue;
        if (i <= T_MASK) known[i].name = name, known[i].type = type;
        return type;
    }
    return filled(object) && (side_kind(object) == KIND_FOREIGN || !far_filled(object)) ? T_DATA : T_OBJECT;
}

static struct view *
half_open(word object)
{
    struct view *view = half_find(object);
    if (!view) {
        word up = side_heir_p(object) ? side_up(object) : side_constant(KIND_NIL);
        if (side_heir_p(up)) {
            int was = bare;
            half_open(up);
            bare = 1;
            view = VIEW(root_half(up));
            bare = was;
        }
        else view = view_new(ROOM_MOST);
        half_bind(view, object);
    }
    half_stamp(view);
    return view;
}

void
root_half_begin(VALUE near)
{
    root_view(near, 0);
    bare = 1;
}

VALUE
root_half_end(VALUE made, VALUE half)
{
    struct view *view = half_find(outward(made));
    bare = 0;
    if (view) half_drop(view);
    half_bind(VIEW(half), outward(made));
    return made;
}

static void
half_merge(word from, word into)
{
    struct view *view = half_open(from), *old = half_find(into);
    half_drop(view);
    side_foreign_set(side_variable(from, side_intern("__half__", 8)), NULL);
    if (old) half_drop(old);
    half_bind(view, into);
    if (side_variable_p(from, maker())) side_variable_set(into, maker(), side_variable(from, maker()));
    forwards = realloc(forwards, (forward_count + 1) * sizeof(*forwards));
    side_keep(from);
    forwards[forward_count].from = from;
    forwards[forward_count++].into = into;
}

static struct view *
lasting(word object)
{
    return side_kind(object) == KIND_FOREIGN ? side_foreign(object) : half_find(object);
}

static struct view *shelf[32];

static struct view **shelved(word object) { return &shelf[(object >> 4) * 2654435761UL % COUNT(shelf)]; }

static void
list_drop(struct view *view)
{
    struct RArray *ary = (struct RArray *)BODY(view);
    if (lone(ary)) release((void *)ary->as.heap.ptr);
    view_free(view);
}

static void
list_shelve(struct view *view)
{
    struct view **place = shelved(view->object);
    struct sheet *sheet = list_sheet(view);
    if (releasing || view->born || !lone((struct RArray *)BODY(view))) {
        list_drop(view);
        return;
    }
    if (sheet) sheet_aside(sheet);
    if (*place) list_drop(*place);
    *place = view;
}

static void
shelf_clear(void)
{
    size_t i;
    for (i = 0; i < COUNT(shelf); i++) {
        if (shelf[i]) list_drop(shelf[i]);
        shelf[i] = NULL;
    }
}

static struct view *
list_again(word object)
{
    struct view **place = shelved(object), *view = *place;
    if (!view || view->object != object) return NULL;
    *place = NULL;
    sheet_back(((struct RArray *)BODY(view))->as.heap.ptr);
    view->fresh = view->stale = 0;
    bind(view, object, KIND_LIST);
    ((struct RBasic *)BODY(view))->flags = 0;
    list_stamp(view);
    list_open(view);
    return view;
}

static struct view *
view_open(word object)
{
    enum kind kind = side_kind(object);
    struct view *view;
    switch (kind) {
      case KIND_TEXT:
        bind(view = view_new(sizeof(struct RString) + 64), object, kind);
        text_open(view);
        break;
      case KIND_LIST:
        if ((view = list_again(object))) break;
        bind(view = view_new(sizeof(struct RArray)), object, kind);
        list_open(view);
        break;
      case KIND_FLOAT: case KIND_INTEGER:
        bind(view = number_view(object, kind), object, kind);
        break;
      default:
        view = view_new(sizeof(struct RBasic));
        view->size = sizeof(struct RBasic);
        bind(view, object, kind == KIND_FOREIGN ? KIND_OTHER : kind);
        stamp(view, type_of(object));
        view->marks = 0;
        break;
    }
    return view;
}

static void
view_renew(struct view *view)
{
    view->epoch = epoch;
    switch (view->kind) {
      case KIND_TEXT: text_open(view); break;
      case KIND_LIST: list_open(view); break;
      case KIND_FLOAT: case KIND_INTEGER: break;
      default: {
        struct view *half = view->lasts ? view : half_find(view->object);
        view->marks = half ? ((struct RBasic *)BODY(half))->flags & MARKS : 0;
        stamp(view, (((struct RBasic *)BODY(view))->flags & (T_MASK | RUBY_FL_SINGLETON)) | view->marks);
        break;
      }
    }
}

static void
view_close(struct view *view)
{
    switch (view->kind) {
      case KIND_TEXT: text_close(view); break;
      case KIND_LIST: list_close(view); break;
      case KIND_FLOAT: case KIND_INTEGER: number_close(view); break;
      default: {
        VALUE flags = ((struct RBasic *)BODY(view))->flags;
        if (flags & RUBY_FL_FREEZE) side_freeze(view->object);
        if (view->kind != KIND_FOREIGN && !view->lasts && (flags & MARKS) != view->marks) {
            struct RBasic *half = (struct RBasic *)BODY(half_open(view->object));
            half->flags = (half->flags & ~(view->marks & ~flags)) | (flags & MARKS);
            view->marks = flags & MARKS;
        }
        break;
      }
    }
    view->born = 0;
}

void root_leave(void);
void root_return(void);

static void *
apart(void *(*open)(VALUE, size_t), VALUE v, size_t size)
{
    void *place;
    root_return();
    place = open(v, size);
    root_leave();
    return place;
}

void *
root_view(VALUE v, size_t size)
{
    struct view *view;
    if (SPECIAL_CONST_P(v)) absent("content of a value without content");
    if (inside(v)) return (void *)v;
    if (__builtin_expect(side_away(), 0)) return apart(root_view, v, size);
    if (loose(v)) return (void *)v;
    view = find(v);
    if (!view && ours(v)) {
        view = foreign(v);
        touch(view);
        if (side_frozen(v)) ((struct RBasic *)BODY(view))->flags |= RUBY_FL_FREEZE;
        else if (!gathering && !releasing) await(view);
        return (void *)BODY(view);
    }
    if ((view ? size > view->size : size > sizeof(struct RBasic)) && side_heir_p(v)) return root_note(v, size);
    if (!view && (size > sizeof(struct RBasic) || side_kind(v) == KIND_OTHER) && (view = half_find(v))) {
        half_stamp(view);
        touch(view);
        await(view);
        return (void *)BODY(view);
    }
    if (!view) view = view_open(v);
    else if (view->epoch != epoch) view_renew(view);
    else if (view->born && view->kind == KIND_TEXT) text_roomy((struct RString *)BODY(view));
    if (size > view->size) absent_content(view->object);
    await(view);
    return (void *)BODY(view);
}

void *
root_note(VALUE v, size_t size)
{
    struct view *view;
    if (SPECIAL_CONST_P(v)) absent("content of a value without content");
    if (__builtin_expect(side_away(), 0)) return apart(root_note, v, size);
    if (loose(v)) return (void *)v;
    if (ours(v)) return root_view(v, size);
    view = half_open(v);
    if (size > view->size) absent_content(view->object);
    touch(view);
    await(view);
    return (void *)BODY(view);
}

static void
settle(void)
{
    long i, first = 0;
    struct sheet *sheet;
    if (sheets) for (i = 0; i < waiting_count; i++) if (waiting[i]->kind == KIND_LIST) list_apart(waiting[i]);
    for (i = 0; i < waiting_count; i++) {
        struct view *view = waiting[i];
        if (!text_waits(view)) continue;
        waiting[i] = waiting[first];
        waiting[first++] = view;
    }
    while (waiting_count > 0) {
        struct view *view = waiting[--waiting_count];
        view->fresh = 0;
        view_close(view);
    }
    for (sheet = sheets; sheet; sheet = sheet->next) if (sheet->dirty && !sheet->fresh) sheet_rest(sheet); else sheet->fresh = 0;
}

static void
gather_push(VALUE obj)
{
    if (SPECIAL_CONST_P(obj)) return;
    if (gathered_count == gathered_room) {
        gathered_room = gathered_room * 2 + 256;
        gathered = realloc(gathered, gathered_room * sizeof(word));
    }
    gathered[gathered_count++] = out(obj);
}

static void
hold(word object)
{
    struct view *view = lasting(object);
    long base = gathered_count;
    int held = gathering;
    if (!view) return;
    gathering = 1;
    if (view->lasts) {
        const VALUE *words = (const VALUE *)BODY(view);
        size_t count = view->size / sizeof(VALUE), i;
        for (i = 2; i < count; i++) if (!SPECIAL_CONST_P(words[i])) rb_gc_impl_mark_maybe(NULL, words[i]);
        object = side_variable(object, side_intern("__half__", 8));
    }
    else rb_gc_mark_children(NULL, BODY(view));
    gathering = held;
    side_hold(object, gathered + base, gathered_count - base);
    gathered_count = base;
}

static int bodied(VALUE v);

static void
renew(word *list, long count)
{
    struct view *view;
    long i;
    for (i = 0; i < count; i++) if ((view = lasting(list[i]))) view->stale = 0, hold(list[i]);
}

static void
stack_renew(struct frame *frame)
{
    for (; frame; frame = frame->below) renew(frame->touched, frame->touched_count);
}

static void
stack_gather(struct frame *frame, word low, word high)
{
    struct view *view;
    long i;
    for (; frame; frame = frame->below) {
        for (view = frame->views; view; view = view->line) gather_push(view->object);
        for (i = 0; i < frame->touched_count; i++) gather_push(frame->touched[i]);
    }
    for (low &= -sizeof(word); low < high; low += sizeof(word)) {
        word v = *(word *)low;
        if (inside(v) ? v > REGION && v < (word)edge && bodied(v) : side_within(v)) gather_push(v);
    }
}

long
far_stack(const struct stack *stack, const word **words)
{
    gathered_count = 0;
    gathering++;
    stack_gather(stack->now, stack->low, stack->high);
    gathering--;
    *words = gathered;
    return gathered_count;
}

void far_stack_renew(const struct stack *stack) { stack_renew(stack->now); }

static __attribute__((noinline)) word depth(void) { return (word)__builtin_frame_address(0); }

static void
frame_enter(struct frame *frame, struct call *call)
{
    static unsigned long serial;
    memset(frame, 0, sizeof(struct frame));
    frame->serial = ++serial;
    inner = 0;
    frame->below = now;
    frame->call = call;
    frame->arena = side_arena();
    now = frame;
    epoch++;
    names_meet();
}

static void
frame_drop(struct frame *frame)
{
    struct view *view, **place;
    struct scrap *scrap;
    free(frame->touched);
    while ((view = frame->views)) {
        VALUE raw = BODY(view);
        frame->views = view->line;
        for (place = slot(view->object); *place != view; place = &(*place)->next) ;
        *place = view->next;
        if (view->kind == KIND_LIST) {
            list_shelve(view);
            continue;
        }
        if (view->kind == KIND_INTEGER) rb_gc_obj_free(NULL, raw);
        view_free(view);
    }
    while ((scrap = frame->scraps)) {
        frame->scraps = scrap->next;
        if (inside((word)scrap->place)) view_free(VIEW((VALUE)scrap->place));
        else release(scrap->place);
        free(scrap);
    }
}

static void
frame_leave(struct frame *frame, word kept)
{
    struct view *view;
    long i;
    now = frame;
    bare = 0;
    settle();
    for (i = 0; i < frame->touched_count; i++) {
        if (!(view = lasting(frame->touched[i]))) continue;
        if (view->stale) continue;
        view->stale = 1;
        if (stale_count == stale_room) stales = realloc(stales, (stale_room = stale_room * 2 + 256) * sizeof(word));
        stales[stale_count++] = frame->touched[i];
    }
    frame_drop(frame);
    now = frame->below;
    side_arena_back(frame->arena, kept);
    epoch++;
}

void
far_release(void *place)
{
    struct view *view = place;
    releasing++;
    if (view->lasts) half_drop(view);
    else if (((struct RBasic *)BODY(view))->flags) rb_gc_obj_free(NULL, BODY(view));
    view_free(view);
    releasing--;
}

int
far_collect(void)
{
    struct frame frame;
    struct stack *stack;
    struct sheet *sheet;
    long i;
    if (starting || waiting_count || gathering || releasing) return 0;
    shelf_clear();
    side_literals_drop();
    for (sheet = sheets; sheet; sheet = sheet->next) if (sheet->dirty && sheet_waits(sheet)) return 0;
    __builtin_unwind_init();
    side_spans();
    gathering++;
    frame_enter(&frame, NULL);
    renew(stales, stale_count);
    stale_count = 0;
    stack_renew(now);
    for (stack = stacks; stack; stack = stack->next) stack_renew(stack->now);
    side_strands_renew();
    rb_gc_mark_roots(NULL, NULL);
    for (i = 0; i < address_count; i++) if (addresses[i]) gather_push(*addresses[i]);
    stack_gather(now, depth(), stack_end);
    for (stack = stacks; stack; stack = stack->next) stack_gather(stack->now, stack->low, stack->high);
    frame_leave(&frame, side_constant(KIND_NIL));
    shelf_clear();
    gathering--;
    side_collect(gathered, gathered_count);
    gathered_count = 0;
    epoch++;
    return 1;
}

void
far_stack_drop(const struct stack *stack)
{
    struct frame *frame;
    releasing++;
    for (frame = stack->now; frame; frame = frame->below) frame_drop(frame);
    releasing--;
}

static void
error_lend(void)
{
    if (ready) side_error_lend(out(rb_errinfo()));
}

#define AWAY(expression) (settle(), error_lend(), (expression))
#define BACK(result) back(result)

static word
back(word v)
{
    epoch++;
    names_meet();
    return v;
}

#define OUTWARD(argc, argv) outward_all((argc), (argv), ALLOCA_N(word, (argc) + 1))

static word *
outward_all(long argc, const VALUE *argv, word *place)
{
    long i;
    for (i = 0; i < argc; i++) place[i] = outward(argv[i]);
    return place;
}

struct own {
    void *body;
    word home;
    uint32_t name;
    int parted;
    struct own *next;
};

static struct own *owned[4096];

static struct own **
own_place(void *body)
{
    return &owned[((uintptr_t)body >> 4) % COUNT(owned)];
}

static int
shown(word v)
{
    enum kind kind = side_kind(v);
    return kind >= KIND_TEXT && kind <= KIND_INTEGER;
}

static struct own *
owner(void *body, word self)
{
    struct own *entry;
    for (entry = *own_place(body); entry; entry = entry->next) if (entry->body == body && side_is_a(self, entry->home)) return entry;
    return NULL;
}

int
root_owned(void *body, VALUE self)
{
    struct own *entry;
    if (bare || inner || loose(self) || !*own_place(body) || side_kind(outward(self)) == KIND_FOREIGN) return 0;
    entry = owner(body, outward(self));
    return entry && (!shown(outward(self)) || (entry->parted && !SPECIAL_CONST_P(self)));
}

VALUE
root_lent(void *body)
{
    struct own *entry;
    if (bare) return 0;
    for (entry = *own_place(body); entry; entry = entry->next) if (entry->body == body) return in(side_bearer(entry->home));
    return 0;
}

static uint32_t
own_name(struct own *entry)
{
    char text[256];
    long length;
    uint32_t name;
    snprintf(text, sizeof(text), "__own_%p_%s", (void *)entry->home, side_spelling(entry->name, &length));
    name = side_intern(text, (long)strlen(text));
    if (!side_class_responds(entry->home, name)) side_alias(entry->home, name, entry->name);
    return name;
}

static VALUE
own_with(void *body, VALUE self, int argc, const VALUE *argv, word block)
{
    word me = outward(self), *words = OUTWARD(argc, argv);
    struct own *entry = owner(body, me);
    return in(BACK(AWAY(side_send(me, own_name(entry), argc, words, block, 0))));
}

static word given(void) { return !now->call ? side_constant(KIND_NIL) : now->call->block ? now->call->outer : now->call->given; }
void root_load(VALUE path) { AWAY(side_load(StringValueCStr(path))); epoch++; }
VALUE root_started(VALUE klass, int argc, const VALUE *argv) { return rb_class_new_instance(argc, argv, klass); }
VALUE root_own(void *body, VALUE self, int argc, const VALUE *argv) { return own_with(body, self, argc, argv, given()); }
int
root_truth(void *body, VALUE self, int argc, const VALUE *argv)
{
    int told;
    if (__builtin_expect(side_away(), 0)) {
        root_return();
        told = root_truth(body, self, argc, argv);
        root_leave();
        return told;
    }
    return RTEST(own_with(body, self, argc, argv, side_constant(KIND_NIL)));
}

long root_count(void *body, VALUE self) { return NUM2LONG(own_with(body, self, 0, NULL, side_constant(KIND_NIL))); }

extern void *const *const root_allocating[];
extern void *const *const root_lacks[], *const *const root_turned[], *const *const root_making[], *const *const root_parted[], *const *const root_telling[], *const *const root_whole[];
extern const char *const root_yielded[];
extern void *const *const root_pairing[];

static int
listed(void *const *const *list, void *body)
{
    for (; *list; list++) if (**list == body) return 1;
    return 0;
}

static int
makes_far(void *body)
{
    int i, j;
    for (i = 0; root_making[i]; i++) {
        if (root_making[i][0] != body) continue;
        for (j = 1; root_making[i][j]; j++) {
            VALUE klass = *(const VALUE *)root_making[i][j];
            if (klass && !side_class_filled(outward(klass))) return 1;
        }
    }
    return 0;
}

static uint32_t above_mark(void) { return side_intern("__above__", 9); }
static uint32_t taken_mark(void) { return side_intern("__taken__", 9); }

static int
taken(word klass)
{
    word none = side_constant(KIND_NIL);
    for (; klass != none; klass = side_up(klass)) if (side_variable_p(klass, taken_mark())) return 1;
    return 0;
}

static uint32_t told_mark(void) { return side_intern("__told__", 8); }

static int
told(word klass)
{
    word none = side_constant(KIND_NIL);
    if (taken(klass)) return 0;
    for (; klass != none && side_up(klass) != none; klass = side_up(klass)) if (side_variable_p(klass, told_mark())) return 1;
    return 0;
}

static struct own allocating;

struct said { word home; uint32_t name; };
struct heir { word home; void (*unit)(void); };

static struct said *said;
static size_t said_count, said_room;
static int saying = 1;
static void (*unit_now)(void), (**halted)(void);
static int halted_count;
static struct heir *heirs;
static int heir_count;

static struct said *
said_at(word home, uint32_t name)
{
    size_t at = ((home >> 4) * 31 + name) * 0x9E3779B97F4A7C15UL % said_room;
    while (said[at].home && (said[at].home != home || said[at].name != name)) at = (at + 1) % said_room;
    return said + at;
}

static void
say(word home, uint32_t name)
{
    struct said *place;
    if (!saying) return;
    if (said_count * 2 >= said_room) {
        struct said *held = said;
        size_t room = said_room, i;
        said_room = room * 2 + 8192;
        said = calloc(said_room, sizeof(struct said));
        for (i = 0; i < room; i++) if (held[i].home) *said_at(held[i].home, held[i].name) = held[i];
        free(held);
    }
    place = said_at(home, name);
    if (!place->home) said_count++;
    place->home = home;
    place->name = name;
}

static int works_here(word home, void *body);

static int
known_whole(const struct heir *heir)
{
    int i;
    for (i = 0; i < halted_count; i++) if (halted[i] == heir->unit) return 0;
    return !said_at(heir->home, 0)->home;
}

static int
hides(word home, uint32_t name, void *body)
{
    return !said_at(home, name)->home && works_here(home, body);
}

static void
heirs_meet(void)
{
    int i;
    for (i = 0; i < heir_count; i++) if (known_whole(&heirs[i])) side_cover(heirs[i].home, hides);
    free(heirs);
    free(said);
    free(halted);
    saying = 0;
}

static int near_own(VALUE klass);
extern void *const *const root_runners[];
extern const struct root_stander { VALUE *const *place; const char *name; } root_standers[];

static int
running(word home, void *body)
{
    int i;
    word klass = side_singleton_p(home) ? side_bearer(home) : home;
    for (i = 0; root_standers[i].place; i++) if (**root_standers[i].place && outward(**root_standers[i].place) == klass) return listed(root_runners, body);
    return 0;
}

static int works_here(word home, void *body) { return !listed(root_lacks, body) && !running(home, body) && !makes_far(body); }

static int mixes(word klass) { return type_of(klass) == T_MODULE || side_class_made(klass); }

static void
define(VALUE klass, ID mid, VALUE (*body)(ANYARGS), int argc, enum access access)
{
    word home = outward(klass);
    uint32_t name = far_name(mid);
    struct own *entry;
    static word kept;
    int telling = listed(root_telling, (void *)body), parted = listed(root_parted, (void *)body), opens = parted || listed(root_turned, (void *)body), turned = opens || telling;
    say(home, name);
    if (starting && !allocating.body && side_defined_here(home, name) && listed(root_allocating, (void *)body)) {
        allocating.body = (void *)body;
        allocating.home = home;
        allocating.name = name;
        side_keep(home);
        own_name(&allocating);
    }
    if (starting && (side_defined_here(home, name) || (!opens && near_own(klass) && !side_singleton_p(home) && !taken(home) && side_class_responds(home, name)) || (!opens && side_singleton_p(home) && side_class_responds(home, name))) && (turned || !works_here(home, (void *)body))) {
        entry = malloc(sizeof(struct own));
        entry->body = (void *)body;
        entry->home = home;
        if (home != kept) side_keep(kept = home);
        entry->name = name;
        entry->parted = parted;
        entry->next = *own_place((void *)body);
        *own_place((void *)body) = entry;
        if (!turned || (!telling && (!side_class_filled(home) || told(home)))) return;
        own_name(entry);
    }
    if (body == (VALUE (*)(ANYARGS))rb_f_notimplement) return;
    side_define(home, name, (void *)body, argc, access, 0);
}

unsigned int root_index(void) { return now->call ? (unsigned int)now->call->index : 0; }
void root_indexed(VALUE klass, ID mid, void *body, int argc, unsigned int index) { say(outward(klass), far_name(mid)); if (starting && side_defined_here(outward(klass), far_name(mid))) return; side_define(outward(klass), far_name(mid), body, argc, ACCESS_PUBLIC, index); }

void (rb_define_method_id)(VALUE klass, ID mid, VALUE (*body)(ANYARGS), int argc) { define(klass, mid, body, argc, ACCESS_PUBLIC); }
void (rb_define_method)(VALUE klass, const char *name, VALUE (*body)(ANYARGS), int argc) { define(klass, rb_intern(name), body, argc, ACCESS_PUBLIC); }
void (rb_define_singleton_method)(VALUE obj, const char *name, VALUE (*body)(ANYARGS), int argc) { define(rb_singleton_class(obj), rb_intern(name), body, argc, ACCESS_PUBLIC); }
void (rb_define_protected_method)(VALUE klass, const char *name, VALUE (*body)(ANYARGS), int argc) { define(klass, rb_intern(name), body, argc, ACCESS_PROTECTED); }
void (rb_define_private_method)(VALUE klass, const char *name, VALUE (*body)(ANYARGS), int argc) { define(klass, rb_intern(name), body, argc, ACCESS_PRIVATE); }

void
rb_undef(VALUE klass, ID mid)
{
    say(outward(klass), 0);
    if (!starting) side_forget(outward(klass), far_name(mid), 0);
}

void rb_undef_method(VALUE klass, const char *name) { rb_undef(klass, rb_intern(name)); }

void
rb_alias(VALUE klass, ID mid, ID old)
{
    say(outward(klass), far_name(mid));
    if (starting && side_defined_here(outward(klass), far_name(mid))) return;
    side_alias(outward(klass), far_name(mid), far_name(old));
}

void rb_remove_method_id(VALUE klass, ID mid) { side_forget(outward(klass), far_name(mid), 1); }

static VALUE
attribute_get(VALUE self)
{
    return rb_attr_get(self, rb_intern_str(rb_sprintf("@%s", rb_id2name(rb_frame_this_func()))));
}

static VALUE
attribute_set(VALUE self, VALUE value)
{
    const char *name = rb_id2name(rb_frame_this_func());
    return rb_ivar_set(self, rb_intern_str(rb_sprintf("@%.*s", (int)strlen(name) - 1, name)), value);
}

void
rb_attr(VALUE klass, ID name, int need_reader, int need_writer, int honour_visibility)
{
    if (need_reader) define(klass, name, attribute_get, 0, ACCESS_PUBLIC);
    if (need_writer) define(klass, rb_intern_str(rb_sprintf("%s=", rb_id2name(name))), attribute_set, 1, ACCESS_PUBLIC);
}

static VALUE
allocate_far(VALUE klass)
{
    if (!allocating.body) return in(BACK(AWAY(side_make(KIND_OTHER, outward(klass)))));
    return in(BACK(AWAY(side_send(outward(klass), own_name(&allocating), 0, NULL, side_constant(KIND_NIL), 0))));
}

static void *far_makers[128];
static int far_maker_count;
#define FAR(n) static VALUE far_##n(VALUE klass) { return allocate_far(klass); }
#define FARS(X) X(0) X(1) X(2) X(3) X(4) X(5) X(6) X(7) X(8) X(9)
#define TENS(X, t) X(t##0) X(t##1) X(t##2) X(t##3) X(t##4) X(t##5) X(t##6) X(t##7) X(t##8) X(t##9)
#define ALL(X) FARS(X) TENS(X, 1) TENS(X, 2) TENS(X, 3) TENS(X, 4) TENS(X, 5) TENS(X, 6) TENS(X, 7) TENS(X, 8) TENS(X, 9)
ALL(FAR)
#define FAR_NAME(n) far_##n,
static const rb_alloc_func_t far_bodies[] = { ALL(FAR_NAME) };

static rb_alloc_func_t
far_body(void *func)
{
    int i;
    for (i = 0; i < far_maker_count && far_makers[i] != func; i++) ;
    if (i == (int)(sizeof(far_bodies) / sizeof(*far_bodies))) absent("one more allocator");
    if (i == far_maker_count) far_makers[far_maker_count++] = func;
    return far_bodies[i];
}

static uint32_t far_maker(void) { return side_intern("__far_maker__", 13); }

void *
root_carried(size_t size, size_t body, size_t data)
{
    struct call *call = now->call;
    if (!call || !call->block) absent("what a block of C carries");
    if (!call->carried) {
        call->carried = calloc(1, size);
        call->place = data;
        *(void **)((char *)call->carried + body) = call->body;
        *(VALUE *)((char *)call->carried + data) = in(call->extra);
    }
    return call->carried;
}

rb_alloc_func_t
rb_get_alloc_func(VALUE klass)
{
    word home, none = side_constant(KIND_NIL);
    for (home = outward(klass); home != none; home = side_up(home)) {
        word made;
        if (side_variable_p(home, far_maker())) return far_body((void *)NUM2ULONG(in(side_variable(home, far_maker()))));
        if (!side_variable_p(home, maker())) continue;
        made = side_variable(home, maker());
        if (side_kind(made) == KIND_FALSE) return NULL;
        return side_class_filled(outward(klass)) ? (rb_alloc_func_t)NUM2ULONG(in(made)) : far_body((void *)NUM2ULONG(in(made)));
    }
    return allocate_far;
}

static int filled(word v) { return rb_get_alloc_func(in(side_real_class(side_class_of(v)))) != allocate_far; }

static int
far_filled(word v)
{
    rb_alloc_func_t make = rb_get_alloc_func(in(side_real_class(side_class_of(v))));
    int i;
    for (i = 0; i < far_maker_count; i++) if (far_bodies[i] == make) return 1;
    return 0;
}

static uint32_t far_mark(void) { return side_intern("__far__", 7); }

static word
far_made(word klass)
{
    side_variable_set(klass, far_mark(), side_constant(KIND_TRUE));
    return klass;
}

static int near_own(VALUE klass) { return starting && side_kind(side_variable(outward(klass), side_intern("__own__", 7))) == KIND_TRUE; }

static enum kind probed;
static int probing;

static void
take(word klass)
{
    side_class_take(klass, side_variable_p(klass, above_mark()) ? side_variable(klass, above_mark()) : side_constant(KIND_NIL));
    side_variable_set(klass, side_intern("__own__", 7), side_constant(KIND_NIL));
    side_variable_set(klass, taken_mark(), side_constant(KIND_TRUE));
    far_made(klass);
}

static int
leaning(void *func)
{
    const struct root_lean *lean;
    for (lean = root_leans; lean->maker; lean++) if (*lean->maker == func && (!*lean->home || near_own(*lean->home))) return 1;
    return 0;
}

static int
foreign_maker(VALUE klass, rb_alloc_func_t func)
{
    if (!listed(root_whole, (void *)func) || leaning((void *)func)) return 0;
    probed = KIND_NIL;
    probing = 1;
    func(klass);
    probing = 0;
    return probed == KIND_FOREIGN;
}

void
rb_define_alloc_func(VALUE klass, rb_alloc_func_t func)
{
    if (near_own(klass) && !side_class_made(outward(klass)) && foreign_maker(klass, func)) take(outward(klass));
    if (near_own(klass)) side_variable_set(outward(klass), told_mark(), side_constant(KIND_TRUE));
    if (near_own(klass)) {
        side_variable_set(outward(klass), far_maker(), outward(ULONG2NUM((unsigned long)func)));
        return;
    }
    side_variable_set(outward(klass), maker(), outward(ULONG2NUM((unsigned long)func)));
    side_class_bearing(outward(klass), side_variable_p(outward(klass), far_mark()) ? 2 : 1);
}

void
rb_undef_alloc_func(VALUE klass)
{
    if (near_own(klass)) side_variable_set(outward(klass), told_mark(), side_constant(KIND_TRUE));
    if (near_own(klass) && side_class_filled(outward(klass))) return;
    side_variable_set(outward(klass), maker(), side_constant(KIND_FALSE));
    if (!near_own(klass)) side_class_bearing(outward(klass), 0);
}

static void
absent_making(VALUE klass)
{
    char text[200];
    VALUE path = rb_class_path(klass);
    snprintf(text, sizeof(text), "allocation of %s by C", StringValueCStr(path));
    absent(text);
}

static void
absent_owner(VALUE klass)
{
    char text[200];
    VALUE path = rb_class_path(klass);
    snprintf(text, sizeof(text), "content of %s for C", StringValueCStr(path));
    absent(text);
}

static struct view *
adopt(word v)
{
    rb_alloc_func_t make = rb_get_alloc_func(in(side_real_class(side_class_of(v))));
    word held = adopting;
    if (told(side_real_class(side_class_of(v)))) absent_owner(in(side_real_class(side_class_of(v))));
    if (!make) absent("allocator");
    adopting = v;
    make(in(side_real_class(side_class_of(v))));
    if (adopting) absent("allocator of another kind");
    adopting = held;
    return side_foreign(v);
}

VALUE rb_backref_get(void) { return in(side_scoped(SCOPED_MATCH)); }

extern const struct root_special { const char *name; void *body; int argc; } root_specials[];

void
rb_backref_set(VALUE v)
{
    static word last;
    word klass = side_real_class(side_class_of(outward(v)));
    int i;
    side_scoped_set(SCOPED_MATCH, outward(v));
    if (NIL_P(v) || klass == last) return;
    last = klass;
    for (i = 0; root_specials[i].name; i++) {
        uint32_t name = side_intern(root_specials[i].name, (long)strlen(root_specials[i].name));
        if (!side_class_responds(klass, name)) side_define(klass, name, root_specials[i].body, root_specials[i].argc, ACCESS_PUBLIC, 0);
    }
}

VALUE rb_lastline_get(void) { return in(side_scoped(SCOPED_LINE)); }
int ruby_stack_check(void) { side_stack_check(); return 0; }
void root_lift(int count) { side_lift(count > 0 ? count + 1 : count - 1); }
void rb_lastline_set(VALUE v) { side_scoped_set(SCOPED_LINE, outward(v)); }

static int
settled(word space, uint32_t name, int more)
{
    static struct { word space; uint32_t name; } *list;
    static int count, room;
    int i;
    for (i = 0; !more && i < count; i++) if (list[i].space == space && list[i].name == name) return 1;
    if (!more) return 0;
    if (count == room) list = realloc(list, (room = room * 2 + 256) * sizeof(*list));
    list[count].space = space;
    list[count++].name = name;
    return 1;
}

static VALUE
class_at(VALUE outer, ID id, VALUE super, int module)
{
    word space = outer ? outward(outer) : side_outermost(), nil = side_constant(KIND_NIL), made;
    uint32_t name = far_name(id);
    int held = side_constant_p(space, name, 1);
    made = BACK(AWAY(side_class_at(space, name, super ? outward(super) : nil, module)));
    if (starting) settled(space, name, 1);
    if (starting && held && super && side_up(made) == outward(super)) {
        heirs = realloc(heirs, (heir_count + 1) * sizeof(*heirs));
        heirs[heir_count++] = (struct heir){made, unit_now};
    }
    if (starting && held && super && side_up(made) != outward(super)) side_variable_set(made, above_mark(), outward(super));
    if (!held) far_made(made);
    else if (starting && !side_variable_p(made, taken_mark()) && taken(made)) take(made);
    else if (starting && !taken(made)) side_variable_set(made, side_intern("__own__", 7), side_constant(KIND_TRUE));
    return in(made);
}

VALUE (rb_define_class)(const char *name, VALUE super) { return class_at(0, rb_intern(name), super, 0); }
VALUE (rb_define_class_under)(VALUE outer, const char *name, VALUE super) { return class_at(outer, rb_intern(name), super, 0); }
VALUE rb_define_class_id_under(VALUE outer, ID id, VALUE super) { return class_at(outer, id, super, 0); }
VALUE (rb_define_module)(const char *name) { return class_at(0, rb_intern(name), 0, 1); }
VALUE (rb_define_module_under)(VALUE outer, const char *name) { return class_at(outer, rb_intern(name), 0, 1); }
VALUE rb_define_module_id_under(VALUE outer, ID id) { return class_at(outer, id, 0, 1); }
VALUE rb_define_class_id(ID id, VALUE super) { return rb_class_new(super ? super : rb_cObject); }
VALUE rb_class_new(VALUE super) { return in(BACK(AWAY(far_made(side_class_new(outward(super), 0))))); }
VALUE rb_module_new(void) { return in(side_class_new(side_constant(KIND_NIL), 1)); }
VALUE rb_singleton_class(VALUE obj) { return in(BACK(AWAY(side_single(outward(obj))))); }
VALUE rb_class_get_superclass(VALUE klass) { word up = side_up(outward(klass)); return side_kind(up) == KIND_NIL ? Qfalse : in(up); }
VALUE rb_class_superclass(VALUE klass) { return in(side_up(outward(klass))); }
VALUE root_path(void) { return in(side_script()); }
VALUE root_real(VALUE klass) { return in(side_real_class(outward(klass))); }
VALUE rb_obj_class(VALUE obj) { return in(side_real_class(side_class_of(outward(obj)))); }
VALUE rb_obj_is_kind_of(VALUE obj, VALUE klass) { return TRUTH(side_is_a(outward(obj), outward(klass))); }
void rb_include_module(VALUE klass, VALUE module) { if (!starting || !side_is_a(outward(klass), outward(module))) AWAY(side_include(outward(klass), outward(module), 0)); epoch++; }
void rb_prepend_module(VALUE klass, VALUE module) { AWAY(side_include(outward(klass), outward(module), 1)); epoch++; }
void rb_set_class_path_string(VALUE klass, VALUE outer, VALUE name) { side_path_set(outward(klass), outward(outer), far_name(rb_intern_str(name))); }
VALUE rb_class_path(VALUE klass) { return in(side_path(outward(klass))); }

static VALUE
called(VALUE recv, ID mid, int argc, const VALUE *argv, word block, int keywords)
{
    word self = outward(recv), *words = OUTWARD(argc, argv);
    uint32_t name = far_name(mid);
    return in(BACK(AWAY(side_send(self, name, argc, words, block, keywords))));
}

VALUE rb_funcallv(VALUE recv, ID mid, int argc, const VALUE *argv) { return called(recv, mid, argc, argv, side_constant(KIND_NIL), 0); }
VALUE rb_funcallv_kw(VALUE recv, ID mid, int argc, const VALUE *argv, int kw) { return called(recv, mid, argc, argv, side_constant(KIND_NIL), kw); }
VALUE rb_funcallv_public(VALUE recv, ID mid, int argc, const VALUE *argv) { return called(recv, mid, argc, argv, side_constant(KIND_NIL), 0); }
VALUE rb_funcallv_public_kw(VALUE recv, ID mid, int argc, const VALUE *argv, int kw) { return called(recv, mid, argc, argv, side_constant(KIND_NIL), kw); }
VALUE rb_funcall_with_block(VALUE recv, ID mid, int argc, const VALUE *argv, VALUE block) { return called(recv, mid, argc, argv, outward(block), 0); }
VALUE rb_funcall_with_block_kw(VALUE recv, ID mid, int argc, const VALUE *argv, VALUE block, int kw) { return called(recv, mid, argc, argv, outward(block), kw); }
VALUE rb_funcall_passing_block(VALUE recv, ID mid, int argc, const VALUE *argv) { return called(recv, mid, argc, argv, given(), 0); }
VALUE rb_funcall_passing_block_kw(VALUE recv, ID mid, int argc, const VALUE *argv, int kw) { return called(recv, mid, argc, argv, given(), kw); }

#define COLLECT(argc, last) \
    VALUE *argv = ALLOCA_N(VALUE, (argc) + 1); \
    do { \
        va_list ap; \
        int i; \
        va_start(ap, last); \
        for (i = 0; i < (argc); i++) argv[i] = va_arg(ap, VALUE); \
        va_end(ap); \
    } while (0)

VALUE
(rb_funcall)(VALUE recv, ID mid, int n, ...)
{
    COLLECT(n, n);
    return rb_funcallv(recv, mid, n, argv);
}

int
rb_obj_respond_to(VALUE obj, ID mid, int whole)
{
    static ID asked;
    word own = outward(obj), klass = side_class_of(own);
    if (!asked) asked = rb_intern("respond_to?");
    if (!side_responds(own, far_name(asked)) || (whole && side_native(klass, far_name(asked)) && side_responds(own, far_name(mid)))) return BACK(AWAY(side_responds(own, far_name(mid))));
    return RB_TEST(whole && side_arity(klass, far_name(asked)) != 1 ? rb_funcall(obj, asked, 2, ID2SYM(mid), Qtrue) : rb_funcall(obj, asked, 1, ID2SYM(mid)));
}

int rb_respond_to(VALUE obj, ID mid) { return rb_obj_respond_to(obj, mid, 0); }

VALUE
rb_check_funcall_kw(VALUE recv, ID mid, int argc, const VALUE *argv, int kw)
{
    return rb_obj_respond_to(recv, mid, 1) ? rb_funcallv_kw(recv, mid, argc, argv, kw) : Qundef;
}

VALUE rb_check_funcall(VALUE recv, ID mid, int argc, const VALUE *argv) { return rb_check_funcall_kw(recv, mid, argc, argv, 0); }
int rb_method_boundp(VALUE klass, ID id, int ex) { return side_class_responds(outward(klass), far_name(id)); }
int
root_method(VALUE klass, ID id, void **body, VALUE *home)
{
    word found = 0;
    if (!side_method(outward(klass), far_name(id), body, &found)) return 0;
    *home = in(found);
    return 1;
}

void *
root_scrap(unsigned long size)
{
    VALUE place = BODY(view_new(size));
    discard((void *)place);
    return (void *)place;
}

int rb_method_basic_definition_p(VALUE klass, ID mid) { return side_native(outward(klass), far_name(mid)); }

VALUE
rb_call_super_kw(int argc, const VALUE *argv, int kw)
{
    word *words = OUTWARD(argc, argv);
    if (!now->call) absent("super");
    return in(BACK(AWAY(side_super(now->call->home, now->call->self, now->call->name, argc, words, given(), kw))));
}

VALUE rb_call_super(int argc, const VALUE *argv) { return rb_call_super_kw(argc, argv, rb_keyword_given_p()); }
VALUE rb_current_receiver(void) { return now->call ? in(now->call->self) : Qnil; }
ID rb_frame_this_func(void) { return now->call ? near_name(now->call->name) : 0; }

ID
root_last(void)
{
    struct frame *frame = now;
    while (frame && !(frame->call && frame->call->name)) frame = frame->below;
    return frame ? near_name(frame->call->name) : 0;
}

ID rb_frame_callee(void) { return rb_frame_this_func(); }
int rb_keyword_given_p(void) { return now->call ? now->call->keywords : 0; }
int rb_block_given_p(void) { return side_kind(given()) != KIND_NIL; }
void rb_need_block(void) { if (!rb_block_given_p()) rb_raise(rb_eLocalJumpError, "no block given (yield)"); }

static VALUE
yield(int argc, const VALUE *argv)
{
    word *words = OUTWARD(argc, argv);
    rb_need_block();
    return in(BACK(AWAY(side_yield(given(), argc, words))));
}

VALUE rb_yield(VALUE val) { return RB_UNDEF_P(val) ? yield(0, NULL) : yield(1, &val); }
VALUE root_spread(VALUE ary) { return rb_block_given_p() && rb_proc_lambda_p(rb_block_proc()) == Qtrue && rb_proc_arity(rb_block_proc()) != 1 ? rb_yield_splat(ary) : rb_yield(ary); }
VALUE rb_yield_values2(int n, const VALUE *argv) { return yield(n, argv); }
VALUE rb_yield_values_kw(int n, const VALUE *argv, int kw) { return yield(n, argv); }

VALUE
(rb_yield_values)(int n, ...)
{
    COLLECT(n, n);
    return yield(n, argv);
}

VALUE rb_yield_splat_kw(VALUE ary, int kw) { return yield((int)rb_array_len((VALUE)root_view(ary, 0)), rb_array_const_ptr((VALUE)root_view(ary, 0))); }
VALUE rb_yield_splat(VALUE ary) { return rb_yield_splat_kw(ary, 0); }
VALUE rb_yield_block(VALUE yielded, VALUE extra, int argc, const VALUE *argv, VALUE block) { return yield(argc, argv); }

static int marking;
void root_marked(int marked) { marking = marked / 2; }

static word
block_new(rb_block_call_func_t body, VALUE extra)
{
    word made = side_block((void *)body, outward(extra), now->call ? now->call->name : side_intern("", 0), given());
    if (marking) side_block_marks(made, marking * BLOCK_MARKED);
    marking = 0;
    return made;
}

static VALUE
missing(VALUE yielded, VALUE extra, int argc, const VALUE *argv, VALUE block)
{
    *(int *)(extra & ~(VALUE)1) = 1;
    return Qnil;
}

VALUE
root_present(void *body, VALUE self, int argc, const VALUE *argv)
{
    int lost __attribute__((aligned(8))) = 0;
    VALUE result = own_with(body, self, argc, argv, block_new(missing, (VALUE)&lost | 1));
    return lost ? Qundef : result;
}

struct walk {
    int (*step)(VALUE, VALUE, VALUE);
    VALUE data;
    char *gone;
    long at, room, count;
    int over;
} __attribute__((aligned(8)));

static VALUE
walk_step(VALUE yielded, VALUE extra, int argc, const VALUE *argv, VALUE block)
{
    struct walk *walk = (struct walk *)(extra & ~(VALUE)1);
    const VALUE *pair = walk->over ? NULL : argc > 1 ? argv : rb_array_const_ptr((VALUE)root_view(yielded, 0));
    long at = walk->at++;
    int answer = walk->over ? ST_CONTINUE : walk->step(pair[0], pair[1], walk->data);
    if (answer == ST_DELETE) {
        if (at >= walk->room) {
            walk->gone = realloc(walk->gone, at * 2 + 64);
            memset(walk->gone + walk->room, 0, at * 2 + 64 - walk->room);
            walk->room = at * 2 + 64;
        }
        walk->gone[at] = 1;
        walk->count++;
    }
    if (answer == ST_STOP) walk->over = 1;
    return Qnil;
}

static VALUE
walk_gone(VALUE yielded, VALUE extra, int argc, const VALUE *argv, VALUE block)
{
    struct walk *walk = (struct walk *)(extra & ~(VALUE)1);
    long at = walk->at++;
    return TRUTH(at < walk->room && walk->gone[at]);
}

struct walked {
    void *body;
    VALUE self;
    struct walk *walk;
};

static VALUE
walk_body(VALUE data)
{
    struct walked *walked = (struct walked *)data;
    return own_with(walked->body, walked->self, 0, NULL, block_new(walk_step, (VALUE)walked->walk | 1));
}

void
root_walk(void *each, void *away, VALUE self, void *step, VALUE data)
{
    struct walk walk = {(int (*)(VALUE, VALUE, VALUE))step, data, NULL, 0, 0, 0, 0};
    struct walked walked = {each, self, &walk};
    int state;
    rb_protect(walk_body, (VALUE)&walked, &state);
    walk.at = 0;
    if (walk.count) own_with(away, self, 0, NULL, block_new(walk_gone, (VALUE)&walk | 1));
    free(walk.gone);
    if (state) rb_jump_tag(state);
}

VALUE
root_alike(VALUE one, VALUE two)
{
    const word *left, *right;
    long count, other;
    settle();
    side_list(outward(one), &left, &count);
    side_list(outward(two), &right, &other);
    return TRUTH(count == other && !memcmp(left, right, count * sizeof(word)));
}

VALUE
root_traced(void *list, VALUE self, int argc, const VALUE *argv, int least)
{
    VALUE level = argc ? argv[0] : INT2FIX(least), given[2], found;
    long i;
    if (FIXNUM_P(level)) {
        given[0] = FIX2LONG(level) < 0 ? level : LONG2FIX(FIX2LONG(level) + 1);
        given[1] = argc > 1 ? argv[1] : Qnil;
        found = root_own(list, self, argc > 1 ? 2 : 1, given);
    }
    else {
        given[0] = INT2FIX(1);
        found = rb_ary_aref(1, &level, root_own(list, self, 1, given));
    }
    for (i = 0; !NIL_P(found) && i < rb_array_len((VALUE)root_view(found, 0)); i++) rb_yield(rb_ary_entry(found, i));
    return Qnil;
}

int root_near(VALUE v) { return !bare && !SPECIAL_CONST_P(v) && !loose(v) && side_kind(v) == KIND_OTHER; }

VALUE
root_member(VALUE v, long place)
{
    VALUE names = rb_struct_s_members(rb_obj_class(v));
    return called(v, rb_sym2id(rb_array_const_ptr((VALUE)root_view(names, 0))[place]), 0, NULL, side_constant(KIND_NIL), 0);
}

VALUE rb_block_proc(void) { rb_need_block(); return in(given()); }
VALUE rb_obj_is_proc(VALUE v) { return TRUTH(side_block_p(outward(v))); }
VALUE
root_counted(rb_block_call_func_t body, VALUE extra, int least, int most)
{
    VALUE made = in(block_new(body, extra));
    side_block_count(outward(made), least, most, 1);
    return made;
}

VALUE rb_proc_new(rb_block_call_func_t body, VALUE extra) { return in(block_new(body, extra)); }

struct trial {
    VALUE (*body)(VALUE);
    VALUE data, plain;
};

static int living(VALUE v) { return inside(v) || (!(v % sizeof(VALUE)) && !loose(v) && !side_dead(v)); }

static word
trial_body(void *data)
{
    struct trial *trial = data;
    word result;
    epoch++;
    result = trial->plain = trial->body(trial->data);
    result = SPECIAL_CONST_P(result) || !living(result) ? side_constant(KIND_NIL) : outward(result);
    settle();
    return result;
}

static VALUE
attempt(VALUE (*body)(VALUE), VALUE data, int *error)
{
    struct trial trial = {body, data};
    struct frame *frame = now;
    struct leap *leap = leaps;
    word result = BACK(AWAY(side_protect(trial_body, &trial, error)));
    now = frame;
    leaps = leap;
    return *error || (!SPECIAL_CONST_P(trial.plain) && living(trial.plain)) ? in(result) : trial.plain;
}

NORETURN(static void leap_to(struct leap *leap, VALUE value));
static void
leap_to(struct leap *leap, VALUE value)
{
    leap->value = value;
    settle();
    side_raise(leap->token);
}

static VALUE
leap_over(VALUE (*body)(VALUE), VALUE data, VALUE tag)
{
    struct leap leap = {leaps, now, side_error_new(), Qnil, tag};
    int error;
    VALUE result;
    leaps = &leap;
    result = attempt(body, data, &error);
    leaps = leap.outer;
    if (!error) return result;
    if (out(result) != leap.token) side_raise(out(result));
    return leap.value;
}

struct sending {
    VALUE recv;
    ID mid;
    int argc;
    const VALUE *argv;
    word block;
    int keywords;
};

static VALUE
sending_body(VALUE data)
{
    struct sending *sending = (struct sending *)data;
    return called(sending->recv, sending->mid, sending->argc, sending->argv, sending->block, sending->keywords);
}

int
root_marks(VALUE block)
{
    int marks = side_block_marks(outward(block), 0);
    return marks & BLOCK_OWN ? marks / BLOCK_MARKED * 2 + 1 : 0;
}

int
far_asks(int (*teller)(void), word block)
{
    struct call asked = {0}, *call = now->call;
    int told;
    asked.home = side_constant(KIND_NIL);
    asked.given = block;
    now->call = &asked;
    told = teller();
    now->call = call;
    return told;
}

static void
pairs_note(void)
{
    struct own *entry;
    int i;
    for (i = 0; root_pairing[i]; i++) for (entry = *own_place(root_pairing[i][0]); entry; entry = entry->next) if (entry->body == root_pairing[i][0]) side_pair_note(entry->home, entry->name, (int (*)(void))root_pairing[i][1]);
}

static VALUE
sent(VALUE obj, ID mid, int argc, const VALUE *argv, word block, int kw)
{
    struct sending sending = {obj, mid, argc, argv, block, kw};
    return leap_over(sending_body, (VALUE)&sending, Qundef);
}

VALUE rb_block_call_kw(VALUE obj, ID mid, int argc, const VALUE *argv, rb_block_call_func_t body, VALUE data, int kw) { return sent(obj, mid, argc, argv, body ? block_new(body, data) : given(), kw); }

VALUE (rb_block_call)(VALUE obj, ID mid, int argc, const VALUE *argv, rb_block_call_func_t body, VALUE data) { return rb_block_call_kw(obj, mid, argc, argv, body, data, 0); }

VALUE
root_sent(VALUE obj, ID mid, int argc, const VALUE *argv, rb_block_call_func_t body, int least, int most, VALUE data)
{
    word block = block_new(body, data);
    side_block_count(block, least, most, 0);
    return sent(obj, mid, argc, argv, block, 0);
}

void
rb_iter_break_value(VALUE val)
{
    struct leap *leap = leaps;
    while (leap && !RB_UNDEF_P(leap->tag)) leap = leap->outer;
    if (!leap) rb_raise(rb_eLocalJumpError, "break from proc-closure");
    leap_to(leap, val);
}

void rb_iter_break(void) { rb_iter_break_value(Qnil); }

struct catching {
    rb_block_call_func_t body;
    VALUE tag;
    VALUE data;
};

static VALUE
catching_body(VALUE data)
{
    struct catching *catching = (struct catching *)data;
    return catching->body(catching->tag, catching->data, 1, &catching->tag, Qnil);
}

VALUE
rb_catch_obj(VALUE tag, rb_block_call_func_t body, VALUE data)
{
    struct catching catching = {body, tag, data};
    return leap_over(catching_body, (VALUE)&catching, tag);
}

void throw_far(VALUE tag, VALUE value) __attribute__((noreturn));

void
rb_throw_obj(VALUE tag, VALUE value)
{
    struct leap *leap = leaps;
    while (leap && leap->tag != tag) leap = leap->outer;
    if (leap) leap_to(leap, value);
    throw_far(tag, value);
}

void
rb_exc_raise(VALUE error)
{
    word v = outward(error);
    if (rb_eSystemExit && rb_obj_is_kind_of(error, rb_eSystemExit) == Qtrue) side_ending(v, NUM2INT(rb_funcall(error, rb_intern("status"), 0)));
    settle();
    side_raise(v);
}
void rb_exc_fatal(VALUE exc) { rb_exc_raise(exc); }

struct started { VALUE (*body)(void *); void *data; };

static VALUE
started_body(VALUE item, VALUE extra, int argc, const VALUE *argv, VALUE block)
{
    struct started *place = (struct started *)NUM2ULL(extra), started = *place;
    free(place);
    return started.body(started.data);
}

VALUE
rb_thread_create(VALUE (*body)(void *), void *data)
{
    struct started *place = malloc(sizeof(struct started));
    word home, made;
    uint32_t name = side_intern("new", 3);
    if (!place) rb_memerror();
    *place = (struct started){body, data};
    home = outward(rb_cThread);
    made = block_new(started_body, ULL2NUM((uintptr_t)place));
    return in(BACK(AWAY(side_send(home, name, 0, NULL, made, 0))));
}

static __thread struct { rb_unblock_function_t *body; void *data; } waking;

void root_wake(rb_unblock_function_t *body, void *data) { waking.body = body; waking.data = data; }
void root_leave(void) { side_leave(waking.body, waking.data); }

void
root_return(void)
{
    word error;
    if (side_away() && (error = side_return())) side_raise(error);
}

static void
turned(long long wait)
{
    word error = 0;
    AWAY(side_turn(wait, &error));
    epoch++;
    if (error) side_raise(error);
}

void rb_thread_schedule(void) { turned(0); }

void rb_thread_sleep_forever(void) { turned(-1); }
void rb_thread_wait_for(struct timeval time) { turned(time.tv_sec < 0 ? 0 : time.tv_sec > INT_MAX ? INT_MAX * 1000000LL : time.tv_sec * 1000000LL + time.tv_usec); }

void *
rb_thread_call_with_gvl(void *(*body)(void *), void *data)
{
    void *result;
    int away = side_away();
    root_return();
    result = body(data);
    if (away) root_leave();
    return result;
}

__attribute__((visibility("default"))) void
root_opened(void)
{
    side_uncover();
    side_open();
}
int root_seated(void) { return side_seated(); }
int root_known(void) { return side_known(); }

void
root_stack(struct stack *stack)
{
    settle();
    *stack = (struct stack){ .now = now, .leaps = leaps, .low = (word)__builtin_frame_address(0), .high = stack_end };
}

void
root_unstack(const struct stack *stack)
{
    now = stack->now;
    leaps = stack->leaps;
    stack_end = stack->high;
    epoch++;
}

void
root_keep(struct stack *stack)
{
    root_stack(stack);
    stack->place = &stacks;
    if ((stack->next = stacks)) stacks->place = &stack->next;
    stacks = stack;
}

void
root_back(const struct stack *stack)
{
    if ((*stack->place = stack->next)) stack->next->place = stack->place;
    root_unstack(stack);
}

void
root_fresh(uintptr_t end)
{
    now = NULL;
    leaps = NULL;
    stack_end = end;
    epoch++;
}

static struct lead { int (*body)(void *, int); void *thread; int given; } lead;

static word
lead_step(void *data)
{
    lead.body(lead.thread, lead.given);
    settle();
    return side_constant(KIND_NIL);
}

static void
lead_body(word *error)
{
    struct frame frame;
    int failed;
    word result;
    VALUE held = rb_errinfo();
    frame_enter(&frame, NULL);
    result = side_protect(lead_step, NULL, &failed);
    frame_leave(&frame, result);
    rb_set_errinfo(held);
    if (failed) *error = result;
}

int
root_lead(void *body, void *thread, int given, int *told)
{
    word error = 0;
    struct lead next = {(int (*)(void *, int))body, thread, given};
    settle();
    lead = next;
    if (!side_lead(lead_body, &error)) return 0;
    if (error) side_raise(error);
    *told = 0;
    return 1;
}

static void
strand_begin(
void (*step)(void *), void *data, word end)
{
    struct frame frame;
    now = NULL;
    leaps = NULL;
    stack_end = end;
    frame_enter(&frame, NULL);
    step(data);
    frame_leave(&frame, side_constant(KIND_NIL));
}

VALUE rb_fiber_new(rb_block_call_func_t func, VALUE data) { return in(BACK(AWAY(side_strand_new(side_block((void *)func, outward(data), 0, side_constant(KIND_NIL)))))); }
VALUE rb_fiber_current(void) { return in(side_strand_now()); }
VALUE rb_fiber_alive_p(VALUE fiber) { return TRUTH(side_strand_alive(outward(fiber))); }

VALUE
rb_fiber_resume_kw(VALUE fiber, int argc, const VALUE *argv, int kw_splat)
{
    word *words = ALLOCA_N(word, argc + 1), result;
    int i, failed;
    for (i = 0; i < argc; i++) words[i] = outward(argv[i]);
    settle();
    result = side_strand_resume(outward(fiber), argc, words, kw_splat, strand_begin, &failed);
    if (failed) side_raise(result);
    return in(BACK(result));
}

VALUE
rb_fiber_yield(int argc, const VALUE *argv)
{
    word *words = ALLOCA_N(word, argc + 1), result;
    int i;
    for (i = 0; i < argc; i++) words[i] = outward(argv[i]);
    settle();
    result = side_strand_yield(argc, words);
    return in(BACK(result));
}

VALUE rb_fiber_resume(VALUE fiber, int argc, const VALUE *argv) { return rb_fiber_resume_kw(fiber, argc, argv, RB_NO_KEYWORDS); }
VALUE rb_fiber_yield_kw(int argc, const VALUE *argv, int kw_splat) { return rb_fiber_yield(argc, argv); }

static VALUE passing;
static int passing_known;

VALUE
rb_protect(VALUE (*body)(VALUE), VALUE data, int *state)
{
    int error;
    VALUE result = attempt(body, data, &error);
    if (state) *state = error ? RAISED : 0;
    if (error) {
        if (!passing_known) rb_gc_register_address(&passing), passing_known = 1;
        passing = rb_obj_is_kind_of(result, rb_eException) ? 0 : result;
        if (!passing) rb_set_errinfo(result);
    }
    return error ? Qnil : result;
}

const VALUE root_none = Qundef;

void
rb_jump_tag(int state)
{
    VALUE held = passing;
    passing = 0;
    if (held) rb_exc_raise(held);
    rb_exc_raise(rb_errinfo());
}

struct telling {
    void *body;
    int argc;
    const VALUE *argv;
};

static VALUE
telling_body(VALUE data)
{
    struct telling *telling = (struct telling *)data;
    return root_own(telling->body, root_lent(telling->body), telling->argc, telling->argv);
}

int
root_told(void *body, int argc, const VALUE *argv)
{
    struct telling telling = {body, argc, argv};
    int state;
    VALUE result = rb_protect(telling_body, (VALUE)&telling, &state);
    return state ? state : RTEST(result);
}

VALUE
rb_ensure(VALUE (*body)(VALUE), VALUE data, VALUE (*last)(VALUE), VALUE last_data)
{
    int error;
    VALUE result = attempt(body, data, &error);
    last(last_data);
    if (error) rb_exc_raise(result);
    return result;
}

VALUE
rb_vrescue2(VALUE (*body)(VALUE), VALUE data, VALUE (*other)(VALUE, VALUE), VALUE other_data, va_list args)
{
    int error;
    VALUE result = attempt(body, data, &error), klass, held = rb_errinfo();
    if (!error) return result;
    while ((klass = va_arg(args, VALUE)) != 0) {
        if (!side_is_a(out(result), outward(klass))) continue;
        if (!other) return Qnil;
        rb_set_errinfo(result);
        result = other(other_data, result);
        rb_set_errinfo(held);
        return result;
    }
    rb_exc_raise(result);
}

VALUE
(rb_rescue2)(VALUE (*body)(VALUE), VALUE data, VALUE (*other)(VALUE, VALUE), VALUE other_data, ...)
{
    va_list args;
    VALUE result;
    va_start(args, other_data);
    result = rb_vrescue2(body, data, other, other_data, args);
    va_end(args);
    return result;
}

void rb_error_arity(int argc, int least, int most) { settle(); side_argument_count(argc, least, most); }
VALUE rb_f_notimplement(int argc, const VALUE *argv, VALUE obj, VALUE marker) { absent(rb_id2name(rb_frame_this_func())); }

VALUE rb_attr_get(VALUE obj, ID name) { return in(side_variable(outward(obj), far_name(name))); }
VALUE rb_ivar_get(VALUE obj, ID name) { return rb_attr_get(obj, name); }
void
rb_freeze_singleton_class(VALUE obj)
{
    if (!SPECIAL_CONST_P(obj) && side_frozen(outward(obj))) side_freeze(outward(obj));
}

VALUE
root_named(VALUE klass, _Bool *lasting)
{
    VALUE path = rb_class_path(klass);
    *lasting = StringValueCStr(path)[0] && StringValueCStr(path)[0] != '#';
    return *lasting ? path : Qnil;
}

VALUE root_looked(VALUE obj, ID name, VALUE missing) { return side_variable_p(outward(obj), far_name(name)) ? in(side_variable(outward(obj), far_name(name))) : missing; }
VALUE root_removed(VALUE obj, ID name, VALUE missing) { return side_variable_p(outward(obj), far_name(name)) ? in(side_variable_remove(outward(obj), far_name(name))) : missing; }
VALUE rb_ivar_defined(VALUE obj, ID name) { return TRUTH(side_variable_p(outward(obj), far_name(name))); }
VALUE rb_ivar_set(VALUE obj, ID name, VALUE val) { word v = outward(obj), held = outward(val); uint32_t far = far_name(name); settle(); if (SPECIAL_CONST_P(obj) || side_frozen(v)) rb_error_frozen_object(obj); side_variable_set(v, far, held); return val; }
void rb_copy_generic_ivar(VALUE clone, VALUE obj) { side_variable_copy(outward(clone), outward(obj)); }

struct walking {
    int (*body)(ID, VALUE, st_data_t);
    st_data_t data;
    int stopped;
};

static int
walking_step(uint32_t name, word held, void *data)
{
    struct walking *walking = data;
    if (side_kind(held) == KIND_FOREIGN && side_foreign(held) && ((struct view *)side_foreign(held))->lasts) return 0;
    if (!walking->stopped) walking->stopped = walking->body(near_name(name), in(held), walking->data) == ST_STOP;
    return 0;
}

void
(rb_ivar_foreach)(VALUE obj, int (*body)(ID, VALUE, st_data_t), st_data_t data)
{
    struct walking walking = {body, data, 0};
    if (!SPECIAL_CONST_P(obj)) side_variable_each(outward(obj), walking_step, &walking);
}

int root_range(VALUE block, int *most) { return side_block_range(outward(block), most); }

static int counting_step(ID name, VALUE held, st_data_t data) { ++*(st_index_t *)data; return ST_CONTINUE; }
st_index_t rb_ivar_count(VALUE obj) { st_index_t count = 0; (rb_ivar_foreach)(obj, counting_step, (st_data_t)&count); return count; }

VALUE rb_const_get(VALUE space, ID name) { word v = outward(space); uint32_t far = far_name(name); return in(BACK(AWAY(side_constant_get(v, far)))); }
VALUE rb_const_get_at(VALUE space, ID name) { return side_constant_p(outward(space), far_name(name), 1) ? rb_const_get(space, name) : in(BACK(AWAY(side_constant_missing(outward(space), far_name(name))))); }
VALUE rb_const_get_from(VALUE space, ID name) { return rb_const_get(space, name); }
int rb_const_defined(VALUE space, ID name) { return side_constant_p(outward(space), far_name(name), 0) ? (int)Qtrue : (int)Qfalse; }

int rb_const_defined_at(VALUE space, ID name) { return side_constant_p(outward(space), far_name(name), 1) && (ready || !starting || settled(outward(space), far_name(name), 0)) ? (int)Qtrue : (int)Qfalse; }
int rb_const_defined_from(VALUE space, ID name) { return side_constant_p(outward(space), far_name(name), 0) ? (int)Qtrue : (int)Qfalse; }

static word brought;

void
rb_const_set(VALUE space, ID name, VALUE val)
{
    word v = outward(space), held = outward(val);
    if (starting) settled(v, far_name(name), 1);
    if (starting && side_constant_p(v, far_name(name), 1)) {
        word old = side_constant_get(v, far_name(name));
        if (side_heir_p(old) && side_heir_p(held) && old != held) half_merge(held, old);
        if (side_space_p(old) || (side_kind(held) == KIND_FOREIGN && !side_singleton_p(side_class_of(held)) && near_own(rb_obj_class(val)))) return;
        if (v == side_outermost() && brought && RTEST(rb_ary_includes(in(brought), ID2SYM(name)))) return;
        if (v == side_outermost()) side_zone_keep(far_name(name), old);
    }
    settle();
    side_constant_set(v, far_name(name), held);
}

VALUE
rb_const_remove(VALUE space, ID name)
{
    VALUE held = side_constant_late(outward(space), far_name(name)) ? Qnil : rb_const_get(space, name);
    side_constant_remove(outward(space), far_name(name));
    return held;
}

VALUE rb_cvar_defined(VALUE klass, ID name) { return TRUTH(side_shared_p(outward(klass), far_name(name))); }
VALUE rb_cvar_get(VALUE klass, ID name) { return in(side_shared(outward(klass), far_name(name))); }
void rb_cvar_set(VALUE klass, ID name, VALUE val) { side_shared_set(outward(klass), far_name(name), outward(val)); }

void
rb_gc_register_address(VALUE *address)
{
    if (address_count == address_room) {
        address_room = address_room * 2 + 256;
        addresses = realloc(addresses, address_room * sizeof(VALUE *));
    }
    addresses[address_count++] = address;
}

void
rb_gc_unregister_address(VALUE *address)
{
    long i;
    for (i = 0; i < address_count; i++) if (addresses[i] == address) addresses[i] = NULL;
}

void rb_gc_register_mark_object(VALUE obj) { if (!SPECIAL_CONST_P(obj)) side_keep(out(obj)); }

static enum kind
kind_for(VALUE type)
{
    switch (type) {
      case T_STRING: return KIND_TEXT;
      case T_ARRAY: return KIND_LIST;
      case T_FLOAT: return KIND_FLOAT;
      case T_BIGNUM: return KIND_INTEGER;
      case T_OBJECT: return KIND_OTHER;
      default: return KIND_FOREIGN;
    }
}


void root_inner(void) { inner = 1; }
VALUE root_inner_end(VALUE made) { inner = 0; return made; }
int root_makes(VALUE klass) { return !probing && !bare && !inner && !SPECIAL_CONST_P(klass) && (!side_class_filled(outward(klass)) || told(outward(klass))); }
VALUE root_new(VALUE klass) { return rb_class_new_instance(0, NULL, klass); }
static int self_near(VALUE self) { return now->call && now->call->native && (now->call->self == outward(self) || (SPECIAL_CONST_P(self) && in(now->call->self) == self)); }
static int asked_near(VALUE self) { return !bare && !inner && !self_near(self) && !loose(self) && (SPECIAL_CONST_P(self) || !side_foreign_p(outward(self))); }

int
root_asks(VALUE self)
{
    int told_it;
    if (__builtin_expect(side_away(), 0)) {
        root_return();
        told_it = root_asks(self);
        root_leave();
        return told_it;
    }
    return asked_near(self) && told(side_real_class(side_class_of(outward(self))));
}

int root_beside(VALUE self) { return asked_near(self) && !taken(side_real_class(side_class_of(outward(self)))); }
VALUE
rb_obj_reveal(VALUE obj, VALUE klass)
{
    if (SPECIAL_CONST_P(obj)) return obj;
    if (!loose(obj) && klass && side_real_class(side_class_of(outward(obj))) != outward(klass) && !side_class_put(outward(obj), outward(klass))) absent("class of an object with its own methods");
    *(VALUE *)&((struct RBasic *)root_view(obj, sizeof(struct RBasic)))->klass = klass;
    return obj;
}

static VALUE
handed_count(VALUE yielded, VALUE extra, int argc, const VALUE *argv, VALUE block)
{
    VALUE (*count)(VALUE, VALUE, VALUE) = (VALUE (*)(VALUE, VALUE, VALUE))NUM2ULONG(rb_ary_entry(extra, 0));
    VALUE list = rb_ary_entry(extra, 2);
    return count(rb_ary_entry(extra, 1), NIL_P(list) ? 0 : list, Qnil);
}

VALUE
root_handed(void *body, VALUE self, VALUE name, int argc, const VALUE *argv, void *count, int keywords)
{
    word me = outward(self), *words, block = side_constant(KIND_NIL);
    struct own *entry = owner(body, me);
    VALUE *list;
    if (!entry) return 0;
    list = ALLOCA_N(VALUE, argc + 1);
    list[0] = name;
    MEMCPY(list + 1, argv, VALUE, argc);
    words = OUTWARD(argc + 1, list);
    if (count) block = block_new(handed_count, rb_ary_new_from_args(3, ULONG2NUM((unsigned long)count), self, argc ? rb_ary_new_from_values(argc, argv) : Qnil));
    return in(BACK(AWAY(side_send(me, own_name(entry), argc + 1, words, block, keywords))));
}

extern const void *const *const root_types[];

static int
typed_half(VALUE self)
{
    struct view *half = half_find(outward(self));
    return half && RB_TYPE_P((VALUE)BODY(half), T_DATA) && RTYPEDDATA_TYPE((VALUE)BODY(half));
}

void *
root_closed(VALUE self, const void *type)
{
    int i;
    if (bare || inner || SPECIAL_CONST_P(self) || loose(self)) return NULL;
    for (i = 0; root_types[i]; i++)
        if ((!type || root_types[i][0] == type) && *(const VALUE *)root_types[i][1] && RTEST(rb_obj_is_kind_of(self, *(const VALUE *)root_types[i][1])) && side_kind(outward(self)) != KIND_FOREIGN && !typed_half(self)) {
            VALUE path = rb_class_path(*(const VALUE *)root_types[i][1]);
            return side_closed(StringValueCStr(path));
        }
    return NULL;
}

VALUE root_ask(VALUE self, const char *name, int argc, const VALUE *argv) { return rb_funcallv(self, rb_intern(name), argc, argv); }
VALUE root_make(VALUE klass) { return allocate_far(klass); }


static word
stander(word home)
{
    int i;
    for (i = 0; starting && root_standers[i].place; i++)
        if (**root_standers[i].place && outward(**root_standers[i].place) == home) return BACK(AWAY(side_send(home, side_intern(root_standers[i].name, (long)strlen(root_standers[i].name)), 0, NULL, side_constant(KIND_NIL), 0)));
    return 0;
}

VALUE
rb_gc_impl_new_obj(void *space, void *cache, VALUE klass, VALUE flags, bool barrier, size_t size, size_t *actual)
{
    enum kind kind = kind_for(flags & T_MASK);
    struct view *view = view_new(room_at(kind) && size >= ROOT_APART ? size - ROOT_APART + room_at(kind) : size);
    struct RBasic *basic = (struct RBasic *)BODY(view);
    word home = klass ? out(klass) : side_constant(KIND_NIL), object;
    *actual = !room_at(kind) ? view->size : ROOT_APART + (kind == KIND_TEXT ? view->size - room_at(kind) : 0);
    basic->flags = flags;
    *(VALUE *)&basic->klass = klass;
    if (bare) {
        bare = 0;
        return BODY(view);
    }
    probed = kind;
    if (inner && kind == KIND_FOREIGN) klass = 0, home = side_constant(KIND_NIL);
    if (kind == KIND_FOREIGN && !adopting && klass && told(home) && (object = stander(home)) && !half_find(object)) {
        half_bind(view, object);
        side_keep(object);
        return object;
    }
    if (kind == KIND_FOREIGN && !adopting && klass && (told(home) || (!probing && !side_class_filled(home)))) absent_making(klass);
    if (kind == KIND_FOREIGN) {
        if (adopting) side_foreign_set(object = adopting, view);
        else object = side_make_foreign(view, home);
        adopting = 0;
        bind(view, object, KIND_FOREIGN);
        touch(view);
        if ((flags & T_MASK) == T_SYMBOL) side_keep(object);
    }
    else {
        object = side_make(kind, home);
        bind(view, object, side_kind(object));
        view->born = 1;
        await(view);
    }
    if (starting) side_keep(object);
    return object;
}

void
rb_gc_impl_copy_attributes(void *space, VALUE into, VALUE from)
{
    if (!SPECIAL_CONST_P(from) && ((struct RBasic *)root_view(from, sizeof(struct RBasic)))->flags & RUBY_FL_FINALIZE) absent("copy of a finalizer");
    if (!SPECIAL_CONST_P(into) && ours(into)) touch(foreign(into));
}

size_t rb_gc_impl_obj_slot_size(VALUE obj)
{
    struct view *view = VIEW(root_view(obj, 0));
    if (!room_at(view->kind)) return view->size;
    return ROOT_APART + (view->kind == KIND_TEXT && view->born && !(((struct RBasic *)BODY(view))->flags & RSTRING_NOEMBED) ? view->size - room_at(view->kind) : 0);
}
size_t rb_gc_impl_size_slot_size(void *space, size_t size) { return ((size + sizeof(struct view) + UNIT - 1) / UNIT) * UNIT - sizeof(struct view); }
bool rb_gc_impl_size_allocatable_p(size_t size) { return size <= ROOM_MOST; }
size_t rb_gc_impl_max_allocation_size(void) { return ROOM_MOST; }

static void *
allocated(void *place)
{
    if (!place) side_no_memory();
    return place;
}

static size_t roomy(size_t size) { return size < ROOM_LEAST + 1 + ROOM_AFTER ? ROOM_LEAST + 1 + ROOM_AFTER : size; }

void *rb_gc_impl_malloc(void *space, size_t size, bool allowed) { return allocated(pages(roomy(size))); }
void *rb_gc_impl_calloc(void *space, size_t size, bool allowed) { return memset(allocated(pages(roomy(size))), 0, size); }
void *rb_gc_impl_realloc(void *space, void *place, size_t size, size_t held, bool allowed) { return allocated(resized(place, roomy(size))); }

static void
freed_look(void *place)
{
    struct view *view;
    for (view = *placed(place); view; view = view->near) if (view->seen.place == place) view->freed = 1;
}

void
rb_gc_impl_free(void *space, void *place, size_t size)
{
    if (place) freed_look(place);
    release(place);
}

void rb_gc_impl_adjust_memory_usage(void *space, ssize_t change) { side_weight(change); }
void rb_gc_impl_mark(void *space, VALUE obj) { if (gathering) gather_push(obj); }
void rb_gc_impl_mark_and_pin(void *space, VALUE obj) { if (gathering) gather_push(obj); }
void rb_gc_impl_mark_and_move(void *space, VALUE *place) { if (gathering) gather_push(*place); }
static int
bodied(VALUE v)
{
    struct view *view = VIEW(v);
    word object;
    if (v % UNIT) return 0;
    object = view->object;
    if (!object || object % sizeof(VALUE) || inside(object) || !side_within(object)) return 0;
    return find(object) == view || half_find(object) == view || (side_kind(object) == KIND_FOREIGN && side_foreign(object) == view);
}

void rb_gc_impl_mark_maybe(void *space, VALUE obj) { if (gathering && (inside(obj) ? bodied(obj) : side_within(obj))) gather_push(obj); }
VALUE rb_gc_impl_location(void *space, VALUE obj) { return obj; }
bool rb_gc_impl_object_moved_p(void *space, VALUE obj) { return false; }
void rb_gc_impl_writebarrier(void *space, VALUE a, VALUE b) { if (!loose(a)) side_barrier(a); }
void rb_gc_impl_writebarrier_unprotect(void *space, VALUE obj) { if (!loose(obj)) side_barrier(obj); }
void rb_gc_impl_writebarrier_remember(void *space, VALUE obj) { if (!loose(obj)) side_barrier(obj); }

struct rb_gc_vm_context *
rb_gc_impl_get_vm_context(void *space)
{
    static struct rb_gc_vm_context context;
    rb_gc_initialize_vm_context(&context);
    return &context;
}

void rb_gc_impl_before_fork(void *space) { settle(); }
void rb_gc_impl_after_fork(void *space, rb_pid_t pid) { if (pid == 0) side_forked(); }
bool rb_gc_impl_during_gc_p(void *space) { return releasing || gathering; }
void rb_gc_impl_start(void *space, bool full, bool now_mark, bool now_sweep, bool compact, bool global) { settle(); far_collect(); }
void rb_gc_impl_gc_enable(void *space) { side_collect_stop(0); }
void rb_gc_impl_gc_disable(void *space, bool finish) { side_collect_stop(1); }
bool rb_gc_impl_gc_enabled_p(void *space) { return !side_collect_stop(-1); }
bool rb_gc_impl_user_gc_disabled_p(void *space) { return side_collect_stop(-1); }

bool
rb_gc_impl_user_gc_disabled_set(void *space, bool stopped)
{
    bool was = side_collect_stop(-1);
    side_collect_stop(stopped);
    return was;
}

static void
finalize(void *place)
{
    struct RBasic *raw = (struct RBasic *)BODY((struct view *)place);
    if (!raw->flags || !rb_gc_shutdown_call_finalizer_p((VALUE)raw)) return;
    rb_gc_obj_free(NULL, (VALUE)raw);
    raw->flags = 0;
}

void
rb_gc_impl_shutdown_call_finalizer(void *space)
{
    settle();
    far_collect();
    releasing++;
    side_foreign_each(finalize);
    releasing--;
    finalized = 1;
    epoch++;
}

bool rb_gc_impl_live_object_p(void *space, const void *obj) { return living((VALUE)obj); }
bool rb_gc_impl_garbage_object_p(void *space, VALUE obj) { return !loose(obj) && side_dead(obj); }
bool rb_gc_impl_multi_objspace_p(void) { return false; }
bool rb_gc_impl_during_global_gc_p(void *space) { return releasing || gathering; }
void rb_gc_impl_make_zombie(void *space, VALUE obj, void (*release)(void *), void *data) { if (release) release(data); }

void *root_context(void);
void root_land(void);

static word
call_body(void *data)
{
    struct call *call = data;
    int argc = (int)call->argc, i;
    VALUE *argv = ALLOCA_N(VALUE, 16 > argc ? 16 : argc + 1), self = in(call->self), result;
    VALUE (*body)(ANYARGS) = (VALUE (*)(ANYARGS))call->body;
    memset(argv, 0, 16 * sizeof(VALUE));
    for (i = 0; i < argc; i++) argv[i] = in(call->argv[i]);
    if (call->native) result = ((VALUE (*)(void *, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE))call->body)(root_context(), self, argv[0], argv[1], argv[2], argv[3], argv[4], argv[5], argv[6], argv[7], argv[8], argv[9], argv[10], argv[11], argv[12], argv[13]);
    else if (call->block) result = ((rb_block_call_func_t)call->body)(argc ? argv[0] : Qnil, in(call->extra), argc, argv, in(call->given));
    else if (call->arity == -1) result = ((VALUE (*)(int, const VALUE *, VALUE))call->body)(argc, argv, self);
    else if (call->arity == -2) result = ((VALUE (*)(VALUE, VALUE))call->body)(self, rb_ary_new_from_values(argc, argv));
    else result = ((VALUE (*)(VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE, VALUE))body)(self, argv[0], argv[1], argv[2], argv[3], argv[4], argv[5], argv[6], argv[7], argv[8], argv[9], argv[10], argv[11], argv[12], argv[13], argv[14]);
    if (call->carried) {
        call->extra = outward(*(VALUE *)((char *)call->carried + call->place));
        call->changed = 1;
        free(call->carried);
        call->carried = NULL;
    }
    return outward(result);
}

word
far_call(struct call *call)
{
    struct frame frame;
    struct leap *leap = leaps;
    int error;
    word result;
    VALUE held = ready ? rb_errinfo() : Qnil;
    settle();
    frame_enter(&frame, call);
    result = side_protect(call_body, call, &error);
    leaps = leap;
    frame_leave(&frame, result);
    if (error && ready) rb_set_errinfo(held);
    error_lend();
    if (error) side_raise(result);
    return result;
}

static int strayed;

VALUE
root_variable(ID name)
{
    strayed = 1;
    return in(side_global(far_name(name)));
}

void
root_variable_set(ID name, VALUE v)
{
    side_global_set(far_name(name), outward(v));
}

static int
yielded(VALUE name)
{
    int i;
    for (i = 0; root_yielded[i]; i++) if (rb_intern(root_yielded[i]) == SYM2ID(name)) return 1;
    return 0;
}

static VALUE variable_read(VALUE name) { return rb_gv_get(rb_id2name(SYM2ID(name))); }
static VALUE variable_write(VALUE name, VALUE v) { return rb_gv_set(rb_id2name(SYM2ID(name)), v); }
static int variable_taken(uint32_t name) { return taken(side_real_class(side_class_of(side_global(name)))); }
static VALUE variable_give(VALUE name) { return variable_write(name, in(side_global(far_name(SYM2ID(name))))); }

static void
variables_meet(void)
{
    static word held;
    VALUE names = rb_f_global_variables();
    long i;
    if (!held) side_keep(held = side_globals());
    for (i = 0; i < NUM2LONG(rb_funcall(names, rb_intern("length"), 0)); i++) {
        VALUE name = rb_ary_entry(names, i);
        uint32_t far = far_name(SYM2ID(name));
        int error = 0;
        if (side_global_bound(far)) continue;
        strayed = 0;
        rb_protect(variable_read, name, &error);
        if (strayed) continue;
        if (!error && !yielded(name) && !variable_taken(far) && RTEST(rb_ary_includes(in(held), name))) rb_protect(variable_give, name, &error);
        if (error) rb_set_errinfo(Qnil);
        else side_global_bind(far, (void *)variable_read, (void *)variable_write);
    }
}

static struct { uint32_t made, from; } alikes[256];

static uint32_t
alike_of(uint32_t name)
{
    int i;
    for (i = 0; i < 256 && alikes[i].made; i++) if (alikes[i].made == name) return alikes[i].from;
    return 0;
}

static VALUE alike_get(VALUE name) { return in(side_global(alike_of(far_name(SYM2ID(name))))); }
static VALUE alike_put(VALUE name, VALUE v) { side_global_set(alike_of(far_name(SYM2ID(name))), outward(v)); return v; }

void
far_alias(uint32_t made, uint32_t from)
{
    int i = 0;
    rb_alias_variable(near_name(made), near_name(from));
    if (side_global_bound(from) && !alike_of(from)) {
        side_global_bind(made, (void *)variable_read, (void *)variable_write);
        return;
    }
    if (alike_of(from)) from = alike_of(from);
    if (made == from) return;
    while (i < 256 && alikes[i].made && alikes[i].made != made) i++;
    if (i == 256) rb_raise(rb_eNotImpError, "more than 256 other names of global variables");
    alikes[i].made = made;
    alikes[i].from = from;
    side_global_bind(made, (void *)alike_get, (void *)alike_put);
}

static word
begin_body(void *data)
{
    ((void (*)(void))data)();
    if (ready) variables_meet();
    return side_constant(KIND_NIL);
}

struct guard {
    struct frame *frame;
    struct leap *leap;
    long side[58];
};

void *
root_guard(void *room)
{
    struct guard *guard = room;
    settle();
    guard->frame = now;
    guard->leap = leaps;
    return side_guard(guard->side);
}

static void
halt(void)
{
    probing = 0;
    if (!saying) return;
    halted = realloc(halted, (halted_count + 1) * sizeof(*halted));
    halted[halted_count++] = unit_now;
}

void
root_unguard(void *room, const char *unit)
{
    struct guard *guard = room;
    word error = side_unguard(guard->side);
    now = guard->frame;
    leaps = guard->leap;
    epoch++;
    if (side_kind(error) != KIND_NIL && !starting) side_raise(error);
    if (side_kind(error) != KIND_NIL) halt();
    if (side_kind(error) != KIND_NIL && getenv("ROOT_NOTES")) {
        VALUE text = in(side_send(error, side_intern("inspect", 7), 0, NULL, side_constant(KIND_NIL), 0));
        fprintf(stderr, "%s: %s\n", unit, StringValueCStr(text));
    }
}

struct region {
    struct guard guard;
    long open;
};

void *
root_region_begin(void *room)
{
    ((struct region *)room)->open = 1;
    return root_guard(room);
}

static word
region_close(struct region *region)
{
    word error;
    if (!region->open) return side_constant(KIND_NIL);
    region->open = 0;
    error = side_unguard(region->guard.side);
    now = region->guard.frame;
    leaps = region->guard.leap;
    return error;
}

int
root_region(void *room, int jumped)
{
    if (!jumped) return 0;
    epoch++;
    rb_set_errinfo(in(region_close(room)));
    return RAISED;
}

void root_region_end(void *room) { region_close(room); }

int
root_try(void (*body)(void), const char *unit)
{
    int error, outer = !unit_now;
    word result;
    settle();
    if (outer) unit_now = body;
    result = side_protect(begin_body, (void *)body, &error);
    epoch++;
    if (error) halt();
    if (outer) unit_now = NULL;
    if (error && getenv("ROOT_NOTES")) {
        VALUE text = in(side_send(result, side_intern("inspect", 7), 0, NULL, side_constant(KIND_NIL), 0));
        fprintf(stderr, "%s: %s\n", unit, StringValueCStr(text));
    }
    return error;
}

static void begin(void);
static word opened;

static word names_now(void) { return side_send(side_outermost(), side_intern("constants", 9), 0, NULL, side_constant(KIND_NIL), 0); }

void
root_enter(void (*body)(void))
{
    struct call call = {0};
    struct frame frame;
    int error;
    word result;
    static int begun;
    if (!begun++) begin();
    call.self = side_top();
    call.home = call.given = side_constant(KIND_NIL);
    settle();
    frame_enter(&frame, &call);
    starting++;
    result = side_protect(begin_body, (void *)body, &error);
    starting--;
    frame_leave(&frame, result);
    if (error) side_raise(result);
}


extern void (*const root_inits[])(void), (*const root_later[])(void);

struct root_class {
    VALUE *place;
    const char *name;
};

extern const struct root_class root_classes[];

static void
classes_set(int first)
{
    int i;
    for (i = 0; root_classes[i].place; i++) {
        uint32_t name = side_intern(root_classes[i].name, (long)strlen(root_classes[i].name));
        if (!side_constant_p(side_outermost(), name, 1)) continue;
        *root_classes[i].place = side_constant_get(side_outermost(), name);
        if (first) side_variable_set(*root_classes[i].place, side_intern("__own__", 7), side_constant(KIND_TRUE));
    }
}

void root_native(const char *name, void *body, int argc) { side_native_add(name, body, argc); }
VALUE root_local(int index) { return in(now->call->argv[index]); }

static VALUE ended_step(VALUE error) { rb_exc_raise(error); }

void
root_ended(void)
{
    struct call call = {0};
    struct frame frame;
    word error;
    int state = 0;
    call.self = side_top();
    call.home = call.given = side_constant(KIND_NIL);
    frame_enter(&frame, &call);
    if (side_ended(&error)) rb_protect(ended_step, in(error), &state);
    ruby_stop(state);
}

static int final_status = -1;

static void
finish_look(VALUE data)
{
    VALUE ended = rb_errinfo();
    if (NIL_P(ended)) return;
    final_status = rb_obj_is_kind_of(ended, rb_eSystemExit) == Qtrue ? NUM2INT(rb_funcall(ended, rb_intern("status"), 0)) : EXIT_FAILURE;
}

static VALUE
finish_step(VALUE data)
{
    ruby_finalize();
    return data;
}

void
root_finish(void)
{
    struct call call = {0};
    struct frame frame;
    int state;
    call.self = side_top();
    call.home = call.given = side_constant(KIND_NIL);
    frame_enter(&frame, &call);
    rb_protect(finish_step, Qnil, &state);
    frame_leave(&frame, side_constant(KIND_NIL));
    if (final_status >= 0) side_status(final_status);
}


extern void root_passes(void);

void
root_ready(void)
{
    int i;
    for (i = 0; root_later[i]; i++) root_try(root_later[i], "Init");
    rb_set_end_proc(finish_look, Qnil);
    side_finish(root_finish);
    root_passes();
    side_passes();
    heirs_meet();
    side_mixes(mixes);
}

extern const unsigned long root_passed;

int
far_passed(word hash)
{
    struct view *view = half_find(hash);
    return view && ((struct RBasic *)BODY(view))->flags & root_passed;
}

void
far_pass(word hash)
{
    ((struct RBasic *)BODY(half_open(hash)))->flags |= root_passed;
}

VALUE
root_pass_own(VALUE self)
{
    if (side_frozen(outward(self))) rb_error_frozen_object(self);
    side_pass(outward(self), 0);
    return self;
}

VALUE
root_pass_each(int argc, const VALUE *argv, VALUE self)
{
    int i;
    rb_check_arity(argc, 1, UNLIMITED_ARGUMENTS);
    if (side_frozen(outward(self))) rb_error_frozen_object(self);
    for (i = 0; i < argc; i++) {
        ID name = rb_to_id(argv[i]);
        if (side_pass(outward(self), far_name(name)) < 0) rb_name_error(name, "undefined method '%" PRIsVALUE "' for %" PRIsVALUE, ID2SYM(name), self);
    }
    return Qnil;
}

static int given_count;
static char **given_words;

__attribute__((constructor)) static void
words_keep(int count, char **words)
{
    given_count = count;
    given_words = words;
}

static void
spaces_meet(void)
{
    int i;
    for (i = 0; root_spaces[i]; i++) {
        ID name = rb_intern(root_spaces[i]);
        VALUE held;
        if (!side_constant_p(side_outermost(), far_name(name), 1)) continue;
        held = rb_const_get(rb_cObject, name);
        if (!SPECIAL_CONST_P(held) && side_space_p(outward(held)) && !near_own(held)) rb_const_remove(rb_cObject, name);
    }
}

static void
locale_meet(void)
{
    rb_enc_set_default_external(rb_enc_from_encoding(rb_locale_encoding()));
}

void
root_start(void *state)
{
    stack_end = (word)given_words;
    side_begin(state);
    side_waits(root_waits);
    side_titles(root_frames, root_titles);
    side_zone_open();
    side_keep(opened = names_now());
}

static void
begin(void)
{
    struct frame frame;
    int i;
    side_collect_stop(1);
    starting = 1;
    frame_enter(&frame, NULL);
    side_keep(brought = side_send(names_now(), side_intern("-", 1), 1, &opened, side_constant(KIND_NIL), 0));
    classes_set(1);
    setlocale(LC_CTYPE, "");
    ruby_sysinit(&given_count, &given_words);
    for (i = 0; root_inits[i]; i++) root_try(root_inits[i], "Init");
    classes_set(0);
    root_try(locale_meet, "locale");
    root_try(variables_meet, "variables");
    root_try(spaces_meet, "spaces");
    root_try(lend, "lend");
    pairs_note();
    starting = 0;
    frame_leave(&frame, side_constant(KIND_NIL));
    ready = 1;
    side_collect_stop(0);
}
