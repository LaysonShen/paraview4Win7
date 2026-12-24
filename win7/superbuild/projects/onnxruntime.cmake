superbuild_add_project(onnxruntime
  DEPENDS
    cxx17
    eigen
  LICENSE_FILES
    LICENSE
    ThirdPartyNotices.txt
  SPDX_LICENSE_IDENTIFIER
    MIT
  SPDX_COPYRIGHT_TEXT
    "Copyright (c) Microsoft Corporation"
  CONFIGURE_COMMAND
    "${CMAKE_COMMAND}" -E echo "ONNX Runtime uses a custom Windows 7 build script"
  BUILD_COMMAND
    "${CMAKE_COMMAND}"
      "-DONNXRUNTIME_SOURCE_DIR=<SOURCE_DIR>"
      "-DONNXRUNTIME_BINARY_DIR=<BINARY_DIR>"
      "-DONNXRUNTIME_INSTALL_DIR=<INSTALL_DIR>"
      "-DWIN7_CMAKE_EXE=${CMAKE_COMMAND}"
      "-DWIN7_NINJA_EXE=${CMAKE_MAKE_PROGRAM}"
      "-DWIN7_GIT_EXE=${win7_git_exe}"
      "-DWIN7_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}"
      "-DWIN7_PROJECT_INCLUDE=${CMAKE_PROJECT_INCLUDE}"
      "-DWIN7_PYTHON_EXECUTABLE=${win7_python_executable}"
      "-DWIN7_JOBS=${SUPERBUILD_PROJECT_PARALLELISM}"
      "-DEIGEN_INCLUDE_DIR=<INSTALL_DIR>/include/eigen3"
      "-DONNXRUNTIME_CONFIG_FILE=${CMAKE_CURRENT_LIST_DIR}/../cmake/onnxruntimeConfig.cmake"
      -P "${CMAKE_CURRENT_LIST_DIR}/../scripts/build-onnxruntime.cmake"
  INSTALL_COMMAND
    "${CMAKE_COMMAND}" -E echo "ONNX Runtime was installed by the build recipe"
  BUILD_IN_SOURCE 0)
