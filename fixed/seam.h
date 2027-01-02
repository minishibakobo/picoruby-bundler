#ifndef SEAM_H
#define SEAM_H
#include <stddef.h>
#include <stdint.h>

typedef unsigned long word;

enum kind {
    KIND_NIL, KIND_FALSE, KIND_TRUE, KIND_UNDEF, KIND_SMALL, KIND_NAME, KIND_REAL,
    KIND_TEXT, KIND_LIST, KIND_FLOAT, KIND_INTEGER, KIND_OTHER, KIND_FOREIGN
};

enum access { ACCESS_PUBLIC, ACCESS_PRIVATE, ACCESS_PROTECTED };

#define ROOM_LEAST 15
#define ROOM_AFTER 8
#define READING_MOST 127
#define READING_TEXT -1

struct bytes {
    char *place;
    long length;
    long room;
    int reading;
    long lent;
};

struct call {
    void *body;
    int arity;
    int block;
    word extra;
    long index;
    uint32_t name;
    word self;
    word home;
    word given;
    word outer;
    int keywords;
    int native;
    long argc;
    const word *argv;
    void *carried;
    size_t place;
    int changed;
};

void side_begin(void *state);
enum kind side_kind(word v);
const char *side_type(word v);
int side_single_p(word v);
int side_heir_p(word v);
int side_space_p(word v);
word side_constant(enum kind kind);
word side_name(uint32_t name);
uint32_t side_name_of(word v);
uint32_t side_intern(const char *text, long length);
uint32_t side_names(void);
const char *side_spelling(uint32_t name, long *length);
double side_real(word v);
word side_real_new(double value);
void side_real_set(word v, double number);

word side_make(enum kind kind, word klass);
word side_make_foreign(void *place, word klass);
void *side_foreign(word v);
void side_foreign_set(word v, void *place);
void side_class_bearing(word klass, int able);
void side_become(word target, word source);
void side_keep(word v);
enum scoped { SCOPED_LINE, SCOPED_MATCH };
enum { BLOCK_OWN = 1, BLOCK_ASKED = 2, BLOCK_APART = 4, BLOCK_MARKED = 8 };
word side_scoped(enum scoped which);
void side_scoped_set(enum scoped which, word v);
int side_class_filled(word klass);
void side_hold(word v, const word *list, long count);
void side_shield(word);
int side_arena(void);
void side_arena_back(int arena, word kept);
int side_frozen(word v);
void side_freeze(word v);
word side_class_of(word v);
void side_class_set(word v, word klass);

void side_text(word v, struct bytes *bytes);
void side_text_lend(void);
void side_text_share(word v, word from, long skipped, const struct bytes *bytes);
int side_text_leave(word v);
void side_text_adopt(word v, const struct bytes *bytes);
void side_text_copy(word v, const struct bytes *bytes);
void side_list(word v, const word **values, long *length);
void side_list_set(word v, const word *values, long length);
void side_list_length(word v, long length);
void side_list_put(word v, long place, const word *values, long count);
size_t side_integer_bytes(word v, uint8_t *bytes, size_t length, int *sign);
word side_integer_new(const uint8_t *bytes, size_t length, int sign);

word side_send(word self, uint32_t name, long argc, const word *argv, word block, int keywords);
word side_yield(word block, long argc, const word *argv);
word side_protect(word (*body)(void *), void *data, int *error);
void *side_guard(void *room);
word side_unguard(void *room);
void side_ending(word v, int status);
void side_finish(void (*body)(void));
void side_status(int status);
word side_strand_new(word body);
word side_strand_resume(word fiber, int argc, const word *argv, int keywords, void (*begin)(void (*)(void *), void *, word), int *failed);
word side_strand_yield(int argc, const word *argv);
word side_strand_now(void);
int side_strand_alive(word fiber);
int side_leave(void (*wake)(void *), void *extra);
void side_turn(long long wait, word *error);
word side_return(void);
int side_away(void);
int side_seated(void);
int side_known(void);
void side_open(void);
void side_forked(void);
int side_lead(void (*body)(word *error), word *error);
int side_ended(word *error);
void side_error_lend(word v);
void root_ended(void);
void side_waits(const char *const *names);
void side_titles(const char *const *names, const char *const *titles);
struct stack { struct stack *next, **place; void *now, *leaps; word low, high; };
void root_stack(struct stack *stack);
void root_unstack(const struct stack *stack);
void root_keep(struct stack *stack);
void root_back(const struct stack *stack);
int far_collect(void);
void side_literals_drop(void);
long far_stack(const struct stack *stack, const word **words);
void far_stack_drop(const struct stack *stack);
void far_stack_renew(const struct stack *stack);
void root_fresh(uintptr_t end);
void side_raise(word v) __attribute__((noreturn));
void side_raise_named(const char *klass, const char *text) __attribute__((noreturn));
void side_argument_count(long given, int least, int most) __attribute__((noreturn));
void side_no_memory(void) __attribute__((noreturn));
word side_error_new(void);
word side_top(void);

