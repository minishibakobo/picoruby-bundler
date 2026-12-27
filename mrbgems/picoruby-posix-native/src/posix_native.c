#if defined(__linux__)
#define _GNU_SOURCE
#endif
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/syscall.h>
#include <sys/sysmacros.h>
#endif

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/error.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/io.h>
#include <mruby/proc.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include "task.h"
#include "picoruby-machine/include/hal.h"

extern struct mrb_data_type mrb_io_type;

#if defined(__APPLE__)
#define ST_ATIM(st) ((st)->st_atimespec)
#define ST_MTIM(st) ((st)->st_mtimespec)
#define ST_CTIM(st) ((st)->st_ctimespec)
#else
#define ST_ATIM(st) ((st)->st_atim)
#define ST_MTIM(st) ((st)->st_mtim)
#define ST_CTIM(st) ((st)->st_ctim)
#endif

struct birth_time {
  int known;
  long long sec;
  long nsec;
};

static void
linux_birth_time(int dirfd, const char *path, int flags, struct birth_time *birth)
{
  birth->known = 0;
#if defined(__linux__) && defined(STATX_BTIME)
  struct statx stx;
  if (statx(dirfd, path, flags, STATX_BTIME, &stx) == 0 && (stx.stx_mask & STATX_BTIME)) {
    birth->known = 1;
    birth->sec = stx.stx_btime.tv_sec;
    birth->nsec = stx.stx_btime.tv_nsec;
  }
#else
  (void)dirfd;
  (void)path;
  (void)flags;
#endif
}

static mrb_value
stat_values(mrb_state *mrb, struct stat *st, struct birth_time *birth)
{
  mrb_value values[22];
  values[0] = mrb_int_value(mrb, (mrb_int)st->st_dev);
  values[1] = mrb_int_value(mrb, (mrb_int)st->st_ino);
  values[2] = mrb_int_value(mrb, (mrb_int)st->st_mode);
  values[3] = mrb_int_value(mrb, (mrb_int)st->st_nlink);
  values[4] = mrb_int_value(mrb, (mrb_int)st->st_uid);
  values[5] = mrb_int_value(mrb, (mrb_int)st->st_gid);
  values[6] = mrb_int_value(mrb, (mrb_int)st->st_rdev);
  values[7] = mrb_int_value(mrb, (mrb_int)st->st_size);
  values[8] = mrb_int_value(mrb, (mrb_int)st->st_blksize);
  values[9] = mrb_int_value(mrb, (mrb_int)st->st_blocks);
  values[10] = mrb_int_value(mrb, (mrb_int)ST_ATIM(st).tv_sec);
  values[11] = mrb_int_value(mrb, (mrb_int)ST_ATIM(st).tv_nsec);
  values[12] = mrb_int_value(mrb, (mrb_int)ST_MTIM(st).tv_sec);
  values[13] = mrb_int_value(mrb, (mrb_int)ST_MTIM(st).tv_nsec);
  values[14] = mrb_int_value(mrb, (mrb_int)ST_CTIM(st).tv_sec);
  values[15] = mrb_int_value(mrb, (mrb_int)ST_CTIM(st).tv_nsec);
#if defined(__APPLE__)
  values[16] = mrb_int_value(mrb, (mrb_int)st->st_birthtimespec.tv_sec);
  values[17] = mrb_int_value(mrb, (mrb_int)st->st_birthtimespec.tv_nsec);
#else
  values[16] = birth->known ? mrb_int_value(mrb, (mrb_int)birth->sec) : mrb_nil_value();
  values[17] = birth->known ? mrb_int_value(mrb, (mrb_int)birth->nsec) : mrb_nil_value();
#endif
  values[18] = mrb_int_value(mrb, (mrb_int)major(st->st_dev));
  values[19] = mrb_int_value(mrb, (mrb_int)minor(st->st_dev));
  values[20] = mrb_int_value(mrb, (mrb_int)major(st->st_rdev));
  values[21] = mrb_int_value(mrb, (mrb_int)minor(st->st_rdev));
  return mrb_ary_new_from_values(mrb, 22, values);
}

