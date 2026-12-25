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

int mrb_hal_task_watched_count(void);

static mrb_bool
will_wake_p(mrb_state *mrb)
{
  if (q_ready_ || mrb_hal_task_watched_count() > 0) return TRUE;
  mrb_bool found = FALSE;
  mrb_task_excl_enter(mrb);
  for (mrb_task *task = q_waiting_; task && !found; task = task->next) {
    found = task->reason == MRB_TASK_REASON_SLEEP || (task->reason == MRB_TASK_REASON_QUEUE && task->wait.queue.wakeup_tick != UINT32_MAX);
  }
  mrb_task_excl_exit(mrb);
  return found;
}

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
  mrb_bool limited;
  mrb_get_args(mrb, "b", &limited);
  mrb_task_raise_at_wait(mrb, task);
  waiting_t frame = {task, top};
  top = &frame;
  take_out(mrb, task);
  for (waiting_t *below = frame.below; below; below = below->below) {
    if (below->task->status == MRB_TASK_STATUS_READY) take_out(mrb, below->task);
  }

  mrb_bool stuck = !limited && !will_wake_p(mrb);
  mrb_bool as_result = mrb->task.exception_as_result, error = FALSE;
  mrb_value result = stuck ? mrb_nil_value() : mrb_protect_error(mrb, run_another, NULL, &error);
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
  if (stuck) mrb_raise(mrb, mrb_class_get(mrb, "ThreadError"), "cannot wait here (every other thread waits too, or waits below this one inside a block that a C function calls)");
  mrb_task_raise_at_wait(mrb, task);
  return mrb_nil_value();
}

static mrb_value
thread_inside_c_p(mrb_state *mrb, mrb_value self)
{
  return mrb_bool_value(mrb->c != mrb->root_c && mrb_task_across_c_boundary(mrb));
}

void
mrb_picoruby_thread_inside_c_gem_init(mrb_state *mrb)
{
  top = NULL;
  struct RClass *thread = mrb_class_get(mrb, "Thread");
  mrb_define_class_method(mrb, thread, "__run_others", thread_run_others, MRB_ARGS_REQ(1));
  mrb_define_class_method(mrb, thread, "__inside_c?", thread_inside_c_p, MRB_ARGS_NONE());
}

void
mrb_picoruby_thread_inside_c_gem_final(mrb_state *mrb)
{
}
