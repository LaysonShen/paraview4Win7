superbuild_add_project(ffmpeg
  DEPENDS
    zlib
  LICENSE_FILES
    COPYING.GPLv2
    COPYING.LGPLv2.1
  SPDX_LICENSE_IDENTIFIER
    LGPL-2.1-or-later
  SPDX_COPYRIGHT_TEXT
    "Copyright (c) the FFmpeg developers"
  CONFIGURE_COMMAND
    "${CMAKE_COMMAND}" -E echo "FFmpeg configure runs in the build recipe"
  BUILD_COMMAND
    "${CMAKE_COMMAND}"
      -DFFMPEG_SOURCE_DIR=<SOURCE_DIR>
      -DFFMPEG_INSTALL_DIR=<INSTALL_DIR>
      -DFFMPEG_GIT_BASH=${win7_git_bash}
      -DFFMPEG_MAKE=${win7_make_exe}
      -DFFMPEG_JOBS=${SUPERBUILD_PROJECT_PARALLELISM}
      -DFFMPEG_SHARED=${BUILD_SHARED_LIBS}
      -P "${CMAKE_CURRENT_LIST_DIR}/../scripts/build-ffmpeg.cmake"
  INSTALL_COMMAND
    "${CMAKE_COMMAND}" -E echo "FFmpeg is installed by its build recipe"
  BUILD_IN_SOURCE 0)
