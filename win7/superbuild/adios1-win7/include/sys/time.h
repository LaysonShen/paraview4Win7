#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <winsock2.h>
#include <windows.h>
#include <time.h>

#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif

static inline int win7_gettimeofday(struct timeval* tv, void* timezone)
{
  FILETIME file_time;
  ULARGE_INTEGER ticks;
  const unsigned __int64 epoch = 116444736000000000ULL;
  (void)timezone;
  if (!tv)
  {
    return 0;
  }
  GetSystemTimeAsFileTime(&file_time);
  ticks.LowPart = file_time.dwLowDateTime;
  ticks.HighPart = file_time.dwHighDateTime;
  ticks.QuadPart = (ticks.QuadPart - epoch) / 10ULL;
  tv->tv_sec = (long)(ticks.QuadPart / 1000000ULL);
  tv->tv_usec = (long)(ticks.QuadPart % 1000000ULL);
  return 0;
}
#ifndef gettimeofday
#define gettimeofday win7_gettimeofday

typedef int clockid_t;
#define CLOCK_REALTIME 0
static inline int win7_clock_gettime(clockid_t clock_id, struct timespec* ts)
{
  struct timeval tv;
  (void)clock_id;
  if (!ts)
  {
    return -1;
  }
  win7_gettimeofday(&tv, 0);
  ts->tv_sec = tv.tv_sec;
  ts->tv_nsec = tv.tv_usec * 1000L;
  return 0;
}
#ifndef clock_gettime
#define clock_gettime win7_clock_gettime
#endif
#endif

struct timespec;
static inline int win7_nanosleep(const struct timespec* request, struct timespec* remaining)
{
  (void)remaining;
  if (!request)
  {
    return -1;
  }
  Sleep((DWORD)(request->tv_sec * 1000L + (request->tv_nsec + 999999L) / 1000000L));
  return 0;
}
#define nanosleep win7_nanosleep
