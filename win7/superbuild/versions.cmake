# Reproducible revisions for projects which the stock Superbuild only lists on Unix.

if (NOT WIN32)
  return()
endif()

superbuild_set_revision(dpvz
  URL "https://www.paraview.org/files/dependencies/dpvz-55b7ff26acf9286cf8617da2c0c872160546e47b.tar.gz"
  URL_MD5 5eb978b239d604d7115007c5119e898b)

superbuild_set_revision(ffmpeg
  URL "https://www.paraview.org/files/dependencies/ffmpeg-4.4.tar.xz"
  URL_HASH SHA256=06b10a183ce5371f915c6bb15b7b1fffbe046e8275099c96affc29e17645d909)

superbuild_set_revision(genericio
  URL "https://www.paraview.org/files/dependencies/genericio-master-4fddf723bca61c87f51dba1d9f215dfdd6e5b31d.tar.xz"
  URL_MD5 0d06f2105b8479e7a4e5436c5f38ae71)

superbuild_set_revision(gmsh
  URL "https://www.paraview.org/files/dependencies/gmsh-4.13.1-source.tgz"
  URL_MD5 6c2f83e6ba8165aa862ee8c6fcedee99)

superbuild_set_revision(graphviz
  URL "https://gitlab.com/graphviz/graphviz/-/archive/2.50.1/graphviz-2.50.1.tar.gz")

superbuild_set_revision(pythonqt
  URL "https://codeload.github.com/MeVisLab/pythonqt/tar.gz/39ef1f05516dc8cdc330ec00d623248e0a97a9d5"
  URL_HASH SHA256=550a025a6de8e018c284feb32c877174ff43f1944bba3265a71a260eb363ea8a)

superbuild_set_revision(adios1
  URL "https://codeload.github.com/ornladios/ADIOS/tar.gz/605bcdd50f74e41cf726b6d2ec040c524b23beb3"
  URL_HASH SHA256=b260348def72c284b1e8b090cb7afce465489b3515050eccd962746d35566f5e)

# Keep dependencies on the last coordinated generation that still builds with
# Visual Studio 2017 and targets Windows 7 SP1. The extension folder is read
# before the upstream version tables, so the first revision registered here
# wins while project recipes continue to come from upstream.

superbuild_set_revision(boost
  URL "https://www.paraview.org/files/dependencies/boost_1_83_0.tar.bz2"
  URL_MD5 406f0b870182b4eb17a23a9d8fce967d)

superbuild_set_revision(onnxruntime
  URL "https://codeload.github.com/microsoft/onnxruntime/tar.gz/refs/tags/v1.8.1"
  URL_HASH SHA256=37750bdb956b36839f3a7582c5e92c5700148e84d454fa24a68abda5e5a81367)

superbuild_set_revision(tbb
  URL "https://www.paraview.org/files/dependencies/oneTBB-2021.12.0.tar.gz"
  URL_MD5 558a40c7c3da965a5cfc3fbe0566b5ae)

superbuild_set_revision(hdf5
  URL "https://www.paraview.org/files/dependencies/hdf5-1_14_2.tar.gz"
  URL_MD5 dc95b307eb8a46335ec59e7ffa1948a4)

superbuild_set_revision(expat
  URL "https://www.paraview.org/files/dependencies/expat-2.5.0.tar.xz"
  URL_MD5 ac6677b6d1b95d209ab697ce8b688704)

superbuild_set_revision(nlohmannjson
  URL "https://www.paraview.org/files/dependencies/nlohmannjson-3.11.2.tar.gz"
  URL_MD5 e8d56bc54621037842ee9f0aeae27746)

superbuild_set_revision(netcdf
  URL "https://www.paraview.org/files/dependencies/netcdf-c-4.9.2.tar.gz"
  URL_MD5 84acd096ab4f3300c20db862eecdf7c7)

