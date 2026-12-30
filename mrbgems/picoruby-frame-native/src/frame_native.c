#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/internal.h>
#include <mruby/proc.h>
#include <mruby/variable.h>

mrb_value mrb_binding_new(mrb_state *mrb, const struct RProc *proc, mrb_value recv, struct REnv *env);
struct REnv *mrb_vm_ci_env_reify(mrb_state *mrb, struct mrb_context *c, mrb_callinfo *ci);

static mrb_value
frame_native_bindings(mrb_state *mrb, mrb_value self)
{
  struct mrb_context *context = mrb->c;
  mrb_value bindings = mrb_ary_new(mrb);
  for (ptrdiff_t i = context->ci - context->cibase - 1; i >= 0; i--) {
    int arena = mrb_gc_arena_save(mrb);
    mrb_callinfo *ci = context->cibase + i;
    const struct RProc *proc = ci->proc;
    if (!proc || MRB_PROC_CFUNC_P(proc) || !ci->pc) continue;
    struct REnv *env = mrb_vm_ci_env_reify(mrb, context, ci);
    if (!env) continue;
    mrb_value binding = mrb_binding_new(mrb, proc, context->cibase[i].stack[0], env);
    mrb_iv_set(mrb, binding, mrb_intern_lit(mrb, "pc"), mrb_fixnum_value(context->cibase[i].pc - proc->body.irep->iseq - 1));
    mrb_ary_push(mrb, bindings, binding);
    mrb_gc_arena_restore(mrb, arena);
  }
  return bindings;
}

void
mrb_picoruby_frame_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "FrameNative");
  mrb_define_module_function(mrb, module, "bindings", frame_native_bindings, MRB_ARGS_NONE());
}

void
mrb_picoruby_frame_native_gem_final(mrb_state *mrb)
{
}
