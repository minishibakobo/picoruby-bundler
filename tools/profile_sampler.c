#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <ucontext.h>
#include <unistd.h>

#define SAMPLES_MAX 1000000

static void *samples[SAMPLES_MAX];
static volatile int count;
static int from_start;

static void *
program_counter(ucontext_t *context)
{
#if defined(__x86_64__)
  return (void *)context->uc_mcontext.gregs[REG_RIP];
#elif defined(__aarch64__)
  return (void *)context->uc_mcontext.pc;
#else
#error "profile_sampler.c does not know this processor"
#endif
}

static void
take_sample(int number, siginfo_t *info, void *context)
{
  if (count < SAMPLES_MAX && (from_start || getenv("PROFILE_ON"))) samples[count++] = program_counter(context);
}

__attribute__((constructor)) static void
start(void)
{
  char program[4096] = "";
  if (!getenv("PROFILE_BINARY") || readlink("/proc/self/exe", program, sizeof(program) - 1) < 0) return;
  if (strcmp(program, getenv("PROFILE_BINARY")) != 0) return;
  from_start = getenv("PROFILE_FROM_START") != NULL;
  struct sigaction action = { .sa_sigaction = take_sample, .sa_flags = SA_SIGINFO | SA_RESTART };
  sigaction(SIGPROF, &action, NULL);
  struct itimerval interval = { { 0, 1000 }, { 0, 1000 } };
  setitimer(ITIMER_PROF, &interval, NULL);
}

__attribute__((destructor)) static void
finish(void)
{
  struct itimerval off = { { 0, 0 }, { 0, 0 } };
  if (count == 0) return;
  setitimer(ITIMER_PROF, &off, NULL);
  char path[4096];
  snprintf(path, sizeof(path), "%s/%d", getenv("PROFILE_DIRECTORY"), getpid());
  FILE *file = fopen(path, "w");
  if (!file) return;
  for (int i = 0; i < count; i++) {
    Dl_info found;
    if (dladdr(samples[i], &found) && found.dli_fname) fprintf(file, "%lx %s\n", (unsigned long)((char *)samples[i] - (char *)found.dli_fbase), found.dli_fname);
  }
  fclose(file);
}
