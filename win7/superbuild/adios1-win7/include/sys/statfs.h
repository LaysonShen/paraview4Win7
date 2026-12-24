#pragma once
#include <sys/stat.h>
struct statfs {
  long f_type;
  long f_bsize;
  unsigned long long f_blocks;
  unsigned long long f_bfree;
  unsigned long long f_bavail;
};
static inline int statfs(const char *path, struct statfs *value)
{
  (void)path;
  if (value) {
    value->f_type = value->f_bsize = 0;
    value->f_blocks = value->f_bfree = value->f_bavail = 0;
  }
  return 0;
}
