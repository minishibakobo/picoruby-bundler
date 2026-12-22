#include <string.h>
#include <sys/stat.h>

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/gc.h>
#include <mruby/internal.h>
#include <mruby/string.h>
#include <mruby/variable.h>

void mrb_symbol_index_free(void);

struct subclasses {
  struct RClass *superclass;
  mrb_value found;
};

static int
collect_subclass(mrb_state *mrb, struct RBasic *object, void *data)
{
  struct subclasses *subclasses = (struct subclasses*)data;
  if (object->tt == MRB_TT_CLASS && mrb_class_real(((struct RClass*)object)->super) == subclasses->superclass) {
    mrb_ary_push(mrb, subclasses->found, mrb_obj_value(object));
  }
  return MRB_EACH_OBJ_OK;
}

static mrb_value
class_subclasses(mrb_state *mrb, mrb_value self)
{
  struct subclasses subclasses = { mrb_class_ptr(self), mrb_ary_new(mrb) };
  if (subclasses.superclass->flags & MRB_FL_CLASS_IS_INHERITED) {
    if (mrb->gc.state == MRB_GC_STATE_MARK) {
      mrb_objspace_each_objects(mrb, collect_subclass, &subclasses);
    }
    else {
      mrb_bool iterating = mrb->gc.iterating;
      mrb->gc.iterating = TRUE;
      mrb_gc_each_live_object(mrb, collect_subclass, &subclasses);
      mrb->gc.iterating = iterating;
    }
  }
  return subclasses.found;
}

static mrb_value
expand_path(mrb_state *mrb, mrb_value path, mrb_value dir)
{
  return mrb_funcall(mrb, mrb_obj_value(mrb_class_get(mrb, "File")), "expand_path", 2, path, dir);
}

static mrb_bool
exist_p(mrb_state *mrb, mrb_value path, mode_t type)
{
  struct stat st;
  return stat(RSTRING_CSTR(mrb, path), &st) == 0 && (st.st_mode & S_IFMT) == type;
}

static mrb_value
candidate(mrb_state *mrb, mrb_value file, mrb_value dir)
{
  if (RSTRING_LEN(dir) == 0 || RSTRING_PTR(dir)[0] == '~' || RSTRING_PTR(file)[0] == '~' || strstr(RSTRING_CSTR(mrb, file), "..")) {
    return expand_path(mrb, file, dir);
  }
  mrb_value path = mrb_str_new_capa(mrb, RSTRING_LEN(dir) + RSTRING_LEN(file) + 1);
  mrb_str_cat_str(mrb, path, dir);
  mrb_str_cat_lit(mrb, path, "/");
  return mrb_str_cat_str(mrb, path, file);
}

static mrb_bool
end_with_p(mrb_value name, const char *suffix)
{
  size_t length = strlen(suffix);
  return (size_t)RSTRING_LEN(name) >= length && memcmp(RSTRING_END(name) - length, suffix, length) == 0;
}

static mrb_value
require_find(mrb_state *mrb, mrb_value self)
{
  mrb_value name;
  mrb_get_args(mrb, "S", &name);
  mrb_value dirs = mrb_funcall(mrb, self, "__require_load_paths", 1, name);
  mrb_bool suffixed = end_with_p(name, ".rb") || end_with_p(name, ".mrb");
  mrb_value files[2] = { name, name };
  if (!suffixed) {
    files[0] = mrb_str_cat_lit(mrb, mrb_str_dup(mrb, name), ".mrb");
    files[1] = mrb_str_cat_lit(mrb, mrb_str_dup(mrb, name), ".rb");
  }
  const char *slash = strrchr(RSTRING_CSTR(mrb, name), '/');
  mrb_value parent = slash ? mrb_str_new(mrb, RSTRING_PTR(name), slash - RSTRING_PTR(name)) : mrb_nil_value();
  int arena = mrb_gc_arena_save(mrb);
  for (mrb_int i = 0; i < RARRAY_LEN(dirs); i++) {
    mrb_value dir = mrb_ensure_string_type(mrb, RARRAY_PTR(dirs)[i]);
    if (slash && RSTRING_LEN(parent) > 0 && !exist_p(mrb, candidate(mrb, parent, dir), S_IFDIR)) {
      mrb_gc_arena_restore(mrb, arena);
      continue;
    }
    for (int j = suffixed ? 1 : 0; j < 2; j++) {
      if (exist_p(mrb, candidate(mrb, files[j], dir), S_IFREG)) return expand_path(mrb, files[j], dir);
      mrb_gc_arena_restore(mrb, arena);
    }
  }
  return mrb_nil_value();
}

void
mrb_picoruby_scale_gem_init(mrb_state *mrb)
{
  mrb->gc.interval_ratio = 108;
  mrb_define_method(mrb, mrb->class_class, "subclasses", class_subclasses, MRB_ARGS_NONE());
  mrb_define_method(mrb, mrb->kernel_module, "__require_find", require_find, MRB_ARGS_REQ(1));
}

void
mrb_picoruby_scale_gem_final(mrb_state *mrb)
{
  mrb_symbol_index_free();
}