static mrb_value
posix_native_stat(mrb_state *mrb, mrb_value self)
{
  const char *path;
  struct stat st;
  mrb_get_args(mrb, "z", &path);
  struct birth_time birth;
  if (stat(path, &st) == -1) mrb_sys_fail(mrb, path);
  linux_birth_time(AT_FDCWD, path, 0, &birth);
  return stat_values(mrb, &st, &birth);
}

static mrb_value
posix_native_lstat(mrb_state *mrb, mrb_value self)
{
  const char *path;
  struct stat st;
  mrb_get_args(mrb, "z", &path);
  struct birth_time birth;
  if (lstat(path, &st) == -1) mrb_sys_fail(mrb, path);
  linux_birth_time(AT_FDCWD, path, AT_SYMLINK_NOFOLLOW, &birth);
  return stat_values(mrb, &st, &birth);
}

static mrb_value
posix_native_fstat(mrb_state *mrb, mrb_value self)
{
  mrb_int fd;
  struct stat st;
  mrb_get_args(mrb, "i", &fd);
  struct birth_time birth;
  if (fstat((int)fd, &st) == -1) mrb_sys_fail(mrb, NULL);
#if defined(__linux__)
  linux_birth_time((int)fd, "", AT_EMPTY_PATH, &birth);
#else
  linux_birth_time(-1, NULL, 0, &birth);
#endif
  return stat_values(mrb, &st, &birth);
}

static mrb_value
posix_native_strerror(mrb_state *mrb, mrb_value self)
{
  mrb_int number;
  mrb_get_args(mrb, "i", &number);
  return mrb_str_new_cstr(mrb, strerror((int)number));
}

static mrb_value
posix_native_fcntl(mrb_state *mrb, mrb_value self)
{
  mrb_int fd, cmd, arg;
  mrb_get_args(mrb, "iii", &fd, &cmd, &arg);
  int result = fcntl((int)fd, (int)cmd, (int)arg);
  if (result == -1) mrb_sys_fail(mrb, NULL);
  return mrb_int_value(mrb, result);
}

static mrb_value
posix_native_dup2(mrb_state *mrb, mrb_value self)
{
  mrb_int from, to;
  mrb_get_args(mrb, "ii", &from, &to);
  if (dup2((int)from, (int)to) == -1) mrb_sys_fail(mrb, NULL);
  return mrb_int_value(mrb, to);
}

static mrb_value
posix_native_lseek(mrb_state *mrb, mrb_value self)
{
  mrb_int fd, offset, whence;
  mrb_get_args(mrb, "iii", &fd, &offset, &whence);
  off_t result = lseek((int)fd, (off_t)offset, (int)whence);
  if (result == -1) mrb_sys_fail(mrb, NULL);
  return mrb_int_value(mrb, (mrb_int)result);
}

static mrb_value
posix_native_read_pending(mrb_state *mrb, mrb_value self)
{
  mrb_value io;
  mrb_get_args(mrb, "o", &io);
  struct mrb_io *fptr = (struct mrb_io *)mrb_data_get_ptr(mrb, io, &mrb_io_type);
  if (fptr == NULL || fptr->buf == NULL) return mrb_fixnum_value(0);
  return mrb_fixnum_value(fptr->buf->len);
}

static int
utf8_character_length(const unsigned char *bytes, int size)
{
  unsigned char lead = bytes[0];
  if (lead < 0x80) return 1;
  int length = lead >= 0xf0 ? 4 : lead >= 0xe0 ? 3 : 2;
  if (lead < 0xc2 || lead > 0xf4) return 1;
  for (int i = 1; i < length; i++) {
    if (i == size) return 0;
    unsigned char low = 0x80;
    unsigned char high = 0xbf;
    if (i == 1 && lead == 0xe0) low = 0xa0;
    if (i == 1 && lead == 0xed) high = 0x9f;
    if (i == 1 && lead == 0xf0) low = 0x90;
    if (i == 1 && lead == 0xf4) high = 0x8f;
    if (bytes[i] < low || bytes[i] > high) return 1;
  }
  return length;
}

