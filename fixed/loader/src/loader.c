#include <mruby.h>
#include <mruby/string.h>
#include <dlfcn.h>
#include <libgen.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static void *core;

static mrb_value
load_extension(mrb_state *mrb, mrb_value self)
{
  const char *path, *start;
  void *held;
  void (*body)(void);
  void (*begin)(void (*)(void));

  mrb_get_args(mrb, "zz", &path, &start);
  if (!core) mrb_raise(mrb, mrb_class_get(mrb, "LoadError"), "no core");
  held = dlopen(path, RTLD_LAZY | RTLD_LOCAL);
  if (!held) mrb_raisef(mrb, mrb_class_get(mrb, "LoadError"), "%s", dlerror());
  body = (void (*)(void))dlsym(held, start);
  if (!body) mrb_raisef(mrb, mrb_class_get(mrb, "LoadError"), "%s", dlerror());
  begin = (void (*)(void (*)(void)))dlsym(core, "root_enter");
  begin(body);
  return mrb_true_value();
}

void
mrb_cruby_loader_gem_init(mrb_state *mrb)
{
  char path[PATH_MAX];
  ssize_t size = readlink("/proc/self/exe", path, sizeof(path) - 16);
  void (*start)(mrb_state *);

  if (size < 0) return;
  path[size] = 0;
  strcat(dirname(path), "/core.so");
  if (access(path, R_OK) != 0) return;
  core = dlopen(path, RTLD_NOW | RTLD_GLOBAL);
  if (!core) {
    fprintf(stderr, "%s\n", dlerror());
    return;
  }
  mrb_define_method(mrb, mrb->kernel_module, "__load_extension", load_extension, MRB_ARGS_REQ(2));
  start = (void (*)(mrb_state *))dlsym(core, "root_start");
  start(mrb);
}

void
mrb_cruby_loader_gem_final(mrb_state *mrb)
{
}
