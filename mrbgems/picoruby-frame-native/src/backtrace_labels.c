#include <string.h>
#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/debug.h>
#include <mruby/error.h>
#include <mruby/internal.h>
#include <mruby/opcode.h>
#include <mruby/proc.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include "backtrace_labels.h"

static const char *quoted_label(mrb_state *mrb, mrb_sym label);

#define mrb_sym_name(mrb, label) quoted_label(mrb, label)
#define mrb_keep_backtrace replaced_keep_backtrace
#define mrb_get_backtrace replaced_get_backtrace
#define mrb_get_packed_backtrace replaced_get_packed_backtrace
#include "backtrace.c"
#undef mrb_sym_name
#undef mrb_keep_backtrace
#undef mrb_get_backtrace
#undef mrb_get_packed_backtrace

#define LABEL_CAPACITY 512
#define REQUIRED_FILE "<top (required)>"

typedef struct {
  char bytes[LABEL_CAPACITY];
  size_t length;
} label_t;

typedef struct {
  struct RClass *owner;
  mrb_sym name;
} method_t;

typedef struct {
  struct mrb_backtrace_location *locations;
  size_t length;
  mrb_value core_paths;
} trace_t;

static const char*
quoted_label(mrb_state *mrb, mrb_sym label)
{
  mrb_value quoted = mrb_str_new_lit(mrb, "'");
  mrb_str_cat_cstr(mrb, quoted, mrb_sym_name(mrb, label));
  mrb_str_cat_lit(mrb, quoted, "'");
  return RSTRING_PTR(quoted);
}

static void
label_add(label_t *label, const char *bytes, size_t length)
{
  size_t room = LABEL_CAPACITY - label->length;
  if (length > room) length = room;
  memcpy(label->bytes + label->length, bytes, length);
  label->length += length;
}

static void
label_add_string(label_t *label, const char *string)
{
  label_add(label, string, strlen(string));
}

static void
label_add_symbol(mrb_state *mrb, label_t *label, mrb_sym symbol)
{
  mrb_int length;
  const char *name = mrb_sym_name_len(mrb, symbol, &length);
  if (name) label_add(label, name, length);
}

static mrb_bool
label_add_class(mrb_state *mrb, label_t *label, struct RClass *c)
{
  mrb_value path = mrb_obj_iv_get(mrb, (struct RObject*)c, mrb_intern_lit(mrb, "__classname__"));
  if (mrb_symbol_p(path)) {
    label_add_symbol(mrb, label, mrb_symbol(path));
    return TRUE;
  }
  if (!mrb_string_p(path)) path = mrb_class_path(mrb, c);
  if (!mrb_string_p(path) || RSTRING_LEN(path) == 0 || RSTRING_PTR(path)[0] == '#') return FALSE;
  label_add(label, RSTRING_PTR(path), RSTRING_LEN(path));
  return TRUE;
}

static void
label_add_method(mrb_state *mrb, label_t *label, method_t method)
{
  struct RClass *owner = method.owner;
  if (owner && owner->tt == MRB_TT_ICLASS) owner = owner->c;
  if (owner && owner->tt == MRB_TT_SCLASS) {
    mrb_value attached = mrb_obj_iv_get(mrb, (struct RObject*)owner, mrb_intern_lit(mrb, "__attached__"));
    if ((mrb_class_p(attached) || mrb_module_p(attached)) && label_add_class(mrb, label, mrb_class_ptr(attached))) {
      label_add(label, ".", 1);
    }
  }
  else if (owner && label_add_class(mrb, label, owner)) {
    label_add(label, "#", 1);
  }
  label_add_symbol(mrb, label, method.name);
}

static void
label_add_class_body(mrb_state *mrb, label_t *label, struct RClass *c)
{
  if (c->tt == MRB_TT_SCLASS) {
    label_add_string(label, "singleton class");
    return;
  }
  label_t path = { .length = 0 };
  size_t start = 0;
  label_add_class(mrb, &path, c);
  for (size_t i = 0; i < path.length; i++) {
    if (path.bytes[i] == ':') start = i + 1;
  }
  label_add_string(label, c->tt == MRB_TT_MODULE ? "<module:" : "<class:");
  label_add(label, path.bytes + start, path.length - start);
  label_add(label, ">", 1);
}

