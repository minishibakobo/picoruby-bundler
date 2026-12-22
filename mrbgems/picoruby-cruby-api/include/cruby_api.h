#ifndef PICORUBY_CRUBY_API_H
#define PICORUBY_CRUBY_API_H

#include <mruby.h>

void cruby_api_load(mrb_state *mrb, void (*init)(void));

#endif
