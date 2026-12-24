#include <mruby.h>
#include <mruby/class.h>
#include <mruby/presym.h>
#include <task.h>
#include <picoruby-machine/include/hal.h>
#include "../include/core_gaps.h"

static mrb_func_t run_inline;

static mrb_value
sandbox_run_inline(mrb_state *mrb, mrb_value self)
{
  mrb->c->ci->vis = 1;
  return run_inline(mrb, self);
}

static void
make_main_script_private(mrb_state *mrb, void *data)
{
  mrb_task *script = mrb->task.queues[MRB_TASK_QUEUE_READY];
  if (!script) return;
  script->c.ci->vis = 1;
  picorb_scheduler_service_remove(mrb, make_main_script_private, NULL);
}

void
core_gaps_script_visibility_init(mrb_state *mrb)
{
  run_inline = core_gaps_replace_function(mrb, mrb_class_get_id(mrb, MRB_SYM(Sandbox)), MRB_SYM(run_inline), sandbox_run_inline, MRB_ARGS_NONE());
  picorb_scheduler_service_add(mrb, make_main_script_private, NULL);
}
