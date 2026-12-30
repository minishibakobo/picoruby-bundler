#if defined(__linux__)
#define _GNU_SOURCE
#endif
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/syscall.h>
#endif

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/error.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/io.h>
#include <mruby/proc.h>
#include <mruby/string.h>

static mrb_func_t expand_path;

static mrb_value
file_expand_path(mrb_state *mrb, mrb_value self)
{
  if (mrb_get_argc(mrb) != 2 || !mrb_nil_p(mrb_get_argv(mrb)[1])) return expand_path(mrb, self);
  mrb_value path = mrb_get_argv(mrb)[0];
  return mrb_funcall_argv(mrb, self, MRB_SYM(expand_path), 1, &path);
}

static void
close_from(int lowfd)
{
#if defined(__linux__) && defined(SYS_close_range)
  if (syscall(SYS_close_range, (unsigned int)lowfd, ~0U, 0) == 0) return;
#endif
  int max_fd = (int)sysconf(_SC_OPEN_MAX);
  if (max_fd == -1) max_fd = 1024;
  for (int i = lowfd; i < max_fd; i++) {
    close(i);
  }
}

static mrb_value
posix_native_spawn(mrb_state *mrb, mrb_value self)
{
  const char *cmd;
  mrb_int in, out, err;
  mrb_value pgroup;
  mrb_get_args(mrb, "ziiio", &cmd, &in, &out, &err, &pgroup);
  mrb_bool set_pgroup = !mrb_nil_p(pgroup);
  pid_t pgid = set_pgroup ? (pid_t)mrb_as_int(mrb, pgroup) : 0;
  while (*cmd == ' ' || *cmd == '\t' || *cmd == '\n') cmd++;
  if (!*cmd) {
    errno = ENOENT;
    mrb_sys_fail(mrb, NULL);
  }
  int report[2];
  if (pipe(report) == -1) mrb_sys_fail(mrb, "pipe");
  fcntl(report[0], F_SETFD, FD_CLOEXEC);
  fcntl(report[1], F_SETFD, FD_CLOEXEC);
  sigset_t every, before;
  sigfillset(&every);
  sigprocmask(SIG_SETMASK, &every, &before);
  pid_t pid = fork();
  if (pid == -1) {
    int saved = errno;
    sigprocmask(SIG_SETMASK, &before, NULL);
    close(report[0]);
    close(report[1]);
    errno = saved;
    mrb_sys_fail(mrb, "fork");
  }
  if (pid == 0) {
    for (int number = 1; number < NSIG; number++) {
      struct sigaction action;
      if (sigaction(number, NULL, &action) == 0 && action.sa_handler != SIG_IGN && action.sa_handler != SIG_DFL) signal(number, SIG_DFL);
    }
    sigprocmask(SIG_SETMASK, &before, NULL);
    close(report[0]);
    if (set_pgroup && setpgid(0, pgid) == -1) {
      int failure = errno;
      write(report[1], &failure, sizeof(failure));
      _exit(127);
    }
    close(report[1]);
    if (in != -1) {
      dup2((int)in, STDIN_FILENO);
      if (in > 2) close((int)in);
    }
    if (out != -1) {
      dup2((int)out, STDOUT_FILENO);
      if (out > 2) close((int)out);
    }
    if (err != -1) {
      dup2((int)err, STDERR_FILENO);
      if (err > 2) close((int)err);
    }
    close_from(3);
    execl("/bin/sh", "sh", "-c", cmd, (char *)NULL);
    _exit(127);
  }
  sigprocmask(SIG_SETMASK, &before, NULL);
  close(report[1]);
  int failure = 0;
  ssize_t got = read(report[0], &failure, sizeof(failure));
  close(report[0]);
  if (got == (ssize_t)sizeof(failure)) {
    waitpid(pid, NULL, 0);
    errno = failure;
    mrb_sys_fail(mrb, "setpgid");
  }
  return mrb_int_value(mrb, (mrb_int)pid);
}

static void
set_flag(mrb_state *mrb, mrb_value flags, const char *name, mrb_int platform, mrb_int mruby)
{
  mrb_value pair = mrb_assoc_new(mrb, mrb_int_value(mrb, platform), mrb_int_value(mrb, mruby));
  mrb_hash_set(mrb, flags, mrb_symbol_value(mrb_intern_cstr(mrb, name)), pair);
}