superbuild_set_revision(zstd
  URL "https://www.paraview.org/files/dependencies/zstd-1.5.5.tar.gz"
  URL_MD5 "63251602329a106220e0a5ad26ba656f")

superbuild_set_revision(lz4
  URL "https://www.paraview.org/files/dependencies/lz4-1.9.4.tar.gz"
  URL_MD5 "e9286adb64040071c5e23498bf753261")

superbuild_set_revision(blosc
  URL "https://www.paraview.org/files/dependencies/blosc-1.21.5.tar.gz"
  URL_MD5 "5097ee61dc1f25281811f5a55b91b2e4")

superbuild_set_revision(szip
  URL "https://www.paraview.org/files/dependencies/szip-2.1.1.tar.gz"
  URL_MD5 dd579cf0f26d44afd10a0ad7291fc282)

superbuild_set_revision(zfp
  URL "https://www.paraview.org/files/dependencies/zfp-1.0.0.tar.gz"
  URL_MD5 "152b09067749f0f487f62a58d6c29920")

superbuild_set_revision(cdi
  URL "https://www.paraview.org/files/dependencies/cdi-2.2.4.tar.gz"
  URL_MD5 "8441bd74d3f1a25941e27008b7b7e770")

superbuild_set_revision(eigen
  URL "https://www.paraview.org/files/dependencies/eigen-3.4.0.tar.bz2"
  URL_MD5 132dde48fe2b563211675626d29f1707)

superbuild_set_revision(gdal
  URL "https://www.paraview.org/files/dependencies/gdal-3.7.1.tar.gz"
  URL_MD5 e13a09602cefc5c91bde193a34345ef9)

superbuild_set_revision(proj
  URL "https://www.paraview.org/files/dependencies/proj-9.2.1.tar.gz"
  URL_MD5 c8e878049ef27330ac94624e1a75b0db)

superbuild_set_revision(pdal
  URL "https://www.paraview.org/files/dependencies/PDAL-2.5.6-src.tar.bz2"
  URL_MD5 728a54d18a4a47bf70dd5d45b26e2882)

superbuild_set_revision(openvdb
  URL "https://www.paraview.org/files/dependencies/openvdb-10.0.1.tar.gz"
  URL_MD5 0239ff0c912a3eac76bd6a4ae1b03522)

superbuild_set_revision(openturns
  URL "https://github.com/openturns/openturns/archive/refs/tags/v1.22.tar.gz")

superbuild_set_revision(alembic
  URL "https://www.paraview.org/files/dependencies/alembic-1.8.5.tar.gz"
  URL_MD5 fcd5b5492a005057e11b601b60ac9a49)

superbuild_set_revision(imath
  URL "https://www.paraview.org/files/dependencies/Imath-3.1.11.tar.gz"
  URL_MD5 28c0e9971a8e6720112a8037837ff8e4)

superbuild_set_revision(openusd
  URL "https://github.com/PixarAnimationStudios/OpenUSD/archive/refs/tags/v23.11.tar.gz")

superbuild_set_revision(openxrsdk
  URL "https://github.com/KhronosGroup/OpenXR-SDK/archive/refs/tags/release-1.0.34.tar.gz")

superbuild_set_revision(openxrremoting
  URL "https://www.paraview.org/files/dependencies/microsoft.holographic.remoting.openxr.2.9.2.nupkg"
  URL_MD5 e9542792dde3a6f15f4016c088ac3e5c)

superbuild_set_revision(openvr
  URL "https://www.paraview.org/files/dependencies/openvr_1.26.7_win_thin.tar.gz"
  URL_MD5 ece2641a37915329d32598abef31532c)

superbuild_set_revision(anari
  URL "https://github.com/KhronosGroup/ANARI-SDK/archive/refs/tags/v0.12.1.tar.gz")