static mrb_value
posix_native_take_character(mrb_state *mrb, mrb_value self)
{
  mrb_value io;
  mrb_bool at_end;
  mrb_get_args(mrb, "ob", &io, &at_end);
  struct mrb_io *fptr = (struct mrb_io *)mrb_data_get_ptr(mrb, io, &mrb_io_type);
  if (fptr == NULL || fptr->buf == NULL || fptr->buf->len == 0) return mrb_nil_value();
  struct mrb_io_buf *buf = fptr->buf;
  int length = utf8_character_length((const unsigned char *)buf->mem + buf->start, buf->len);
  if (length == 0) {
    if (!at_end) return mrb_nil_value();
    length = buf->len;
  }
  mrb_value character = mrb_str_new(mrb, buf->mem + buf->start, length);
  buf->start += length;
  buf->len -= length;
  if (buf->len == 0) buf->start = 0;
  return character;
}

static mrb_value
posix_native_read_ahead(mrb_state *mrb, mrb_value self)
{
  mrb_value io;
  mrb_get_args(mrb, "o", &io);
  struct mrb_io *fptr = (struct mrb_io *)mrb_data_get_ptr(mrb, io, &mrb_io_type);
  if (fptr == NULL || fptr->buf == NULL || fptr->fd < 0) mrb_raise(mrb, E_IO_ERROR, "closed stream");
  struct mrb_io_buf *buf = fptr->buf;
  if (buf->start > 0) {
    memmove(buf->mem, buf->mem + buf->start, buf->len);
    buf->start = 0;
  }
  ssize_t size = read(fptr->fd, buf->mem + buf->len, MRB_IO_BUF_SIZE - buf->len);
  if (size < 0) {
    if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) return mrb_nil_value();
    mrb_sys_fail(mrb, NULL);
  }
  buf->len += (short)size;
  fptr->eof = buf->len == 0;
  return mrb_fixnum_value((mrb_int)size);
}

static mrb_value
posix_native_setpgid(mrb_state *mrb, mrb_value self)
{
  mrb_int pid, pgid;
  mrb_get_args(mrb, "ii", &pid, &pgid);
  if (setpgid((pid_t)pid, (pid_t)pgid) == -1) mrb_sys_fail(mrb, NULL);
  return mrb_fixnum_value(0);
}

static mrb_value
posix_native_getpgid(mrb_state *mrb, mrb_value self)
{
  mrb_int pid;
  mrb_get_args(mrb, "i", &pid);
  pid_t result = getpgid((pid_t)pid);
  if (result == -1) mrb_sys_fail(mrb, NULL);
  return mrb_int_value(mrb, (mrb_int)result);
}

static mrb_value
posix_native_getpgrp(mrb_state *mrb, mrb_value self)
{
  return mrb_int_value(mrb, (mrb_int)getpgrp());
}

static mrb_value
posix_native_getgroups(mrb_state *mrb, mrb_value self)
{
  int count = getgroups(0, NULL);
  if (count == -1) mrb_sys_fail(mrb, NULL);
  mrb_value result = mrb_ary_new_capa(mrb, count);
  if (count == 0) return result;
  gid_t *groups = (gid_t *)mrb_malloc(mrb, sizeof(gid_t) * count);
  count = getgroups(count, groups);
  if (count == -1) {
    mrb_free(mrb, groups);
    mrb_sys_fail(mrb, NULL);
  }
  for (int i = 0; i < count; i++) {
    mrb_ary_push(mrb, result, mrb_int_value(mrb, (mrb_int)groups[i]));
  }
  mrb_free(mrb, groups);
  return result;
}

static mrb_value
posix_native_link(mrb_state *mrb, mrb_value self)
{
  const char *old, *new;
  mrb_get_args(mrb, "zz", &old, &new);
  if (link(old, new) == -1) mrb_sys_fail(mrb, new);
  return mrb_fixnum_value(0);
}