static const char*
proc_file(mrb_state *mrb, const struct RProc *proc)
{
  const mrb_irep *irep = proc->body.irep;
  return irep && irep->debug_info ? mrb_debug_get_filename(mrb, irep, 0) : NULL;
}

static mrb_bool
block_p(const struct RProc *proc, const struct RProc *upper)
{
  const mrb_irep *irep = upper->body.irep;
  if (MRB_PROC_CREF_P(proc) || !irep) return FALSE;
  for (int i = 0; i < irep->rlen; i++) {
    if (irep->reps[i] == proc->body.irep) return TRUE;
  }
  return FALSE;
}

static mrb_bool
main_program_p(mrb_state *mrb, const struct RProc *proc)
{
  mrb_value program = mrb_gv_get(mrb, mrb_intern_lit(mrb, "$0"));
  const char *file = proc_file(mrb, proc);
  return file && mrb_string_p(program) && strlen(file) == (size_t)RSTRING_LEN(program) && memcmp(file, RSTRING_PTR(program), RSTRING_LEN(program)) == 0;
}

static mrb_sym
frame_label(mrb_state *mrb, const mrb_callinfo *ci)
{
  const struct RProc *proc = ci->proc;
  method_t method = { mrb_vm_ci_target_class(ci), ci->mid };
  int level = 0;

  while (!MRB_PROC_LVAR_BOUNDARY_P(proc)) {
    const struct RProc *upper = proc->upper;
    if (!upper || MRB_PROC_CFUNC_P(upper)) break;
    if (block_p(proc, upper)) level++;
    if (MRB_PROC_ENV_P(proc)) {
      method.owner = MRB_PROC_ENV(proc)->c;
      method.name = MRB_PROC_ENV(proc)->mid;
    }
    proc = upper;
  }

  label_t label = { .length = 0 };
  if (level == 1) {
    label_add_string(&label, "block in ");
  }
  else if (level > 1) {
    char block[48];
    snprintf(block, sizeof(block), "block (%d levels) in ", level);
    label_add_string(&label, block);
  }

  if (MRB_PROC_LVAR_BOUNDARY_P(proc)) {
    if (!MRB_PROC_STRICT_P(proc)) label_add_class_body(mrb, &label, MRB_PROC_TARGET_CLASS(proc));
    else label_add_method(mrb, &label, method);
  }
  else {
    label_add_string(&label, main_program_p(mrb, proc) || main_program_p(mrb, ci->proc) ? "<main>" : REQUIRED_FILE);
  }
  return mrb_intern(mrb, label.bytes, label.length);
}

static mrb_bool
core_frame_p(mrb_state *mrb, const trace_t *trace, const mrb_callinfo *ci)
{
  if (!ci->proc || MRB_PROC_CFUNC_P(ci->proc) || !ci->pc) return TRUE;
  const mrb_irep *irep = ci->proc->body.irep;
  if (!irep || !irep->debug_info || (irep->flags & MRB_ISEQ_NO_FREE)) return TRUE;
  const char *file = proc_file(mrb, ci->proc);
  if (!file) return TRUE;
  if (!mrb_array_p(trace->core_paths)) return FALSE;
  for (mrb_int i = 0; i < RARRAY_LEN(trace->core_paths); i++) {
    mrb_value path = RARRAY_PTR(trace->core_paths)[i];
    if (mrb_string_p(path) && strncmp(file, RSTRING_PTR(path), RSTRING_LEN(path)) == 0) return TRUE;
  }
  return FALSE;
}

static mrb_bool
core_method_p(const mrb_callinfo *ci)
{
  if (!ci->mid) return FALSE;
  if (!ci->proc || MRB_PROC_CFUNC_P(ci->proc)) return TRUE;
  return MRB_PROC_SCOPE_P(ci->proc) && MRB_PROC_STRICT_P(ci->proc);
}

