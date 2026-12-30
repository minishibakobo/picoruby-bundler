#include <mruby.h>
#include <mruby/class.h>
#include <mruby/error.h>
#include <mruby/internal.h>
#include <task.h>

typedef struct waiting {
  mrb_task *task;
  struct waiting *below;
} waiting_t;

static waiting_t *top;

static void
take_out(mrb_state *mrb, mrb_task *task)
{
  mrb_task_excl_enter(mrb);
  mrb_task_q_delete(mrb, task);
  task->status = MRB_TASK_STATUS_WAITING;
  task->reason = MRB_TASK_REASON_NONE;
  mrb_task_excl_exit(mrb);
}

static mrb_value
run_another(mrb_state *mrb, void *data)
{
  if (q_ready_) mrb_task_run_once(mrb);
  else mrb_hal_task_idle_cpu(mrb);
  return mrb_nil_value();
}

static mrb_value
thread_run_others(mrb_state *mrb, mrb_value self)
{
  mrb_task *task = mrb_task_running(mrb);
  mrb_task_raise_at_wait(mrb, task);
  waiting_t frame = {task, top};
  top = &frame;
  take_out(mrb, task);
  for (waiting_t *below = frame.below; below; below = below->below) {
    if (below->task->status == MRB_TASK_STATUS_READY) take_out(mrb, below->task);
  }

  mrb_bool as_result = mrb->task.exception_as_result, error = FALSE;
  mrb_value result = mrb_protect_error(mrb, run_another, NULL, &error);
  mrb->task.exception_as_result = as_result;

  top = frame.below;
  mrb_task_excl_enter(mrb);
  mrb_task_q_delete(mrb, task);
  task->status = MRB_TASK_STATUS_RUNNING;
  task->reason = MRB_TASK_REASON_NONE;
  mrb_task_q_insert(mrb, task);
  mrb_task_excl_exit(mrb);
  switching_ = FALSE;
  if (error) mrb_exc_raise(mrb, result);
  mrb_task_raise_at_wait(mrb, task);
  return mrb_nil_value();
}

void
mrb_picoruby_thread_inside_c_gem_init(mrb_state *mrb)
{
  top = NULL;
  struct RClass *thread = mrb_class_get(mrb, "Thread");
  mrb_define_class_method(mrb, thread, "__run_others", thread_run_others, MRB_ARGS_NONE());
}

void
mrb_picoruby_thread_inside_c_gem_final(mrb_state *mrb)
{
}
