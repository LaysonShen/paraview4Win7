#pragma once
#include <time.h>
struct tms { clock_t tms_utime, tms_stime, tms_cutime, tms_cstime; };
static inline clock_t times(struct tms* value)
{
  if (value) { value->tms_utime = value->tms_stime = value->tms_cutime = value->tms_cstime = 0; }
  return clock();
}
