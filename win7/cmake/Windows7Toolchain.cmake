# ParaView Windows 7 x64 toolchain.
#
# Load with:
#   -DCMAKE_TOOLCHAIN_FILE=<source>/win7/cmake/Windows7Toolchain.cmake
#
# The post-project checks live in Windows7Project.cmake.  Keep this file free
# of upstream source edits so that ParaView's own update pipeline can continue
# to be merged without conflicts.

if(CMAKE_HOST_WIN32)
  set(CMAKE_SYSTEM_NAME Windows)
else()
  set(CMAKE_SYSTEM_NAME Windows)
endif()

# x64 only: the official Qt 5.15 msvc2017 build and Windows 7 binary packages
# in this project are 64-bit.
set(CMAKE_SYSTEM_PROCESSOR AMD64)

# CMP0091 makes CMAKE_MSVC_RUNTIME_LIBRARY effective. It must be set before
# the first project()/enable_language() call.
if(POLICY CMP0091)
  cmake_policy(SET CMP0091 NEW)
endif()

# Preprocessor guards in the Windows SDK are controlled by these values.  The
# definitions are repeated in the project include so that plain configure
# re-runs remain correct.
foreach(_pv_lang IN ITEMS C CXX)
  if(NOT CMAKE_${_pv_lang}_FLAGS_INIT MATCHES "(_WIN32_WINNT|WINVER)")
    string(APPEND CMAKE_${_pv_lang}_FLAGS_INIT
      " /D_WIN32_WINNT=0x0601 /DWINVER=0x0601 /DNTDDI_VERSION=0x06010000")
  endif()
endforeach()

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreadedDLL" CACHE STRING
  "Use the dynamic CRT that is deployed app-locally for Windows 7")

# C++17 is required by current ParaView and is supported by the VS2017 v141
# toolset (MSVC 19.10 through 19.16).
set(CMAKE_CXX_STANDARD 17 CACHE STRING "")
set(CMAKE_CXX_STANDARD_REQUIRED ON CACHE BOOL "")
set(CMAKE_CXX_EXTENSIONS OFF CACHE BOOL "")
