#ifndef WINDOW_H
#define WINDOW_H
#define BUILDING_MODULAR_GC 1

struct RBasic;

#include "entrance.h"

extern const unsigned long root_none;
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
