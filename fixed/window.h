#ifndef WINDOW_H
#define WINDOW_H
#define BUILDING_MODULAR_GC 1

struct RBasic;

extern void absent(const char *) __attribute__((noreturn));
extern void *root_view(unsigned long, unsigned long);
extern void *root_note(unsigned long, unsigned long);
extern int root_makes(unsigned long);
extern unsigned long root_make(unsigned long);
extern unsigned long root_new(unsigned long);
extern int root_asks(unsigned long);
extern unsigned long root_ask(unsigned long, const char *, int, const unsigned long *);
extern int root_truth(void *, unsigned long, int, const unsigned long *);
extern long root_count(void *, unsigned long);
extern unsigned long root_present(void *, unsigned long, int, const unsigned long *);
extern void root_walk(void *, void *, unsigned long, void *, unsigned long);
extern const unsigned long root_none;
extern void root_native(const char *, void *, int);
extern unsigned long root_local(int);
extern void root_lift(int);
extern void root_load(unsigned long);
extern unsigned long root_last(void);
extern unsigned long root_variable(unsigned long);
extern void root_variable_set(unsigned long, unsigned long);
extern int root_near(unsigned long);
extern unsigned long root_member(unsigned long, long);
extern int root_range(unsigned long, int *);
extern int root_owned(void *, unsigned long);
extern unsigned long root_lent(void *);
extern int root_told(void *, int, const unsigned long *);
extern unsigned long root_own(void *, unsigned long, int, const unsigned long *);
extern void *root_guard(void *);
extern void root_half_begin(unsigned long);
extern unsigned long root_half_end(unsigned long, unsigned long);
extern void root_unguard(void *, const char *);
extern void *root_region_begin(void *, void *);
extern void root_leap(void *, long) __attribute__((noreturn));
extern unsigned long root_started(unsigned long, int, const unsigned long *);
extern unsigned int root_index(void);
extern void root_indexed(unsigned long, unsigned long, void *, int, unsigned int);
extern int root_region(void *, int);
extern void root_region_end(void *);
extern void **root_chain(void);
extern void *root_ground(void);
extern long root_state(const char *);
extern int root_mark(void *) __asm__("_setjmp") __attribute__((returns_twice));

static inline __attribute__((always_inline)) unsigned long
root_name(unsigned long v)
{
    return v - 0x200000000000UL < 0x1000000000UL && !(v & 63) && ((unsigned long *)v)[-1] ? ((unsigned long *)v)[-1] : v;
}
#endif
