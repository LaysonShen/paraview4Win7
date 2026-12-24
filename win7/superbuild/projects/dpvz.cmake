set(dpvz_ser FALSE)
if (NOT mpi_enabled)
  set(dpvz_ser TRUE)
endif()

superbuild_add_project(dpvz
  DEPENDS
    zlib
    cxx17
  DEPENDS_OPTIONAL
    mpi
  LICENSE_FILES
    LICENSE
  SPDX_LICENSE_IDENTIFIER
    LicenseRef-Sandia
  SPDX_COPYRIGHT_TEXT
    "Copyright (c) 2025, Sandia National Laboratories"
  CMAKE_ARGS
    -DCMAKE_INSTALL_LIBDIR:STRING=lib
    -DBUILD_SHARED_LIBS:BOOL=${BUILD_SHARED_LIBS}
    -DDPVZ_MPI:BOOL=${mpi_enabled}
    -DDPVZ_SERIAL:BOOL=${dpvz_ser})