static mrb_bool
unlisted_p(mrb_state *mrb, const mrb_callinfo *ci)
{
  return ci->mid == mrb_intern_lit(mrb, "raise") || ci->mid == mrb_intern_lit(mrb, "fail") || ci->mid == mrb_intern_lit(mrb, "method_missing");
}

static int
called_names(const mrb_callinfo *caller, mrb_sym *names)
{
  const mrb_irep *irep = caller->proc->body.irep;
  const mrb_code *pc = caller->pc;
  int count = 0;
  if (pc - irep->iseq >= 4 && (pc[-4] == OP_SEND || pc[-4] == OP_SSEND || pc[-4] == OP_SENDB || pc[-4] == OP_SSENDB) && pc[-2] < irep->slen) {
    names[count++] = irep->syms[pc[-2]];
  }
  if (pc - irep->iseq >= 3 && (pc[-3] == OP_SEND0 || pc[-3] == OP_SSEND0) && pc[-1] < irep->slen) {
    names[count++] = irep->syms[pc[-1]];
  }
  return count;
}

static mrb_sym
called_name(mrb_state *mrb, const mrb_callinfo *caller, const mrb_callinfo *core)
{
  mrb_sym names[2];
  for (int i = 0, count = called_names(caller, names); i < count; i++) {
    if (names[i] == core->mid) break;
    struct RClass *c = mrb_class(mrb, core->stack[0]);
    mrb_method_t method = mrb_method_search_vm(mrb, &c, names[i]);
    if (MRB_METHOD_UNDEF_P(method) || !MRB_METHOD_PROC_P(method)) continue;
    const struct RProc *proc = MRB_METHOD_PROC(method);
    while (proc && MRB_PROC_ALIAS_P(proc) && proc->body.mid != core->mid) proc = proc->upper;
    if (proc && MRB_PROC_ALIAS_P(proc)) return names[i];
  }
  return core->mid;
}

static struct RClass*
core_owner(mrb_state *mrb, const mrb_callinfo *core)
{
  struct RClass *owner = mrb_vm_ci_target_class(core);
  if (!owner || owner->tt != MRB_TT_ICLASS || owner->c == mrb->kernel_module) return owner;
  for (struct RClass *c = mrb->object_class; c; c = c->super) {
    if (c->tt == MRB_TT_ICLASS && c->c == owner->c) return mrb->kernel_module;
  }
  return owner;
}


static void
trace_add(mrb_state *mrb, trace_t *trace, const mrb_callinfo *ci, mrb_sym label)
{
  struct mrb_backtrace_location location;
  location.irep = ci->proc->body.irep;
  location.idx = (uint32_t)(ci->pc - 1 - location.irep->iseq);
  location.method_id = label;
  copy_backtrace(mrb, &location, trace->locations, trace->length++);
}

static void
trace_add_method(mrb_state *mrb, trace_t *trace, const mrb_callinfo *ci, method_t method)
{
  label_t label = { .length = 0 };
  label_add_method(mrb, &label, method);
  trace_add(mrb, trace, ci, mrb_intern(mrb, label.bytes, label.length));
}

static void
trace_add_eval(mrb_state *mrb, trace_t *trace, const mrb_callinfo *ci)
{
  struct RClass *root = mrb->object_class;
  while (root->super) root = root->super;
  const struct { const char *name; struct RClass *owner; } evals[] = {
    { "eval", mrb->kernel_module }, { "instance_eval", root }, { "instance_exec", root },
    { "class_eval", mrb->module_class }, { "module_eval", mrb->module_class },
    { "class_exec", mrb->module_class }, { "module_exec", mrb->module_class }
  };
  mrb_sym names[2];
  for (int i = 0, count = called_names(ci, names); i < count; i++) {
    const char *name = mrb_sym_name(mrb, names[i]);
    for (size_t j = 0; j < sizeof(evals) / sizeof(evals[0]); j++) {
      if (strcmp(name, evals[j].name)) continue;
      trace_add_method(mrb, trace, ci, (method_t){ evals[j].owner, names[i] });
      return;
    }
  }
}


