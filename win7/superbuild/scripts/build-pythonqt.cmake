if (NOT PYTHONQT_SOURCE_DIR OR NOT PYTHONQT_QMAKE OR
    NOT PYTHONQT_NMAKE OR NOT PYTHONQT_PYTHON_ROOT OR
    NOT PYTHONQT_PYTHON_VERSION)
  message(FATAL_ERROR "PythonQt build recipe is missing required parameters")
endif()

file(TO_CMAKE_PATH "${PYTHONQT_SOURCE_DIR}" _source)
file(TO_CMAKE_PATH "${PYTHONQT_PYTHON_ROOT}" _python)

function(run_pythonqt_step)
  execute_process(COMMAND ${ARGN} WORKING_DIRECTORY "${_source}")
  if (NOT _rc EQUAL 0)
    list(GET ARGN 0 _command)
    message(FATAL_ERROR "PythonQt step failed (${_rc}): ${_command}")
  endif()
endfunction()

set(_common
  "CONFIG+=release"
  "CONFIG-=debug"
  "PYTHON_VERSION=${PYTHONQT_PYTHON_VERSION}"
  "PYTHON_PATH=${_python}")

execute_process(
  COMMAND "${PYTHONQT_QMAKE}" "${_source}/src/src.pro" ${_common}
  WORKING_DIRECTORY "${_source}/src"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "PythonQt qmake src failed with ${_rc}")
endif()
execute_process(
  COMMAND "${PYTHONQT_NMAKE}" release
  WORKING_DIRECTORY "${_source}/src"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "PythonQt nmake src failed with ${_rc}")
endif()

execute_process(
  COMMAND "${PYTHONQT_QMAKE}" "${_source}/extensions/extensions.pro" ${_common}
  WORKING_DIRECTORY "${_source}/extensions"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "PythonQt qmake extensions failed with ${_rc}")
endif()
execute_process(
  COMMAND "${PYTHONQT_NMAKE}" release
  WORKING_DIRECTORY "${_source}/extensions"
  RESULT_VARIABLE _rc)
if (NOT _rc EQUAL 0)
  message(FATAL_ERROR "PythonQt nmake extensions failed with ${_rc}")
endif()
