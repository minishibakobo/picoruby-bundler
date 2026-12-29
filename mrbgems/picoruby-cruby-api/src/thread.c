#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <unistd.h>

#include <ruby.h>
#include <ruby/thread.h>

/* A function that C code calls without the lock of CRuby runs on a thread of its own, and the threads of PicoRuby go on
   meanwhile. Only when there is no other thread does it run in place. */
typedef struct {
  void *(*function)(void *);
  void *argument, *result;
  void *(*wanted)(void *);
  void *wanted_argument, *wanted_result;
  bool done;
  int events[2];
  pthread_mutex_t mutex;
  pthread_cond_t answered;
  rb_unblock_function_t *unblock;
  void *unblock_argument;
} outside_t;

static __thread outside_t *outside;

void *cruby_api_run_kept(void *(*function)(void *), void *argument);

static void
tell(outside_t *call)
{
  while (write(call->events[1], "", 1) < 0 && errno == EINTR) {}
}

static void *
run_outside(void *data)
{
  outside_t *call = data;
  outside = call;
  void *result = call->function(call->argument);
  pthread_mutex_lock(&call->mutex);
  call->result = result;
  call->done = true;
  tell(call);
  pthread_mutex_unlock(&call->mutex);
  return NULL;
}

/* Runs what the function wants to have run by PicoRuby's thread. Answers whether the function has ended. */
static bool
serve(outside_t *call)
{
  char byte;
  while (read(call->events[0], &byte, 1) == 1) {}
  pthread_mutex_lock(&call->mutex);
  bool done = call->done;
  void *(*wanted)(void *) = call->wanted;
  pthread_mutex_unlock(&call->mutex);
  if (!wanted) return done;
  void *result = cruby_api_run_kept(wanted, call->wanted_argument);
  pthread_mutex_lock(&call->mutex);
  call->wanted = NULL;
  call->wanted_result = result;
  pthread_cond_signal(&call->answered);
  pthread_mutex_unlock(&call->mutex);
  return false;
}

static VALUE
api(void)
{
  return rb_const_get(rb_cObject, rb_intern("CRubyApi"));
}

static VALUE
wait_outside(VALUE data)
{
  outside_t *call = (outside_t *)data;
  VALUE receiver = api(), descriptor = INT2FIX(call->events[0]);
  ID name = rb_intern("run_others");
  while (!serve(call)) rb_funcall(receiver, name, 1, descriptor);
  return Qnil;
}

/* An exception that another thread raised here ends the function first. */
static void
end_outside(outside_t *call)
{
  if (call->unblock) call->unblock(call->unblock_argument);
  while (!serve(call)) {
    fd_set descriptors;
    FD_ZERO(&descriptors);
    FD_SET(call->events[0], &descriptors);
    struct timeval limit = { .tv_usec = 10000 };
    select(call->events[0] + 1, &descriptors, NULL, NULL, &limit);
    if (call->unblock) call->unblock(call->unblock_argument);
  }
}

void *
(rb_thread_call_without_gvl)(void *(*function)(void *), void *argument, rb_unblock_function_t *unblock, void *unblock_argument)
{
  if (outside || !RTEST(rb_funcall(api(), rb_intern("others?"), 0))) return function(argument);
  outside_t call = { .function = function, .argument = argument, .unblock = unblock, .unblock_argument = unblock_argument };
  if (pipe(call.events) != 0) return function(argument);
  for (int i = 0; i < 2; i++) fcntl(call.events[i], F_SETFD, FD_CLOEXEC);
  fcntl(call.events[0], F_SETFL, O_NONBLOCK);
  pthread_mutex_init(&call.mutex, NULL);
  pthread_cond_init(&call.answered, NULL);
  pthread_t thread;
  int state = 0;
  /* The signals stay with PicoRuby's thread */
  sigset_t all, saved;
  sigfillset(&all);
  pthread_sigmask(SIG_SETMASK, &all, &saved);
  bool created = pthread_create(&thread, NULL, run_outside, &call) == 0;
  pthread_sigmask(SIG_SETMASK, &saved, NULL);
  if (created) {
    rb_protect(wait_outside, (VALUE)&call, &state);
    if (state) end_outside(&call);
    pthread_join(thread, NULL);
  }
  else {
    call.result = function(argument);
  }
  close(call.events[0]);
  close(call.events[1]);
  pthread_cond_destroy(&call.answered);
  pthread_mutex_destroy(&call.mutex);
  if (state) rb_jump_tag(state);
  return call.result;
}

void *(rb_thread_call_without_gvl2)(void *(*function)(void *), void *argument, rb_unblock_function_t *unblock, void *unblock_argument) { return rb_thread_call_without_gvl(function, argument, unblock, unblock_argument); }
void *(rb_nogvl)(void *(*function)(void *), void *argument, rb_unblock_function_t *unblock, void *unblock_argument, int flags) { return rb_thread_call_without_gvl(function, argument, unblock, unblock_argument); }
int (ruby_thread_has_gvl_p)(void) { return !outside; }

void *
(rb_thread_call_with_gvl)(void *(*function)(void *), void *argument)
{
  outside_t *call = outside;
  if (!call) return function(argument);
  pthread_mutex_lock(&call->mutex);
  call->wanted = function;
  call->wanted_argument = argument;
  tell(call);
  while (call->wanted) pthread_cond_wait(&call->answered, &call->mutex);
  void *result = call->wanted_result;
  pthread_mutex_unlock(&call->mutex);
  return result;
}
