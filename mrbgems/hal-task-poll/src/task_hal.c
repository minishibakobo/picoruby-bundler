#include <poll.h>
#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/presym.h>
#include <unistd.h>

static struct pollfd *watched;
static int watched_count, watched_capacity;
static mrb_value watchers;

int
mrb_hal_task_watched_count(void)
{
  return watched_count;
}

static void
wait_for_watched(mrb_state *mrb, useconds_t microseconds)
{
  if (poll(watched, (nfds_t)watched_count, (int)(microseconds / 1000)) <= 0) return;
  int arena = mrb_gc_arena_save(mrb);
  mrb_value ready = mrb_ary_new(mrb);
  for (int i = 0; i < watched_count; i++) {
    if (watched[i].revents) mrb_ary_push(mrb, ready, RARRAY_PTR(watchers)[i]);
  }
  for (mrb_int i = 0; i < RARRAY_LEN(ready); i++) mrb_funcall_argv(mrb, RARRAY_PTR(ready)[i], MRB_SYM(wakeup), 0, NULL);
  mrb_gc_arena_restore(mrb, arena);
}

static void
watch_all(mrb_state *mrb, mrb_value thread, mrb_value descriptors, short events)
{
  for (mrb_int i = 0; i < RARRAY_LEN(descriptors); i++) {
    if (watched_count == watched_capacity) {
      watched_capacity = watched_capacity ? watched_capacity * 2 : 16;
      watched = mrb_realloc(mrb, watched, sizeof(*watched) * watched_capacity);
    }
    watched[watched_count++] = (struct pollfd){ .fd = (int)mrb_integer(RARRAY_PTR(descriptors)[i]), .events = events };
    mrb_ary_push(mrb, watchers, thread);
  }
}

static mrb_value
io_watch_start(mrb_state *mrb, mrb_value self)
{
  mrb_value thread, reads, writes;
  mrb_get_args(mrb, "oAA", &thread, &reads, &writes);
  watch_all(mrb, thread, reads, POLLIN);
  watch_all(mrb, thread, writes, POLLOUT);
  return mrb_nil_value();
}

static mrb_value
io_watch_stop(mrb_state *mrb, mrb_value self)
{
  mrb_value thread;
  mrb_get_args(mrb, "o", &thread);
  int kept = 0;
  for (int i = 0; i < watched_count; i++) {
    mrb_value watcher = RARRAY_PTR(watchers)[i];
    if (mrb_obj_eq(mrb, watcher, thread)) continue;
    watched[kept] = watched[i];
    mrb_ary_set(mrb, watchers, kept++, watcher);
  }
  watched_count = kept;
  mrb_ary_resize(mrb, watchers, kept);
  return mrb_nil_value();
}

void
mrb_hal_task_poll_gem_init(mrb_state *mrb)
{
  watchers = mrb_ary_new(mrb);
  mrb_gc_register(mrb, watchers);
  watched_count = 0;
  struct RClass *module = mrb_define_module(mrb, "IOWatch");
  mrb_define_module_function(mrb, module, "start", io_watch_start, MRB_ARGS_REQ(3));
  mrb_define_module_function(mrb, module, "stop", io_watch_stop, MRB_ARGS_REQ(1));
}

void
mrb_hal_task_poll_gem_final(mrb_state *mrb)
{
}

#define usleep(microseconds) wait_for_watched(mrb, microseconds)
#include <task_hal.c>
