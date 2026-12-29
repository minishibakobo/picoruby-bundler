#include <dlfcn.h>
#include <string.h>

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/error.h>
#include <mruby/string.h>

#include "cruby_api.h"

static mrb_value
exports(mrb_state *mrb, mrb_value self)
{
  mrb_value names = mrb_ary_new(mrb);
  for (const cruby_api_export_t *entry = cruby_api_exports; entry->name; entry++) {
    if (entry->present) mrb_ary_push(mrb, names, mrb_str_new_cstr(mrb, entry->name));
  }
  return names;
}

static mrb_value
digest(mrb_state *mrb, mrb_value self)
{
  return mrb_str_new_cstr(mrb, cruby_api_digest);
}

/* Loads a shared library and calls its Init_ function. */
static mrb_value
load(mrb_state *mrb, mrb_value self)
{
  const char *path, *name;
  mrb_get_args(mrb, "zz", &path, &name);
  /* A library loaded later with symbols of the same names must not take the calls of this one. */
  void *library = dlopen(path, RTLD_NOW);
  if (!library) library = dlopen(path, RTLD_LAZY);
  if (!library) mrb_raise(mrb, mrb_class_get(mrb, "LoadError"), dlerror());
  void (*init)(void) = (void (*)(void))dlsym(library, name);
  if (!init) {
    mrb_value message = mrb_format(mrb, "%s", dlerror());
    dlclose(library);
    mrb_exc_raise(mrb, mrb_exc_new_str(mrb, mrb_class_get(mrb, "LoadError"), message));
  }
  cruby_api_load(mrb, init);
  return mrb_true_value();
}

void
cruby_api_load_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "CRubyApi");
  mrb_define_module_function(mrb, module, "exports", exports, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "digest", digest, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "load", load, MRB_ARGS_REQ(2));
}