void *side_allocate(size_t size);
void *side_reallocate(void *place, size_t size);
void side_release(void *place);
void side_barrier(word v);
void side_collect(const word *words, long count);
void side_strands_renew(void);
int side_collect_stop(int stop);
int side_dead(word v);
void side_spans(void);
int side_within(word v);
void side_weight(ptrdiff_t change);

int side_defined_here(word klass, uint32_t name);
int side_responds(word v, uint32_t name);
int side_class_responds(word klass, uint32_t name);
int side_method(word klass, uint32_t name, void **body, word *home);
int side_native(word klass, uint32_t name);
int side_arity(word klass, uint32_t name);
void side_define(word klass, uint32_t name, void *body, int arity, enum access access, long index);
void side_cover(word klass, int (*hides)(word klass, uint32_t name, void *body));
void side_uncover(void);
void side_mixes(int (*ask)(word klass));
void side_alias(word klass, uint32_t name, uint32_t old);
void side_forget(word klass, uint32_t name, int whole);
word side_block(void *body, word extra, uint32_t name, word given);
void side_block_count(word block, int least, int most, int strict);
int side_block_p(word v);
word side_super(word home, word self, uint32_t name, long argc, const word *argv, word block, int keywords);

word side_class_at(word outer, uint32_t name, word super, int module);
word side_class_new(word super, int module);
int side_class_made(word klass);
void side_lift(int count);
void side_stack_check(void);
void *side_closed(const char *);
void side_faulted(int (*)(void *));
int side_foreign_p(word v);
void side_class_take(word klass, word super);
int side_singleton_p(word klass);
int side_block_range(word block, int *most);
int side_block_marks(word block, int more);
void side_pair_note(word home, uint32_t name, int (*teller)(void));
word side_single(word v);
word side_bearer(word klass);
word side_real_class(word klass);
word side_script(void);
int side_class_put(word object, word klass);
word side_up(word klass);
void side_include(word klass, word module, int before);
int side_is_a(word v, word klass);
word side_path(word klass);
void side_path_set(word klass, word outer, uint32_t name);
word side_outermost(void);
void side_zone_keep(uint32_t name, word v);
void side_zone_open(void);

word side_variable(word v, uint32_t name);
int side_variable_p(word v, uint32_t name);
void side_variable_set(word v, uint32_t name, word value);
word side_variable_remove(word v, uint32_t name);
void side_variable_each(word v, int (*step)(uint32_t, word, void *), void *data);
void side_variable_copy(word target, word source);
word side_constant_missing(word space, uint32_t name);
word side_constant_get(word space, uint32_t name);
int side_constant_p(word space, uint32_t name, int here);
void side_constant_set(word space, uint32_t name, word value);
int side_constant_late(word space, uint32_t name);
void side_constant_remove(word space, uint32_t name);
word side_shared(word space, uint32_t name);
int side_shared_p(word space, uint32_t name);
void side_shared_set(word space, uint32_t name, word value);
word side_global(uint32_t name);
word side_globals(void);
void side_global_set(uint32_t name, word value);
int side_global_bound(uint32_t name);
void far_alias(uint32_t made, uint32_t from);
void side_load(const char *path);
void side_global_bind(uint32_t name, void *read, void *write);

void side_native_add(const char *name, void *body, int argc);
word far_call(struct call *call);
int far_asks(int (*teller)(void), word block);
int far_passed(word hash);
void far_pass(word hash);
void side_passes(void);
int side_pass(word v, uint32_t name);
void far_release(void *place);
void side_foreign_each(void (*step)(void *place));

#endif
