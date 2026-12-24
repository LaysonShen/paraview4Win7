superbuild_add_project(adios1
  DEPENDS cxx17 python3
  DEPENDS_OPTIONAL mpi zlib
  LICENSE_FILES
    COPYING
  SPDX_LICENSE_IDENTIFIER
    BSD-3-Clause
  SPDX_COPYRIGHT_TEXT
    "Copyright (c) UT-Battelle, Georgia Tech and NC State"
  CMAKE_ARGS
    -DCMAKE_INSTALL_LIBDIR:STRING=lib
    -DBUILD_FORTRAN:BOOL=OFF
    -DBUILD_WRITE:BOOL=ON
    -Dadios_timers:BOOL=OFF
    -Dresearch_transports:BOOL=OFF
    -DBUILD_SHARED_LIBS:BOOL=OFF
    -DM_LIBS:STRING=
    -DADIOS_BUILD_UTILS:BOOL=OFF
    -DADIOS_BUILD_TESTS:BOOL=OFF
    -DADIOS_BUILD_EXAMPLES:BOOL=OFF
    -DMSMPI_INC:FILEPATH=${MSMPI_INC}
    -DMSMPI_LIB64:FILEPATH=${MSMPI_LIB64})

# ADIOS 1.13 predates MSVC support. The compatibility header patch stays
# inside the source tree because the Superbuild overwrites project CFLAGS.
superbuild_apply_patch(adios1 compat-headers
  "Add POSIX-to-Win32 compatibility headers to ADIOS 1.13.1")
superbuild_apply_patch(adios1 cmake
  "Enable the compatibility headers and MS-MPI includes in ADIOS CMake")
superbuild_apply_patch(adios1 install
  "Install platform-named ADIOS static libraries")
superbuild_apply_patch(adios1 msvc-link
  "Define the MSVC callback symbol and include the sleep shim")
superbuild_apply_patch(adios1 windows
  "Replace GCC-only constructs in ADIOS 1.13.1 with MSVC-compatible code")
