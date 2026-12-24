if(NOT DEFINED ONNXRUNTIME_SOURCE_DIR OR
   NOT DEFINED ONNXRUNTIME_BINARY_DIR OR
   NOT DEFINED ONNXRUNTIME_INSTALL_DIR OR
   NOT DEFINED WIN7_CMAKE_EXE OR
   NOT DEFINED WIN7_NINJA_EXE OR
   NOT DEFINED WIN7_GIT_EXE OR
   NOT DEFINED WIN7_TOOLCHAIN_FILE OR
   NOT DEFINED WIN7_PROJECT_INCLUDE OR
   NOT DEFINED WIN7_PYTHON_EXECUTABLE OR
   NOT DEFINED EIGEN_INCLUDE_DIR OR
   NOT DEFINED ONNXRUNTIME_CONFIG_FILE)
  message(FATAL_ERROR "build-onnxruntime.cmake is missing a required -D argument")
endif()

function(run_checked)
  execute_process(COMMAND ${ARGN}
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE error)
  if(NOT result EQUAL 0)
    message(FATAL_ERROR "Command failed (${result}): ${ARGN}\n${output}\n${error}")
  endif()
endfunction()

function(fetch_component relative_path url commit)
  set(destination "${ONNXRUNTIME_SOURCE_DIR}/${relative_path}")
  if(EXISTS "${destination}/.git")
    execute_process(
      COMMAND "${WIN7_GIT_EXE}" -C "${destination}" rev-parse HEAD
      RESULT_VARIABLE result OUTPUT_VARIABLE current ERROR_QUIET OUTPUT_STRIP_TRAILING_WHITESPACE)
    if(result EQUAL 0 AND current STREQUAL commit)
      return()
    endif()
  endif()

  if(EXISTS "${destination}")
    file(REMOVE_RECURSE "${destination}")
  endif()
  file(MAKE_DIRECTORY "${destination}")
  run_checked("${WIN7_GIT_EXE}" -C "${destination}" init)
  run_checked("${WIN7_GIT_EXE}" -C "${destination}" remote add origin "${url}")
  run_checked("${WIN7_GIT_EXE}" -C "${destination}" fetch --depth 1 origin "${commit}")
  run_checked("${WIN7_GIT_EXE}" -C "${destination}" checkout --detach FETCH_HEAD)
endfunction()

# Fetch only the components needed by a Windows CPU ONNX Runtime build.
fetch_component("cmake/external/protobuf"
  "https://github.com/protocolbuffers/protobuf.git"
  "2dc747c574b68a808ea4699d26942c8132fe2b09")
fetch_component("cmake/external/date"
  "https://github.com/HowardHinnant/date.git"
  "e7e1482087f58913b80a20b04d5c58d9d6d90155")
fetch_component("cmake/external/SafeInt/safeint"
  "https://github.com/dcleblanc/SafeInt.git"
  "a104e0cf23be4fe848f7ef1f3e8996fe429b06bb")
fetch_component("cmake/external/optional-lite"
  "https://github.com/martinmoene/optional-lite.git"
  "4acf4553baa886e10e6613fe1452b706b0250e78")
fetch_component("cmake/external/mp11"
  "https://github.com/boostorg/mp11.git"
  "21cace4e574180ba64d9307a5e4ea9e5e94d3e8d")
fetch_component("cmake/external/json"
  "https://github.com/nlohmann/json.git"
  "d98bf0278d6f59a58271425963a8422ff48fe249")
fetch_component("cmake/external/re2"
  "https://github.com/google/re2.git"
  "30cad267151fa8f1b17da8c1ef0571da6da9a8f1")
fetch_component("cmake/external/flatbuffers"
  "https://github.com/google/flatbuffers.git"
  "6df40a2471737b27271bdd9b900ab5f3aec746c7")
fetch_component("cmake/external/onnx"
  "https://github.com/onnx/onnx.git"
  "adeb09b3af63939c507355f1ef6bca9c32e7e244")

set(configure_args
  -S "${ONNXRUNTIME_SOURCE_DIR}/cmake"
  -B "${ONNXRUNTIME_BINARY_DIR}"
  -G "Ninja"
  "-DCMAKE_MAKE_PROGRAM=${WIN7_NINJA_EXE}"
  -DCMAKE_BUILD_TYPE=Release
  "-DCMAKE_TOOLCHAIN_FILE=${WIN7_TOOLCHAIN_FILE}"
  "-DCMAKE_PROJECT_INCLUDE=${WIN7_PROJECT_INCLUDE}"
  "-DCMAKE_INSTALL_PREFIX=${ONNXRUNTIME_INSTALL_DIR}"
  -DCMAKE_INSTALL_BINDIR=bin
  -DCMAKE_INSTALL_LIBDIR=lib
  -DCMAKE_INSTALL_INCLUDEDIR=include
  "-DPYTHON_EXECUTABLE=${WIN7_PYTHON_EXECUTABLE}"
  -Donnxruntime_BUILD_SHARED_LIB=ON
  -Donnxruntime_BUILD_UNIT_TESTS=OFF
  -Donnxruntime_BUILD_BENCHMARKS=OFF
  -Donnxruntime_ENABLE_PYTHON=OFF
  -Donnxruntime_ENABLE_TRAINING=OFF
  -Donnxruntime_ENABLE_LTO=OFF
  -Donnxruntime_USE_CUDA=OFF
  -Donnxruntime_USE_DML=OFF
  -Donnxruntime_USE_WINML=OFF
  -Donnxruntime_USE_OPENMP=OFF
  -Donnxruntime_USE_NUPHAR=OFF
  -Donnxruntime_USE_MPI=OFF
  -Donnxruntime_USE_PREINSTALLED_EIGEN=ON
  "-Deigen_SOURCE_PATH=${EIGEN_INCLUDE_DIR}"
  -Donnxruntime_PREFER_SYSTEM_LIB=OFF
  -Donnxruntime_DEV_MODE=OFF)
run_checked("${WIN7_CMAKE_EXE}" ${configure_args})

set(build_args --build "${ONNXRUNTIME_BINARY_DIR}" --target onnxruntime)
if(DEFINED WIN7_JOBS AND NOT WIN7_JOBS STREQUAL "")
  list(APPEND build_args --parallel "${WIN7_JOBS}")
endif()
run_checked("${WIN7_CMAKE_EXE}" ${build_args})
run_checked("${WIN7_CMAKE_EXE}" --install "${ONNXRUNTIME_BINARY_DIR}")

file(GLOB public_headers
  "${ONNXRUNTIME_SOURCE_DIR}/include/onnxruntime/core/session/*.h")
file(COPY ${public_headers} DESTINATION "${ONNXRUNTIME_INSTALL_DIR}/include")
file(COPY "${ONNXRUNTIME_CONFIG_FILE}"
  DESTINATION "${ONNXRUNTIME_INSTALL_DIR}/lib/cmake/onnxruntime")
file(COPY
  "${ONNXRUNTIME_SOURCE_DIR}/LICENSE"
  "${ONNXRUNTIME_SOURCE_DIR}/ThirdPartyNotices.txt"
  DESTINATION "${ONNXRUNTIME_INSTALL_DIR}/share/licenses/onnxruntime")