static mrb_bool
enumerable_p(mrb_state *mrb, const mrb_callinfo *ci)
{
  struct RClass *owner = mrb_vm_ci_target_class(ci);
  label_t path = { .length = 0 };
  return owner && owner->tt == MRB_TT_ICLASS && label_add_class(mrb, &path, owner->c) && path.length == 10 && memcmp(path.bytes, "Enumerable", 10) == 0;
}

static size_t
pack_labels(mrb_state *mrb, ptrdiff_t top, struct mrb_backtrace_location *locations, mrb_bool zero_division)
{
  trace_t trace = { locations, 0, mrb_obj_iv_get(mrb, (struct RObject*)mrb->object_class, mrb_intern_lit(mrb, CORE_PATHS)) };
  const mrb_callinfo *outermost = NULL, *inner = NULL, *each = NULL, *above = NULL;
  int arena = mrb_gc_arena_save(mrb);

  for (ptrdiff_t i = top; i >= 0; i--) {
    const mrb_callinfo *ci = &mrb->c->cibase[i];
    if (core_frame_p(mrb, &trace, ci)) {
      if (!core_method_p(ci)) continue;
      if (ci->mid == mrb_intern_lit(mrb, "each") && !each) each = ci;
      inner = outermost;
      outermost = ci;
      continue;
    }
    if (outermost && outermost->mid == mrb_intern_lit(mrb, "new")) outermost = inner;
    if (outermost && !unlisted_p(mrb, outermost)) {
      if (each && each != outermost && enumerable_p(mrb, outermost)) trace_add_method(mrb, &trace, ci, (method_t){ mrb_vm_ci_target_class(each), each->mid });
      trace_add_method(mrb, &trace, ci, (method_t){ core_owner(mrb, outermost), called_name(mrb, ci, outermost) });
    }
    else if (zero_division && trace.length == 0 && !outermost && ci->pc - ci->proc->body.irep->iseq >= 2 && ci->pc[-2] == OP_DIV) {
      trace_add(mrb, &trace, ci, mrb_intern_lit(mrb, "Integer#/"));
    }
    else if (above && !outermost && !core_method_p(above)) {
      trace_add_eval(mrb, &trace, ci);
    }
    outermost = inner = each = NULL;
    above = ci;
    trace_add(mrb, &trace, ci, frame_label(mrb, ci));
    mrb_gc_arena_restore(mrb, arena);
  }
  if (trace.length && locations[trace.length - 1].method_id == mrb_intern_lit(mrb, REQUIRED_FILE)) {
    locations[trace.length - 1].method_id = mrb_intern_lit(mrb, "<main>");
  }
  return trace.length;
}

static struct RBasic*
packed_labels(mrb_state *mrb, mrb_bool zero_division)
{
  ptrdiff_t top = mrb->c->ci - mrb->c->cibase;
  if (top >= mrb->c->ciend - mrb->c->cibase) top = mrb->c->ciend - mrb->c->cibase;
  struct RBacktrace *backtrace = MRB_OBJ_ALLOC(mrb, MRB_TT_BACKTRACE, NULL);
  void *locations = mrb_malloc(mrb, (3 * top + 4) * sizeof(struct mrb_backtrace_location));
  backtrace->locations = (struct mrb_backtrace_location*)locations;
  backtrace->len = pack_labels(mrb, top, backtrace->locations, zero_division);
  return (struct RBasic*)backtrace;
}

void
mrb_keep_backtrace(mrb_state *mrb, mrb_value exc)
{
  if (mrb->c->ci == NULL || mrb_exc_ptr(exc)->backtrace) return;
  int arena = mrb_gc_arena_save(mrb);
  store_backtrace(mrb, exc, packed_labels(mrb, mrb_obj_class(mrb, exc) == E_ZERODIV_ERROR));
  mrb_gc_arena_restore(mrb, arena);
}

mrb_value
mrb_get_backtrace(mrb_state *mrb)
{
  return mrb_obj_value(mrb_unpack_backtrace(mrb, packed_labels(mrb, FALSE)));
}

mrb_value
mrb_get_packed_backtrace(mrb_state *mrb)
{
  return mrb_obj_value(packed_labels(mrb, FALSE));
}
