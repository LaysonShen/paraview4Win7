#pragma once
#include <winsock2.h>
#ifndef _IOW
#define _IOW(a, b, c) 0
#endif
static inline int win7_ioctl_compat(int fd, unsigned long request, void *arg)
{
  (void)fd;
  (void)request;
  (void)arg;
  return -1;
}
#define ioctl win7_ioctl_compat