static mrb_value
posix_native_mkfifo(mrb_state *mrb, mrb_value self)
{
  const char *path;
  mrb_int mode;
  mrb_get_args(mrb, "zi", &path, &mode);
  if (mkfifo(path, (mode_t)mode) == -1) mrb_sys_fail(mrb, path);
  return mrb_fixnum_value(0);
}

static mrb_value
posix_native_chown(mrb_state *mrb, mrb_value self)
{
  const char *path;
  mrb_int owner, group;
  mrb_bool follow;
  mrb_get_args(mrb, "ziib", &path, &owner, &group, &follow);
  int result = follow ? chown(path, (uid_t)owner, (gid_t)group) : lchown(path, (uid_t)owner, (gid_t)group);
  if (result == -1) mrb_sys_fail(mrb, path);
  return mrb_fixnum_value(0);
}

static mrb_value
posix_native_lchmod(mrb_state *mrb, mrb_value self)
{
  const char *path;
  mrb_int mode;
  mrb_get_args(mrb, "zi", &path, &mode);
  if (fchmodat(AT_FDCWD, path, (mode_t)mode, AT_SYMLINK_NOFOLLOW) == -1) mrb_sys_fail(mrb, path);
  return mrb_fixnum_value(0);
}

static mrb_func_t expand_path;

static mrb_value
file_expand_path(mrb_state *mrb, mrb_value self)
{
  if (mrb_get_argc(mrb) != 2 || !mrb_nil_p(mrb_get_argv(mrb)[1])) return expand_path(mrb, self);
  mrb_value path = mrb_get_argv(mrb)[0];
  return mrb_funcall_argv(mrb, self, MRB_SYM(expand_path), 1, &path);
}

static mrb_value
posix_native_utime(mrb_state *mrb, mrb_value self)
{
  const char *path;
  mrb_int seconds[2], nanoseconds[2];
  mrb_get_args(mrb, "ziiii", &path, &seconds[0], &nanoseconds[0], &seconds[1], &nanoseconds[1]);
  struct timespec times[2];
  for (int i = 0; i < 2; i++) times[i] = (struct timespec){.tv_sec = (time_t)seconds[i], .tv_nsec = nanoseconds[i] < 0 ? UTIME_NOW : (long)nanoseconds[i]};
  if (utimensat(AT_FDCWD, path, times, 0) != 0) mrb_sys_fail(mrb, path);
  return mrb_nil_value();
}

static mrb_value
posix_native_truncate(mrb_state *mrb, mrb_value self)
{
  const char *path;
  mrb_int length;
  mrb_get_args(mrb, "zi", &path, &length);
  if (truncate(path, (off_t)length) == -1) mrb_sys_fail(mrb, path);
  return mrb_fixnum_value(0);
}

long
posix_native_sysconf(int name)
{
  DIR *descriptors = name == _SC_OPEN_MAX ? opendir("/dev/fd") : NULL;
  if (descriptors == NULL) return sysconf(name);
  int highest = 0;
  for (struct dirent *entry; (entry = readdir(descriptors)) != NULL;) {
    int fd = atoi(entry->d_name);
    if (fd > highest) highest = fd;
  }
  closedir(descriptors);
  return highest + 1;
}

