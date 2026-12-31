#ifndef WINDOW_H
#define WINDOW_H
#define BUILDING_MODULAR_GC 1

struct RBasic;

extern void absent(const char *) __attribute__((noreturn));
extern void *root_view(unsigned long, unsigned long);
extern int root_owned(void *, unsigned long);
extern unsigned long root_lent(void *);
extern int root_told(void *, int, const unsigned long *);
extern unsigned long root_own(void *, unsigned long, int, const unsigned long *);
extern void *root_guard(void *);
extern void root_half_begin(unsigned long);
extern unsigned long root_half_end(unsigned long, unsigned long);
extern void root_unguard(void *, const char *);
extern int root_mark(void *) __asm__("_setjmp") __attribute__((returns_twice));

static inline __attribute__((always_inline)) unsigned long
root_name(unsigned long v)
{
    return v - 0x200000000000UL < 0x1000000000UL && !(v & 63) && ((unsigned long *)v)[-1] ? ((unsigned long *)v)[-1] : v;
}
#endif
