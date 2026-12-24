#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <direct.h>
#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <process.h>
#include <stdint.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>

#if !defined(_SSIZE_T_DEFINED)
typedef intptr_t ssize_t;
#define _SSIZE_T_DEFINED
#endif
#ifndef _MODE_T_DEFINED
typedef unsigned short mode_t;
#define _MODE_T_DEFINED
#endif
#ifndef _OFF_T_DEFINED
typedef long long off_t;
#define _OFF_T_DEFINED
#endif

#ifndef STDIN_FILENO
#define STDIN_FILENO 0
#define STDOUT_FILENO 1
#define STDERR_FILENO 2
#endif
#ifndef F_OK
#define F_OK 0
#define R_OK 4
#define W_OK 2
#endif
#ifndef O_RDONLY
#define O_RDONLY _O_RDONLY
#define O_WRONLY _O_WRONLY
#define O_RDWR _O_RDWR
#define O_CREAT _O_CREAT
#define O_TRUNC _O_TRUNC
#define O_APPEND _O_APPEND
#define O_BINARY _O_BINARY
#endif
#ifndef O_LARGEFILE
#define O_LARGEFILE 0
#endif
#ifndef SEEK_SET
#define SEEK_SET 0
#define SEEK_CUR 1
#define SEEK_END 2
#endif

static inline int win7_open_path(const char *path, int flags, ...)
{
  int mode = _S_IREAD | _S_IWRITE;
  if (flags & _O_CREAT)
  {
    va_list args;
    va_start(args, flags);
    mode = va_arg(args, int);
    va_end(args);
  }
  return _open(path, flags, mode);
}
#define open win7_open_path
#define close _close
#define read _read
#define write _write
#define lseek _lseeki64
#define unlink _unlink
#define access _access
#define getcwd _getcwd
#define getpid _getpid
#define isatty _isatty
#define fileno _fileno
#define dup _dup
#define fsync _commit
#define strdup _strdup
#define umask _umask
#define strcasecmp _stricmp
#define strncasecmp _strnicmp
#define popen _popen
#define pclose _pclose
#ifndef S_IRUSR
#define S_IRUSR 0400
#define S_IWUSR 0200
#define S_IXUSR 0100
#define S_IRGRP 0040
#define S_IWGRP 0020
#define S_IXGRP 0010
#define S_IROTH 0004
#define S_IWOTH 0002
#define S_IXOTH 0001
#define S_IRWXU (S_IRUSR | S_IWUSR | S_IXUSR)
#define S_IRWXG (S_IRGRP | S_IWGRP | S_IXGRP)
#endif
#ifndef mkdir
#define mkdir(path, mode) _mkdir(path)
#endif

static inline int ftruncate(int fd, off_t length)
{
  if (_chsize_s(fd, (__int64)length) != 0)
  {
    return -1;
  }
  return 0;
}

static inline unsigned int sleep(unsigned int seconds)
{
  Sleep(seconds * 1000U);
  return 0;
}

static inline int usleep(unsigned int microseconds)
{
  Sleep((microseconds + 999U) / 1000U);
  return 0;
}

static inline int getpagesize(void)
{
  SYSTEM_INFO info;
  GetSystemInfo(&info);
  return (int)info.dwPageSize;
}

#ifndef _SC_PAGESIZE
#define _SC_PAGESIZE 30
#define _SC_PAGE_SIZE _SC_PAGESIZE
#define _SC_PHYS_PAGES 31
#define _SC_AVPHYS_PAGES 32
#endif

static inline long sysconf_value(int name)
{
  SYSTEM_INFO info;
  MEMORYSTATUSEX memory;
  GetSystemInfo(&info);
  switch (name)
  {
    case _SC_PAGESIZE:
      return (long)info.dwPageSize;
    case _SC_PHYS_PAGES:
      memory.dwLength = sizeof(memory);
      return GlobalMemoryStatusEx(&memory) ? (long)(memory.ullTotalPhys / info.dwPageSize) : -1;
    case _SC_AVPHYS_PAGES:
      memory.dwLength = sizeof(memory);
      return GlobalMemoryStatusEx(&memory) ? (long)(memory.ullAvailPhys / info.dwPageSize) : -1;
    default:
      return -1;
  }
}
#define sysconf sysconf_value

static inline ssize_t pread(int fd, void* buffer, size_t count, off_t offset)
{
  __int64 previous = _lseeki64(fd, 0, SEEK_CUR);
  int result;
  if (previous < 0 || _lseeki64(fd, offset, SEEK_SET) < 0)
  {
    return -1;
  }
  result = _read(fd, buffer, (unsigned int)count);
  _lseeki64(fd, previous, SEEK_SET);
  return (ssize_t)result;
}

static inline ssize_t pwrite(int fd, const void* buffer, size_t count, off_t offset)
{
  __int64 previous = _lseeki64(fd, 0, SEEK_CUR);
  int result;
  if (previous < 0 || _lseeki64(fd, offset, SEEK_SET) < 0)
  {
    return -1;
  }
  result = _write(fd, buffer, (unsigned int)count);
  _lseeki64(fd, previous, SEEK_SET);
  return (ssize_t)result;
}
