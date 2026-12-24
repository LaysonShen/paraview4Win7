if (win7_qt_root)
  file(TO_CMAKE_PATH "${win7_qt_root}" _pythonqt_qt_root)
  set(_pythonqt_qt_bin "${_pythonqt_qt_root}/bin")
else()
  get_filename_component(_pythonqt_qt_bin "${Qt5Core_DIR}/../../../bin" ABSOLUTE)
endif()
find_program(PYTHONQT_QMAKE
  NAMES qmake.exe qmake
  PATHS "${_pythonqt_qt_bin}"
  NO_DEFAULT_PATH)
set(_pythonqt_python_root "")
set(_pythonqt_python_version "3.8")
if (win7_python_root)
  file(TO_CMAKE_PATH "${win7_python_root}" _pythonqt_python_root)
elseif (Python3_EXECUTABLE)
  get_filename_component(_pythonqt_python_root "${Python3_EXECUTABLE}" DIRECTORY)
endif()
if (win7_python_version)
  set(_pythonqt_python_version "${win7_python_version}")
elseif (Python3_VERSION_MAJOR AND Python3_VERSION_MINOR)
  set(_pythonqt_python_version "${Python3_VERSION_MAJOR}.${Python3_VERSION_MINOR}")
endif()

superbuild_add_project(pythonqt
  DEPENDS
    qt5
    python3
    cxx17
  LICENSE_FILES
    COPYING
  SPDX_LICENSE_IDENTIFIER
    LGPL-2.1-only
  SPDX_COPYRIGHT_TEXT
    "Copyright (c) MeVis Medical Solutions AG and PythonQt contributors"
  CONFIGURE_COMMAND
    "${CMAKE_COMMAND}" -E echo "PythonQt uses qmake in its build recipe"
  BUILD_COMMAND
    "${CMAKE_COMMAND}"
      "-DPYTHONQT_SOURCE_DIR=<SOURCE_DIR>"
      "-DPYTHONQT_QMAKE=${PYTHONQT_QMAKE}"
      "-DPYTHONQT_NMAKE=${win7_nmake_exe}"
      "-DPYTHONQT_PYTHON_ROOT=${_pythonqt_python_root}"
      "-DPYTHONQT_PYTHON_VERSION=${_pythonqt_python_version}"
      -P "${CMAKE_CURRENT_LIST_DIR}/../scripts/build-pythonqt.cmake"
  INSTALL_COMMAND
    "${CMAKE_COMMAND}"
      "-DPYTHONQT_SOURCE_DIR=<SOURCE_DIR>"
      "-DPYTHONQT_INSTALL_DIR=<INSTALL_DIR>"
      -P "${CMAKE_CURRENT_LIST_DIR}/../scripts/install-pythonqt.cmake"
  BUILD_IN_SOURCE 0)
