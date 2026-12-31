#define _GNU_SOURCE
#include "script.h"
#include <mrc_compile.h>
#include <mruby.h>
#include <mruby/string.h>
#include <dlfcn.h>
#include <libgen.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void *core;

static pm_visit_result_t
aliased(const pm_node_t *node, void *data)
{
    struct script *script = data;
    const pm_alias_global_variable_node_t *found = (const pm_alias_global_variable_node_t *)node;
    const pm_location_t *whole = &node->location, *made, *from;
    size_t room = script->length + 32, place, i, lines = 0;
    char *text;
    int written;
    if (PM_NODE_TYPE(node) != PM_ALIAS_GLOBAL_VARIABLE_NODE) return PM_VISIT_DESCEND;
    made = &found->new_name->location;
    from = &found->old_name->location;
    place = whole->start + script->moved;
    text = malloc(room);
    memcpy(text, script->text, place);
    written = snprintf(text + place, room - place, "$__core.__alias(:%.*s,:%.*s)", (int)made->length, script->text + made->start + script->moved, (int)from->length, script->text + from->start + script->moved);
    for (i = 0; i < whole->length; i++) if (script->text[place + i] == '\n') text[place + written + lines++] = '\n';
    memcpy(text + place + written + lines, script->text + place + whole->length, script->length - place - whole->length);
    script->length = script->length - whole->length + written + lines;
    script->moved += (long)(written + lines) - (long)whole->length;
    free(script->text);
    script->text = text;
    return PM_VISIT_SKIP;
}

static mrc_bool
aliased_all(mrc_ccontext *context, const mrc_node *root, void *data)
{
    pm_visit_node((const pm_node_t *)root, aliased, data);
    return FALSE;
}

MRB_API void
script_turn(mrb_state *mrb, struct script *script)
{
    const char *near = script->text, *end = script->text + script->length;
    while ((near = memmem(near, end - near, "alias", 5))) {
        for (near += 5; near < end && strchr(" \t\r\n\\", *near); near++) ;
        if (near < end && (*near == '$' || *near == '#')) break;
    }
    if (near) {
        mrc_ccontext *context = mrc_ccontext_new(mrb);
        char *held = malloc(script->length + 1);
        const uint8_t *source = (const uint8_t *)held;
        memcpy(held, script->text, script->length);
        held[script->length] = 0;
        context->capture_errors = TRUE;
        mrc_load_string_cxt_hook(context, &source, script->length, aliased_all, script);
        mrc_ccontext_free(context);
        free(held);
        mrb->exc = NULL;
    }
}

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
