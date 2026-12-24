# SPDX-License-Identifier: BSD-3-Clause
# Canonical all-features profile for the Windows 7 ParaView port.

if (NOT WIN7_FULL_COMPONENTS)
  return()
endif()

if (_WIN7_FULL_FEATURES_INITIALIZED)
  return()
endif()
set(_WIN7_FULL_FEATURES_INITIALIZED TRUE CACHE INTERNAL "")

if(WIN32 AND MSVC)
  # ADIOS 1 is linked statically and its socket support uses Winsock.
  link_libraries(ws2_32)
endif()

function(win7_require_cache_bool name)
  set(${name} ON CACHE BOOL "Required by WIN7_FULL_COMPONENTS" FORCE)
endfunction()

# ParaView capabilities. NvPipe is intentionally absent: upstream withdrew
# the module and forces PARAVIEW_ENABLE_NVPIPE back to OFF.
set(_win7_capabilities
  PARAVIEW_BUILD_ALL_MODULES
  PARAVIEW_BUILD_SHARED_LIBS
  PARAVIEW_USE_MPI
  PARAVIEW_USE_CUDA
  PARAVIEW_USE_PYTHON
  PARAVIEW_USE_QT
  PARAVIEW_USE_QTHELP
  PARAVIEW_USE_QTWEBENGINE
  PARAVIEW_USE_SERIALIZATION
  PARAVIEW_USE_VISKORES
  PARAVIEW_ENABLE_WEB
  PARAVIEW_ENABLE_ANARI
  PARAVIEW_ENABLE_RAYTRACING
  PARAVIEW_ENABLE_OPENVDB
  PARAVIEW_ENABLE_NANOVDB
  PARAVIEW_ENABLE_ALEMBIC
  PARAVIEW_ENABLE_GDAL
  PARAVIEW_ENABLE_LAS
  PARAVIEW_ENABLE_OPENTURNS
  PARAVIEW_ENABLE_PDAL
  PARAVIEW_ENABLE_MOTIONFX
  PARAVIEW_ENABLE_MOMENTINVARIANTS
  PARAVIEW_ENABLE_LOOKINGGLASS
  PARAVIEW_ENABLE_VISITBRIDGE
  PARAVIEW_ENABLE_CATALYST
  PARAVIEW_ENABLE_XDMF2
  PARAVIEW_ENABLE_XDMF3
  PARAVIEW_ENABLE_ADIOS2
  PARAVIEW_ENABLE_FIDES
  PARAVIEW_ENABLE_CATALYST_FIDES
  PARAVIEW_ENABLE_FFMPEG
  PARAVIEW_ENABLE_OCCT
  PARAVIEW_ENABLE_IFC
  PARAVIEW_ENABLE_COSMOTOOLS
  PARAVIEW_ENABLE_CGNS_READER
  PARAVIEW_ENABLE_CGNS_WRITER
  PARAVIEW_ENABLE_EXAMPLES
  PARAVIEW_BUILD_TRANSLATIONS
  PARAVIEW_INSTALL_DEVELOPMENT_FILES
  PARAVIEW_RELOCATABLE_INSTALL
  PARAVIEW_PLUGINS_DEFAULT)
foreach (_option IN LISTS _win7_capabilities)
  win7_require_cache_bool("${_option}")
endforeach()

# Enable every bundled plugin, including plugins which are not built by the
# stock Windows CI profile. The dependency installer provisions their SDKs and
# libraries before ParaView is configured.
set(_win7_plugins
  AbortTesting
  AcceleratedAlgorithms
  AdiosReaderPixie
  AdiosReaderStaging
  AnalyzeNIfTIReaderWriter
  ArrowGlyph
  BagPlotViewsAndFilters
  BivariateRepresentations
  CAVEInteraction
  CDIReader
  CFSReader
  ContourLabelPlugin
  Datamine
  DigitalRockPhysics
  DPvtkReader
  DigitalSignalProcessing
  E57PDALReader
  EmbossingRepresentations
  EnSightGoldCombinedReader
  EULATestPlugin
  ExplicitStructuredGrid
  FlipBookPlugin
  GenericIOReader
  GeodesicMeasurement
  GeographicalMap
  GmshIO
  GmshReader
  GMVReader
  HyperTreeGridADR
  InSituExodus
  LagrangianParticleTracker
  LegacyExodusReader
  LegacyExodusWriter
  LegacyGhostCellsGenerator
  LookingGlass
  Moments
  MooseXfemClip
  NetCDFTimeAnnotationPlugin
  NodeEditor
  NonOrthogonalSource
  ONNXPlugin
  PacMan
  PanoramicProjectionView
  ParametricSurfaces
  ParFlow
  Prism
  pvblot
  pvNVIDIAIndeX
  PythonQtPlugin
  SaveStateAndScreenshot
  SLACTools
  SpaceMouseInteractor
  StereoCursorView
  StreamingParticles
  StreamLinesRepresentation
  ThickenLayeredCells
  TranslationsTesting
  VDFReaderPlugin
  VTKmFilters
  XArrayCFReader
  XRInterface
  zSpace)
foreach (_plugin IN LISTS _win7_plugins)
  win7_require_cache_bool("PARAVIEW_PLUGIN_ENABLE_${_plugin}")
endforeach()

# Plugin sub-features which otherwise remain disabled.
win7_require_cache_bool(NodeEditor_ENABLE_AUTOLAYOUT)
win7_require_cache_bool(PARAVIEW_XRInterface_OpenXR_Support)
win7_require_cache_bool(PARAVIEW_XRInterface_OpenVR_Support)
win7_require_cache_bool(PARAVIEW_XRInterface_OpenXRRemoting_Support)
win7_require_cache_bool(PARAVIEW_XRInterface_Imago_Support)

# Fetch and build every VTK remote module used by the full ParaView profile.
win7_require_cache_bool(VTK_ENABLE_REMOTE_MODULES)
set(VTK_MODULE_ENABLE_VTK_FiltersONNX YES CACHE STRING "" FORCE)

foreach (_module IN ITEMS
    MomentInvariants
    ParallelMomentInvariants
    RenderingLookingGlass
    DICOM)
  set("VTK_MODULE_ENABLE_VTK_${_module}" YES CACHE STRING "" FORCE)
endforeach()

set(PARAVIEW_ENABLE_NONESSENTIAL ON CACHE BOOL "" FORCE)
