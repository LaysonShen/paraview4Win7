if (NOT FFMPEG_SOURCE_DIR OR NOT FFMPEG_INSTALL_DIR OR NOT FFMPEG_GIT_BASH)
  message(FATAL_ERROR "FFmpeg build requires source, install, and Git Bash paths")
endif()

file(TO_CMAKE_PATH "${FFMPEG_INSTALL_DIR}" _prefix)
file(TO_CMAKE_PATH "${FFMPEG_SOURCE_DIR}" _source)
if (FFMPEG_SHARED)
  set(_shared --enable-shared --disable-static)
else()
  set(_shared --disable-shared --enable-static)
endif()

set(_configure
  "cd '${_source}' && ./configure --toolchain=msvc --arch=x86_64 --target-os=win64 --prefix='${_prefix}' --disable-doc --disable-ffplay --disable-ffprobe --disable-x86asm ${_shared} --extra-cflags='-I${_prefix}/include' --extra-ldflags='-L${_prefix}/lib'")
execute_process(
  COMMAND "${FFMPEG_GIT_BASH}" --noprofile --norc -c "${_configure}"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "FFmpeg configure failed with ${_rc}")
endif()

set(_jobs "${FFMPEG_JOBS}")
if (NOT _jobs)
  set(_jobs 1)
endif()
execute_process(
  COMMAND "${FFMPEG_MAKE}" "-j${_jobs}"
  WORKING_DIRECTORY "${FFMPEG_SOURCE_DIR}"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "FFmpeg build failed with ${_rc}")
endif()
execute_process(
  COMMAND "${FFMPEG_MAKE}" install
  WORKING_DIRECTORY "${FFMPEG_SOURCE_DIR}"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "FFmpeg install failed with ${_rc}")
endif()