static mrb_value
open_flags(mrb_state *mrb)
{
  mrb_value flags = mrb_hash_new(mrb);
  set_flag(mrb, flags, "RDONLY", O_RDONLY, MRB_O_RDONLY);
  set_flag(mrb, flags, "WRONLY", O_WRONLY, MRB_O_WRONLY);
  set_flag(mrb, flags, "RDWR", O_RDWR, MRB_O_RDWR);
  set_flag(mrb, flags, "APPEND", O_APPEND, MRB_O_APPEND);
  set_flag(mrb, flags, "CREAT", O_CREAT, MRB_O_CREAT);
  set_flag(mrb, flags, "EXCL", O_EXCL, MRB_O_EXCL);
  set_flag(mrb, flags, "TRUNC", O_TRUNC, MRB_O_TRUNC);
#ifdef O_NONBLOCK
  set_flag(mrb, flags, "NONBLOCK", O_NONBLOCK, MRB_O_NONBLOCK);
#endif
#ifdef O_NOCTTY
  set_flag(mrb, flags, "NOCTTY", O_NOCTTY, MRB_O_NOCTTY);
#endif
#ifdef O_BINARY
  set_flag(mrb, flags, "BINARY", O_BINARY, MRB_O_BINARY);
#else
  set_flag(mrb, flags, "BINARY", 0, MRB_O_BINARY);
#endif
#ifdef O_SHARE_DELETE
  set_flag(mrb, flags, "SHARE_DELETE", O_SHARE_DELETE, MRB_O_SHARE_DELETE);
#else
  set_flag(mrb, flags, "SHARE_DELETE", 0, MRB_O_SHARE_DELETE);
#endif
#ifdef O_SYNC
  set_flag(mrb, flags, "SYNC", O_SYNC, MRB_O_SYNC);
#endif
#ifdef O_DSYNC
  set_flag(mrb, flags, "DSYNC", O_DSYNC, MRB_O_DSYNC);
#endif
#ifdef O_RSYNC
  set_flag(mrb, flags, "RSYNC", O_RSYNC, MRB_O_RSYNC);
#endif
#ifdef O_NOFOLLOW
  set_flag(mrb, flags, "NOFOLLOW", O_NOFOLLOW, MRB_O_NOFOLLOW);
#endif
#ifdef O_NOATIME
  set_flag(mrb, flags, "NOATIME", O_NOATIME, MRB_O_NOATIME);
#endif
#ifdef O_DIRECT
  set_flag(mrb, flags, "DIRECT", O_DIRECT, MRB_O_DIRECT);
#endif
#ifdef O_TMPFILE
  set_flag(mrb, flags, "TMPFILE", O_TMPFILE, MRB_O_TMPFILE);
#endif
  return flags;
}

static mrb_value
posix_native_stop_tick(mrb_state *mrb, mrb_value self)
{
  struct itimerval off = {{0, 0}, {0, 0}};
  setitimer(ITIMER_REAL, &off, NULL);
  return mrb_nil_value();
}

static mrb_value
file_chown(mrb_state *mrb, mrb_value self)
{
  mrb_value owner, group;
  const mrb_value *paths;
  mrb_int count;
  mrb_get_args(mrb, "oo*", &owner, &group, &paths, &count);
  for (mrb_int i = 0; i < count; i++) {
    const char *path = mrb_string_cstr(mrb, mrb_ensure_string_type(mrb, paths[i]));
    uid_t uid = mrb_nil_p(owner) ? (uid_t)-1 : (uid_t)mrb_as_int(mrb, owner);
    gid_t gid = mrb_nil_p(group) ? (gid_t)-1 : (gid_t)mrb_as_int(mrb, group);
    if (chown(path, uid, gid) != 0) mrb_sys_fail(mrb, path);
  }
  return mrb_fixnum_value(count);
}

void
mrb_picoruby_posix_native_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "PosixNative");
  struct RClass *file = mrb_singleton_class_ptr(mrb, mrb_obj_value(mrb_class_get(mrb, "File")));
  expand_path = MRB_METHOD_CFUNC(mrb_method_search_vm(mrb, &file, MRB_SYM(expand_path)));
  mrb_define_class_method(mrb, mrb_class_get(mrb, "File"), "expand_path", file_expand_path, MRB_ARGS_ARG(1, 1));
  mrb_define_class_method(mrb, mrb_class_get(mrb, "File"), "chown", file_chown, MRB_ARGS_REQ(2) | MRB_ARGS_REST());
  mrb_define_module_function(mrb, module, "spawn", posix_native_spawn, MRB_ARGS_REQ(5));
  mrb_define_module_function(mrb, module, "stop_tick", posix_native_stop_tick, MRB_ARGS_NONE());
  mrb_define_const(mrb, module, "OPEN_FLAGS", open_flags(mrb));
}

void
mrb_picoruby_posix_native_gem_final(mrb_state *mrb)
{
}
