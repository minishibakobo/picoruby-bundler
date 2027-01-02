#define _GNU_SOURCE
#include <sys/syscall.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static const time_t always = 4102444800;

int
clock_gettime(clockid_t which, struct timespec *told)
{
    if (which != CLOCK_REALTIME && which != CLOCK_REALTIME_COARSE && which != CLOCK_TAI) return syscall(SYS_clock_gettime, which, told);
    told->tv_sec = always;
    told->tv_nsec = 0;
    return 0;
}

int
gettimeofday(struct timeval *told, void *zone)
{
    told->tv_sec = always;
    told->tv_usec = 0;
    return 0;
}

time_t
time(time_t *told)
{
    if (told) *told = always;
    return always;
}

int
timespec_get(struct timespec *told, int base)
{
    if (base != TIME_UTC) return 0;
    clock_gettime(CLOCK_REALTIME, told);
    return base;
}