superbuild_set_selectable_source(ospray
  SELECT 2.7.1 DEFAULT
    URL "https://www.paraview.org/files/dependencies/ospray-v2.7.1.tar.gz"
    URL_MD5 e027ca7a5119300a0c94c3f9be38b58d)

superbuild_set_selectable_source(ispc
  SELECTS_WITH ospray
  SELECT 2.7.1
    URL "https://www.paraview.org/files/dependencies/ispc-v1.16.1-windows.zip"
    URL_MD5 22d1e9fd03427b8e8a9d75ce56cfa495)

superbuild_set_selectable_source(embree
  SELECTS_WITH ospray
  SELECT 2.7.1
    URL "https://www.paraview.org/files/dependencies/embree-v3.13.1.tar.gz"
    URL_MD5 71453f1e9af48a95090112e493982898)

superbuild_set_selectable_source(openvkl
  SELECTS_WITH ospray
  SELECT 2.7.1
    URL "https://www.paraview.org/files/dependencies/openvkl-v1.0.1.tar.gz"
    URL_MD5 c6a9a222df0e7f21b49ea8081b509171)

superbuild_set_selectable_source(openimagedenoise
  SELECTS_WITH ospray
  SELECT 2.7.1
    URL "https://www.paraview.org/files/dependencies/oidn-1.4.1.src.tar.gz"
    URL_MD5 df4007b0ab93b1c41cdf223b075d01c0)

superbuild_set_selectable_source(rkcommon
  SELECTS_WITH ospray
  SELECT 2.7.1
    URL "https://www.paraview.org/files/dependencies/rkcommon-v1.7.0.tar.gz"
    URL_MD5 1bd26e5aea9b1c4873fe8b8cec9a1d28)

superbuild_set_selectable_source(adios2
  SELECT v2.10.1 DEFAULT
    URL "https://www.paraview.org/files/dependencies/adios-v2.10.1.tar.gz"
    URL_MD5 "a0e2bf53ca5aebbac55b67db6bc03b00")

superbuild_set_selectable_source(nvidiaindex
  SELECT 5.12 DEFAULT
    URL "https://www.paraview.org/files/dependencies/nvidia-index-libs-5.12.0.20231121-windows-x64.tar.bz2"
    URL_MD5 90d32ba6d5773d2d385fca6dfab266cd)

superbuild_set_revision(openpmd
  URL "https://www.paraview.org/files/dependencies/openPMD-api-0.15.2.tar.gz"
  URL_MD5 "31f85620215b9bc86b70b1ad96ba4588")

superbuild_set_revision(silo
  URL "https://www.paraview.org/files/dependencies/silo-4.11.1.tar.gz"
  URL_MD5 242ecb14ab3cdf7bf4e05e2da682644d)

superbuild_set_revision(seacas
  URL "https://www.paraview.org/files/dependencies/seacas-2023-05-30.tar.gz"
  URL_MD5 03f0eca3e201cd2fd352b80c10536669)

superbuild_set_revision(occt
  URL "https://www.paraview.org/files/dependencies/occt-7.7.2-stripped.tar.bz2"
  URL_MD5 2fcccc698daf3ded6feabec6b9e02109)

superbuild_set_revision(libxml2
  URL "https://www.paraview.org/files/dependencies/libxml2-2.11.5.tar.xz"
  URL_MD5 b2e7332289f5784087448a0717f45ac3)

superbuild_set_revision(vrpn
  URL "https://www.paraview.org/files/dependencies/vrpn_07.35.zip"
  URL_MD5 3799426bc30d099587b2decfa9fb1f45)

superbuild_set_revision(xerces
  URL "https://www.paraview.org/files/dependencies/xerces-c-3.2.4.tar.xz"
  URL_MD5 63bf3c8b5a76e180fe97afeddee1d21e)

superbuild_set_revision(zeromq
  URL "https://www.paraview.org/files/dependencies/zeromq-4.3.4.tar.gz"
  URL_MD5 "c897d4005a3f0b8276b00b7921412379")