static void
close_from(int lowfd)
{
#if defined(__linux__) && defined(SYS_close_range)
  if (syscall(SYS_close_range, (unsigned int)lowfd, ~0U, 0) == 0) return;
#endif
  int max_fd = (int)posix_native_sysconf(_SC_OPEN_MAX);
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

static struct itimerval tick_timer;

static void
fork_prepare(void)
{
  getitimer(ITIMER_REAL, &tick_timer);
}

static mrb_value
posix_native_stop_tick(mrb_state *mrb, mrb_value self)
{
  struct itimerval off = {{0, 0}, {0, 0}};
  getitimer(ITIMER_REAL, &tick_timer);
  setitimer(ITIMER_REAL, &off, NULL);
  return mrb_nil_value();
}

static mrb_value
posix_native_resume_tick(mrb_state *mrb, mrb_value self)
{
  setitimer(ITIMER_REAL, &tick_timer, NULL);
  return mrb_nil_value();
}

static volatile sig_atomic_t signal_pending[NSIG];
static volatile sig_atomic_t any_signal_pending;
static bool signal_owned[NSIG];
static bool signal_service_running;

static void
on_signal(int number)
{
  if (signal_pending[number]) {
    signal(number, SIG_DFL);
    raise(number);
    return;
  }
  signal_pending[number] = 1;
  any_signal_pending = 1;
}

static void
on_signal_do_nothing(int number)
{
  (void)number;
}

static void
signal_service(mrb_state *mrb, void *data)
{
  (void)data;
  if (!any_signal_pending) return;
  mrb_value module = mrb_obj_value(mrb_module_get_id(mrb, MRB_SYM(PosixNative)));
  mrb_value runner = mrb_iv_get(mrb, module, MRB_IVSYM(__signal_runner));
  mrb_value caught = mrb_iv_get(mrb, module, MRB_IVSYM(__signals_caught));
  if (!mrb_proc_p(runner) || !mrb_array_p(caught)) return;
  any_signal_pending = 0;
  int arena = mrb_gc_arena_save(mrb);
  for (int number = 1; number < NSIG; number++) {
    if (!signal_pending[number]) continue;
    signal_pending[number] = 0;
    mrb_ary_push(mrb, caught, mrb_fixnum_value(number));
    mrb_create_task(mrb, mrb_proc_ptr(runner), mrb_str_new_lit(mrb, "signal"), mrb_fixnum_value(0), mrb_nil_value());
    mrb_gc_arena_restore(mrb, arena);
  }
}

static mrb_value
posix_native_trap(mrb_state *mrb, mrb_value self)
{
  mrb_int number;
  mrb_value mode;
  mrb_bool keep_ignored = FALSE;
  mrb_get_args(mrb, "io|b", &number, &mode, &keep_ignored);
  if (number < 1 || number >= NSIG) mrb_raisef(mrb, mrb->eStandardError_class, "invalid signal number (%i)", number);
  struct sigaction action;
  if (keep_ignored && (sigaction((int)number, NULL, &action) == -1 || action.sa_handler != SIG_DFL)) return mrb_false_value();
  signal_owned[number] = true;
  memset(&action, 0, sizeof(action));
  sigemptyset(&action.sa_mask);
  action.sa_flags = SA_RESTART;
  if (mrb_symbol_p(mode)) {
    action.sa_handler = SIG_IGN;
  }
  else if (mrb_nil_p(mode)) {
    action.sa_handler = on_signal_do_nothing;
  }
  else {
    action.sa_handler = mrb_test(mode) ? on_signal : SIG_DFL;
  }
  if (mrb_test(mode) && !signal_service_running) {
    picorb_scheduler_service_add(mrb, signal_service, NULL);
    signal_service_running = true;
  }
  signal_pending[number] = 0;
  if (sigaction((int)number, &action, NULL) == -1) mrb_sys_fail(mrb, NULL);
  return mrb_true_value();
}

#ifdef MRB_USE_C_STACK_CHECK
#define C_STACK_HEADROOM (1024 * 1024)
#define C_STACK_MAX (256 * 1024 * 1024)

static void
limit_c_stack(mrb_state *mrb)
{
  struct rlimit limit;
  char here;
  if (getrlimit(RLIMIT_STACK, &limit) != 0) return;
  uintptr_t size = limit.rlim_cur == RLIM_INFINITY || limit.rlim_cur > C_STACK_MAX ? C_STACK_MAX : (uintptr_t)limit.rlim_cur;
  if (size <= 2 * C_STACK_HEADROOM) return;
  mrb_c_stack_limit_set(mrb, (void *)((uintptr_t)&here - (size - C_STACK_HEADROOM)));
}
#else
#define limit_c_stack(mrb) ((void)0)
#endif

void
mrb_picoruby_posix_native_gem_init(mrb_state *mrb)
{
  limit_c_stack(mrb);
  static int atfork_registered = 0;
  if (!atfork_registered) {
    pthread_atfork(fork_prepare, NULL, NULL);
    atfork_registered = 1;
  }
  struct RClass *module = mrb_define_module(mrb, "PosixNative");
  mrb_define_module_function(mrb, module, "stat", posix_native_stat, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "lstat", posix_native_lstat, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "fstat", posix_native_fstat, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "fcntl", posix_native_fcntl, MRB_ARGS_REQ(3));
  mrb_define_module_function(mrb, module, "dup2", posix_native_dup2, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "lseek", posix_native_lseek, MRB_ARGS_REQ(3));
  mrb_define_module_function(mrb, module, "read_pending", posix_native_read_pending, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "take_character", posix_native_take_character, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "read_ahead", posix_native_read_ahead, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "setpgid", posix_native_setpgid, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "getpgid", posix_native_getpgid, MRB_ARGS_REQ(1));
  mrb_define_module_function(mrb, module, "getpgrp", posix_native_getpgrp, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "getgroups", posix_native_getgroups, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "link", posix_native_link, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "mkfifo", posix_native_mkfifo, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "chown", posix_native_chown, MRB_ARGS_REQ(4));
  mrb_define_module_function(mrb, module, "lchmod", posix_native_lchmod, MRB_ARGS_REQ(2));
  struct RClass *file = mrb_singleton_class_ptr(mrb, mrb_obj_value(mrb_class_get(mrb, "File")));
  expand_path = MRB_METHOD_CFUNC(mrb_method_search_vm(mrb, &file, MRB_SYM(expand_path)));
  mrb_define_class_method(mrb, mrb_class_get(mrb, "File"), "expand_path", file_expand_path, MRB_ARGS_ARG(1, 1));
  mrb_define_module_function(mrb, module, "utime", posix_native_utime, MRB_ARGS_REQ(5));
  mrb_define_module_function(mrb, module, "truncate", posix_native_truncate, MRB_ARGS_REQ(2));
  mrb_define_module_function(mrb, module, "spawn", posix_native_spawn, MRB_ARGS_REQ(5));
  mrb_define_module_function(mrb, module, "trap", posix_native_trap, MRB_ARGS_ARG(2, 1));
  mrb_define_module_function(mrb, module, "stop_tick", posix_native_stop_tick, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "resume_tick", posix_native_resume_tick, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, module, "strerror", posix_native_strerror, MRB_ARGS_REQ(1));
#if defined(__linux__) && defined(STATX_BTIME)
  mrb_define_const(mrb, module, "STATX", mrb_true_value());
#endif
  mrb_define_const(mrb, module, "OPEN_FLAGS", open_flags(mrb));
  mrb_define_const(mrb, module, "F_GETFL", mrb_fixnum_value(F_GETFL));
  mrb_define_const(mrb, module, "F_SETFL", mrb_fixnum_value(F_SETFL));
  mrb_define_const(mrb, module, "SOMAXCONN", mrb_fixnum_value(SOMAXCONN));
#ifdef SEEK_DATA
  mrb_define_const(mrb, module, "SEEK_DATA", mrb_fixnum_value(SEEK_DATA));
#endif
#ifdef SEEK_HOLE
  mrb_define_const(mrb, module, "SEEK_HOLE", mrb_fixnum_value(SEEK_HOLE));
#endif
#ifdef EHWPOISON
  mrb_define_const(mrb, module, "EHWPOISON", mrb_fixnum_value(EHWPOISON));
#endif
}

void
mrb_picoruby_posix_native_gem_final(mrb_state *mrb)
{
  for (int number = 1; number < NSIG; number++) {
    if (signal_owned[number]) signal(number, SIG_DFL);
    signal_owned[number] = false;
  }
  if (signal_service_running) picorb_scheduler_service_remove(mrb, signal_service, NULL);
  signal_service_running = false;
}
