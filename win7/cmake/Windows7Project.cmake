# Post-project validation and linker settings for the Windows 7 x64 build.
#
# Pass this file as:
#   -DCMAKE_PROJECT_INCLUDE=<source>/win7/cmake/Windows7Project.cmake

if(NOT WIN32 OR NOT MSVC)
  message(FATAL_ERROR
    "The Windows 7 target must be configured with Visual Studio/MSVC. "
    "Use the VS2017 x64 Native Tools environment.")
endif()

if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
  message(FATAL_ERROR
    "The Windows 7 package is x64-only. Configure with the amd64/x64 "
    "VS2017 environment.")
endif()

# v141 is MSVC 19.10 through 19.16.  Reject v142+ and older toolchains even
# if a newer Visual Studio installation is present alongside VS2017.
if(MSVC_VERSION LESS 1910 OR MSVC_VERSION GREATER_EQUAL 1920)
  message(FATAL_ERROR
    "Windows 7 builds require the VS2017 v141 toolset (MSVC 19.10-19.16). "
    "Detected MSVC_VERSION=${MSVC_VERSION}. Run from a Visual Studio 2017 "
    "x64 Native Tools prompt and select -vcvars_ver=14.16 when applicable.")
endif()

if(CMAKE_VERSION VERSION_LESS "3.15")
  message(FATAL_ERROR
    "The Windows 7 configuration requires CMake 3.15 or newer (3.21+ is "
    "recommended). CMake ${CMAKE_VERSION} is too old.")
endif()

# These are the variables consumed by the Ninja and Visual Studio generators
# when linking executables.  The subsystem version is what Windows uses to
# decide whether a binary may load on Windows 7.
set(CMAKE_C_CREATE_WIN32_EXE "/subsystem:windows,6.01")
set(CMAKE_CXX_CREATE_WIN32_EXE "/subsystem:windows,6.01")
set(CMAKE_C_CREATE_CONSOLE_EXE "/subsystem:console,6.01")
set(CMAKE_CXX_CREATE_CONSOLE_EXE "/subsystem:console,6.01")

# Ensure all translation units see the Windows 7 API level, including targets
# created outside ParaView's own module macros.
add_compile_definitions(
  _WIN32_WINNT=0x0601
  WINVER=0x0601
  NTDDI_VERSION=0x06010000)

if(POLICY CMP0091)
  cmake_policy(SET CMP0091 NEW)
  set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreadedDLL")
endif()

if(NOT DEFINED _PARAVIEW_WIN7_NOTICE_PRINTED)
  set(_PARAVIEW_WIN7_NOTICE_PRINTED TRUE CACHE INTERNAL "")
  message(STATUS
    "ParaView Windows 7 target: VS2017 v141, Win7 API level 6.01, x64")
endif()

if (WIN7_FULL_COMPONENTS)
  include("${CMAKE_CURRENT_LIST_DIR}/Win7FullFeatures.cmake")
endif()

