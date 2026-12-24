get_filename_component(_ONNXRUNTIME_PREFIX "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)

if(NOT TARGET onnxruntime::onnxruntime)
  add_library(onnxruntime::onnxruntime SHARED IMPORTED)
  set_target_properties(onnxruntime::onnxruntime PROPERTIES
    IMPORTED_IMPLIB "${_ONNXRUNTIME_PREFIX}/lib/onnxruntime.lib"
    IMPORTED_LOCATION "${_ONNXRUNTIME_PREFIX}/bin/onnxruntime.dll"
    INTERFACE_INCLUDE_DIRECTORIES "${_ONNXRUNTIME_PREFIX}/include")
endif()

unset(_ONNXRUNTIME_PREFIX)
