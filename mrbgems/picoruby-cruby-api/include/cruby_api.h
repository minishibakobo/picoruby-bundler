#ifndef PICORUBY_CRUBY_API_H
#define PICORUBY_CRUBY_API_H

#include <mruby.h>

typedef struct {
  uintptr_t *variable;
  const char *name;
} cruby_api_class_t;

typedef struct {
  const char *name;
  const void *address;
  int present;
} cruby_api_export_t;

extern const cruby_api_class_t cruby_api_classes[];
extern const cruby_api_export_t cruby_api_exports[];
extern const char cruby_api_digest[];

void cruby_api_load(mrb_state *mrb, void (*init)(void));
void cruby_api_load_init(mrb_state *mrb);

#endif
