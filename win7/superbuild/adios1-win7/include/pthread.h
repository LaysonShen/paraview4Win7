#pragma once
#include <windows.h>
#include <stddef.h>
#include <process.h>
#include <stdlib.h>

typedef SRWLOCK pthread_mutex_t;
typedef CONDITION_VARIABLE pthread_cond_t;
typedef HANDLE pthread_t;
typedef void pthread_attr_t;
typedef void pthread_mutexattr_t;
typedef void pthread_condattr_t;
#define PTHREAD_MUTEX_INITIALIZER SRWLOCK_INIT
#define PTHREAD_COND_INITIALIZER CONDITION_VARIABLE_INIT
#define PTHREAD_CREATE_JOINABLE 1
#define SIG_SETMASK 0

static inline int pthread_mutex_init(pthread_mutex_t* mutex, const pthread_mutexattr_t* attr)
{
  (void)attr;
  InitializeSRWLock(mutex);
  return 0;
}
static inline int pthread_mutex_lock(pthread_mutex_t* mutex)
{
  AcquireSRWLockExclusive(mutex);
  return 0;
}
static inline int pthread_mutex_unlock(pthread_mutex_t* mutex)
{
  ReleaseSRWLockExclusive(mutex);
  return 0;
}
static inline int pthread_mutex_destroy(pthread_mutex_t* mutex)
{
  (void)mutex;
  return 0;
}
static inline int pthread_cond_init(pthread_cond_t* cond, const pthread_condattr_t* attr)
{
  (void)attr;
  InitializeConditionVariable(cond);
  return 0;
}
static inline int pthread_cond_signal(pthread_cond_t* cond)
{
  WakeConditionVariable(cond);
  return 0;
}
static inline int pthread_cond_broadcast(pthread_cond_t* cond)
{
  WakeAllConditionVariable(cond);
  return 0;
}
static inline int pthread_cond_wait(pthread_cond_t* cond, pthread_mutex_t* mutex)
{
  return SleepConditionVariableSRW(cond, mutex, INFINITE, 0) ? 0 : -1;
}
static inline int pthread_cond_destroy(pthread_cond_t* cond)
{
  (void)cond;
  return 0;
}
typedef struct win7_pthread_start {
  void *(*start_routine)(void *);
  void *arg;
} win7_pthread_start;

static unsigned __stdcall win7_pthread_trampoline(void *opaque)
{
  win7_pthread_start *start = (win7_pthread_start *)opaque;
  void *result = start->start_routine(start->arg);
  free(start);
  return (unsigned)(uintptr_t)result;
}

static inline int pthread_create(pthread_t *thread, const pthread_attr_t *attr,
                                 void *(*start_routine)(void *), void *arg)
{
  win7_pthread_start *start;
  uintptr_t handle;
  (void)attr;
  if (!thread || !start_routine) {
    return -1;
  }
  start = (win7_pthread_start *)malloc(sizeof(*start));
  if (!start) {
    return -1;
  }
  start->start_routine = start_routine;
  start->arg = arg;
  handle = _beginthreadex(NULL, 0, win7_pthread_trampoline, start, 0, NULL);
  if (!handle) {
    free(start);
    return -1;
  }
  *thread = (HANDLE)handle;
  return 0;
}

static inline int pthread_join(pthread_t thread, void **retval)
{
  DWORD result = WaitForSingleObject(thread, INFINITE);
  CloseHandle(thread);
  if (retval) {
    *retval = NULL;
  }
  return result == WAIT_OBJECT_0 ? 0 : -1;
}