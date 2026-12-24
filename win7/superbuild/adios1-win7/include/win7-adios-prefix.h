#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#ifdef min
#undef min
#endif
#ifdef max
#undef max
#endif
#if defined(_MSC_VER)
#define __attribute__(x)
#endif

