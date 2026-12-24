# ParaView Windows 7 x64 全功能移植与打包

本目录把当前 ParaView `master` 构建成可在 Windows 7 SP1 x64 上运行的单文件安装包。兼容层主要集中在 `win7/` 和 `.github/workflows/`：构建工具链、全组件依赖 Superbuild、运行时部署、PE 兼容性检查、NSIS 安装器和上游同步都不侵入 ParaView 的主要业务模块。对已经无法直接编译或链接的上游代码只保留少量定点补丁（VTK 的 Win10 DPI API 与 ONNX Runtime 1.8 API、CosmoTools 选项/POSIX include、ADIOS 1 的 MSVC 适配），以便持续合并上游更新。

## 1. 兼容基线

| 项目 | 固定版本 | 原因 |
| --- | --- | --- |
| 编译器 | Visual Studio 2017 15.9，`v141` x64 | 当前 ParaView 最低要求为 C++17 / MSVC 19.10；v141 是仍以 Windows 7 为目标的最新 MSVC 工具集之一 |
| CMake | 3.15+，推荐 3.21+ | 支持 CMP0091、Ninja、外部工具链和 Superbuild |
| Qt | 5.15.2 `msvc2017_64` | Qt 6 和新版 MSVC 运行库不再支持 Windows 7 |
| Python | 3.8.10 x64（含 `Include`、`libs`） | CPython 3.8 是最后一个正式支持 Windows 7 的 Python 系列 |
| MPI | Microsoft MPI 10.x SDK + Runtime | 提供并行渲染、`pvserver` 和 `mpi4py` |
| CUDA | CUDA Toolkit 11.4 或更早 | 11.4 是最后支持 Windows 7 的 CUDA 系列；脚本会拒绝 11.5+ |
| Vapor 2 SDK | VAPOR 2.x，含 `vaporinternal\common.h`、`vdf.lib`、`common.lib` | `VDFReaderPlugin` 绑定已下线的旧 VDF API；NCAR 已不提供可验证的正式下载，需由构建机自行导入合法 SDK |
| 安装器 | NSIS 3.08+ | 生成支持 Unicode 的单文件安装程序 |
| 依赖构建 | ParaView Superbuild + `win7/superbuild` 扩展 | 自动构建 53 个组件所需依赖，并固定仍兼容 Win7/VS2017 的版本线 |

构建机可以是 Windows 10/11 x64，产物显式以 Windows 7 SP1 x64 为目标。目标机的显卡/加速器驱动（例如 NVIDIA 驱动提供的 `nvcuda.dll`）属于设备和驱动层，不可能随应用安装器打包；应用侧共享库、CUDA runtime、编译器运行库、Qt、Python、MPI 和第三方库会随安装包带入。

## 2. 准备构建机

### Visual Studio 2017

安装 Visual Studio 2017 15.9（Professional、Enterprise 或 Build Tools），勾选：

- “使用 C++ 的桌面开发”；
- MSVC v141 x64/x86 生成工具；
- Windows 10 SDK 10.0.19041.0。脚本只接受 10.0.14393.0 到 10.0.19041.0 的 UCRT，不会误选引入 Win8+ API Set 的 26100 版 UCRT；
- Ninja，以及 CMake 3.15+（推荐 3.21+）。

`Build-Win7.ps1` 通过 `vswhere` 只查找 15.x，载入 x64 `vcvarsall` 环境，并再次校验 `VCToolsVersion` 属于 `14.1x`、CMake 报告的 `MSVC_VERSION` 在 19.10–19.16，防止误用 v142/v143 编译。

### Qt 5.15.2

安装 Qt 5.15.2 的 `msvc2017_64` 套件，并包含：

- Qt Base、Qt SVG、Qt Declarative、Qt Tools、Qt Translations；
- Qt Multimedia、Qt WebChannel、Qt WebSockets；
- Qt WebEngine 与 Qt WebEngine Widgets。

目录中需要存在 `bin\qmake.exe`、`bin\windeployqt.exe`、`lib\cmake\Qt5\Qt5Config.cmake`。全组件模式要求 Qt WebEngine 和 Qt Multimedia。

### CUDA 11.4 与依赖构建工具

安装最后一个支持 Windows 7 的 CUDA Toolkit 11.4，并设置 `CUDA_PATH` 或仓库/环境变量 `PV_WIN7_CUDA_ROOT`。依赖构建还要求：

- Git for Windows（含 `bash.exe` 与 `usr\bin\make.exe`）；
- Visual Studio 2017 的 `nmake.exe` 与 x64 C/C++ 环境；
- 首次在线下载依赖，或准备可复用的 `DependenciesDir`。

首次全量构建会克隆官方 ParaView Superbuild，叠加 `win7/superbuild`，并构建/安装 53 个项目。`win7/superbuild/versions.cmake` 固定仍兼容 Win7/VS2017 且满足当前 VTK 版本要求的组合，例如 OpenVDB 10.0.1、OpenTURNS 1.22、OpenCASCADE 7.7.2、Gmsh 4.13.1、FFmpeg 4.4、OSPRAY 2.7.1/Embree 3.13.1/OIDN 1.4.1、OpenXR 1.0.34、ANARI 0.12.1、ONNX Runtime 1.8.1、ADIOS2 2.10.1、VisRTX 0.1.6、NVIDIA IndeX 5.12、VRPN 07.35、ZeroMQ 4.3.4 等。ADIOS 1.13.1 原来不支持 MSVC，相关兼容头、CMake、安装名和源码修复以独立 patch 放在 `win7/superbuild/projects/patches/`；VTK 的 Win7 DPI 与 ONNX Runtime 1.8 补丁放在 `win7/patches/`，每次构建都会以“已应用则跳过、否则正向应用”的方式处理。

### uv 0.1.39

ParaView 6.2 的 `pvpython -m paraview.envs` 会查找 `uv.exe`。新版 uv 已不再支持 Windows 7，因此构建脚本固定使用官方 uv 0.1.39（PE 子系统/OS 版本为 6.0），并校验两个 SHA-256：

```text
zip: a44eb417b0c1e1c7cffd7349b8019d684f6200d0b5cfaef7dc322e8312bb254c
exe: 279f4c7ba9fc8076cace96ab8d3596b22ed4dcbe1a4d2e2c303d3ac3ed1f7e9e
```

缓存压缩包时可用 `-UvExe` 或 `PV_WIN7_UV_EXE`。脚本只在 stage 中修正 `paraview/envs.py` 的 `run --active` 和 Windows venv 的 `Scripts` 路径，不改上游源文件。uv 的 Apache-2.0/MIT 许可证随包安装到 `share\licenses\uv`。

### Python 3.8.10 x64

使用官方 Python 3.8.10 x64，保留 `python.exe`、`Include\Python.h`、`libs\python38.lib` 与 `Lib\site-packages`。`-InstallPythonDeps` 会按以下清单安装固定包：

- `win7\requirements-win7.txt`：numpy、matplotlib、pandas、cftime、aiohttp、wslink、setuptools、pywin32；
- `win7\requirements-mpi-win7.txt`：mpi4py 3.1.5。

### Microsoft MPI

安装 MS-MPI SDK 与 Runtime：

- `-MpiRoot`：包含 `Include\mpi.h` 和 `Lib\x64\msmpi.lib` 的 SDK 根目录；
- `-MpiRuntimeDir`：包含 `msmpi.dll`、`mpiexec.exe` 的 Runtime 目录。

运行时复制到安装目录 `bin`，目标机无需预装 MS-MPI。全组件模式要求 MPI；仅降级构建可加 `-WithoutFullComponents -WithoutMpi`。

### NSIS

安装 NSIS 3.08+，确保 `makensis.exe` 在 `PATH` 或常用安装目录，也可用 `-NsisExe` 指定。脚本会执行版本探测。

## 3. 一条命令构建

```powershell
$env:PV_WIN7_QT_DIR = 'C:\Qt\5.15.2\msvc2017_64'
$env:PV_WIN7_PYTHON_ROOT = 'C:\Python38'
$env:PV_WIN7_MPI_ROOT = 'C:\Program Files (x86)\Microsoft SDKs\MPI'
$env:PV_WIN7_MPI_RUNTIME_DIR = 'C:\Program Files\Microsoft MPI\Bin'
$env:PV_WIN7_CUDA_ROOT = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v11.4'
$env:PV_WIN7_VAPOR_ROOT = 'C:\SDK\VAPOR-2.6'

.\win7\Build-Win7.ps1 -Clean -UpdateSubmodules -InstallPythonDeps
```

也可全部显式传参：

```powershell
.\win7\Build-Win7.ps1 `
  -QtDir C:\Qt\5.15.2\msvc2017_64 `
  -PythonRoot C:\Python38 `
  -MpiRoot 'C:\Program Files (x86)\Microsoft SDKs\MPI' `
  -MpiRuntimeDir 'C:\Program Files\Microsoft MPI\Bin' `
  -CudaRoot 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v11.4' `
  -VaporRoot C:\SDK\VAPOR-2.6 `
  -Clean -UpdateSubmodules -InstallPythonDeps
```

构建流程：

1. 发现 VS2017、载入 x64 v141 环境并校验版本。
2. 校验 Qt 5.15.2、Python 3.8 x64、MS-MPI、CUDA <= 11.4、Vapor 2 SDK、CMake、Ninja、Git Bash、GNU make 和 NSIS。
3. 用 `win7/superbuild` 扩展和固定版本构建 53 个依赖项目到 `build-win7-x64\dependencies\install`。
4. 用外部工具链配置 ParaView：C++17、`_WIN32_WINNT=0x0601`、`/SUBSYSTEM:*,6.01`、动态 CRT、共享库、平行构建。
5. 强制启用 `full-components.json` 中 42 个功能开关、62 个内置插件、4 个远程 VTK 模块和 FiltersONNX，构建并安装完整功能集。
6. 合并依赖安装树与 ParaView 安装树，保留 ParaView 文件和依赖的开发/运行文件；剔除不能用于 Windows 的 ADIOS Bash helper。
7. 用 `windeployqt` 部署 Qt DLL、平台/图像/样式插件与 WebEngine 资源；复制 Python 完整运行环境、MS-MPI、固定 uv、依赖目录中的共享库、CUDA runtime/NVVM，以及 app-local VC141/UCRT。
8. 递归解析所有 EXE/DLL/PYD 的普通导入与延迟导入并补齐非系统依赖；任何无法解析的 DLL 都会失败。
9. 运行全组件检查与严格 PE 检查：校验 62 个插件 DLL/注册表、5 个关键 VTK 模块、依赖清单、x64 架构、子系统/OS 版本 <= 6.1、禁用 DLL 与禁用 Win8+ API。
10. 生成单文件 NSIS 安装程序、SHA-256、构建清单及全部 JSON 报告。

常用参数：

- `-Clean`：清理本次构建目录，并从源代码和依赖重新开始；
- `-UpdateSubmodules`：初始化和更新 VTK、VisItBridge、IceT、QtTesting 等子模块；
- `-SkipDependencyBuild`：复用 `DependenciesDir\install` 中已构建且版本一致的依赖；
- `-Jobs N`：限制并行任务数；
- `-SkipConfigure` / `-SkipBuild` / `-SkipInstaller` / `-SkipRuntimeCheck`：调试单阶段；
- `-WithoutFullComponents`：明确退出全组件 profile，改为旧式精简功能面；
- `-WithoutMpi`、`-WithoutWebEngine`：只能与 `-WithoutFullComponents` 联用；全组件 profile 会拒绝缺少 MPI/WebEngine 的配置。

## 4. 输出

默认工作目录是 `build-win7-x64`，产物在：

```text
build-win7-x64/artifacts/
  ParaView-<version>-Win7-x64.exe
  ParaView-<version>-Win7-x64.exe.sha256
  build-manifest.json
  dependencies-manifest.json
  full-features-check.json
  runtime-deploy.json
  runtime-check.json
  stage/
```

安装程序行为：

- `RequestExecutionLevel user`，不申请管理员权限；
- 默认安装到 `%LOCALAPPDATA%\Programs\ParaView`，也可改到当前用户可写目录；
- 快捷方式、卸载信息和版本信息写入当前用户范围（`HKCU`、用户开始菜单/桌面）；
- VC141、UCRT/API Set、Qt、Python、MPI 和第三方 DLL 均放在应用目录，不调用系统级 VC Redistributable 安装程序；
- UCRT 固定选取 Windows 10 SDK 10.0.19041.0（或 14393+）中的 app-local 文件，避免 Windows 11 SDK 引入新 API；
- 不复制 Microsoft 的 `vccorlib140.dll`（WinRT/Win8+ 组件）；
- 卸载只删除安装目录和当前用户快捷方式/注册表项，不删除 `%APPDATA%\ParaView` 中的设置、宏和插件；
- 覆盖升级会先静默运行旧版本卸载器，再安装新版本。

## 5. 兼容性验证

可以单独复核一个 stage：

```powershell
.\win7\Check-Runtime.ps1 `
  -Root .\build-win7-x64\artifacts\stage `
  -RequireQt -RequirePython -RequireMpi -RequireFullComponents `
  -ReportPath .\build-win7-x64\artifacts\runtime-check.json
```

检查项目包括：

- 所有 PE 的架构（stage 只允许 x64，安装器允许 x86）；
- Subsystem Version 与 OS Version 不高于 6.1；
- 所有非 Win7 系统 DLL 的普通/延迟导入都存在 app-local 副本；
- 不存在 `dcomp.dll`、`xinput1_4.dll`、WinRT API Set 等 Win8+ DLL；
- 不静态/延迟导入 `GetSystemTimePreciseAsFileTime`、`GetDpiForWindow`、`WaitOnAddress` 等 Win8+ API；
- 关键布局包含 Qt 平台插件、Python 包、`uv.exe`、MPI 运行时和 app-local UCRT/VC 运行库；
- 全组件模式校验版本化插件目录中的 `paraview.plugins.xml` 与 62 个插件 DLL，以及 CUDA runtime。

`Deploy-Runtime.ps1` 和 `Check-Runtime.ps1` 共用 `win7/tools/PeInspector.cs`，同时读取普通导入表与 delay-load 导入表。上游日后引入新的 Win8+ API 时，PE 检查会直接失败，而不会产出表面可运行但无法在 Win7 加载的安装包。

## 6. 上游更新管道

仓库包含两个 GitHub Actions 工作流：

- `.github/workflows/sync-paraview.yml`
  - 每日从官方 `https://gitlab.kitware.com/paraview/paraview.git` 获取 `master`；
  - 将上游 `master` 合并到本仓库 `master`，保留 `win7/`、工作流和最小源码兼容补丁；
  - 有更新时推送，并派发 Windows 7 构建。
- `.github/workflows/build-win7.yml`
  - 在 `self-hosted, windows, x64, paraview-win7` 构建机上运行 `Build-Win7.ps1 -Clean -InstallPythonDeps`；
  - 上传安装器、SHA-256、依赖清单、全功能检查、部署/兼容性报告和构建清单；
  - 手动触发并勾选 `publish_release` 时可创建 GitHub Release。

自托管构建机需要配置以下仓库变量（Settings → Secrets and variables → Actions → Variables）：

| 变量 | 示例 |
| --- | --- |
| `PV_WIN7_QT_DIR` | `C:\Qt\5.15.2\msvc2017_64` |
| `PV_WIN7_PYTHON_ROOT` | `C:\Python38` |
| `PV_WIN7_MPI_ROOT` | `C:\Program Files (x86)\Microsoft SDKs\MPI` |
| `PV_WIN7_MPI_RUNTIME_DIR` | `C:\Program Files\Microsoft MPI\Bin` |
| `PV_WIN7_CUDA_ROOT` | `C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v11.4` |
| `PV_WIN7_VAPOR_ROOT` | `C:\SDK\VAPOR-2.6`（全组件模式的 `VDFReaderPlugin` 必需） |
| `PV_WIN7_NSIS` | `C:\Program Files (x86)\NSIS\makensis.exe` |
| `PV_WIN7_UV_EXE`（可选） | `C:\cache\uv-0.1.39.exe`；留空时自动下载并校验 |

## 7. 全功能范围

默认构建使用 `WIN7_FULL_COMPONENTS=ON`，并通过 `win7/full-components.json` 做构建后硬性校验：

- **42 个功能开关**：MPI、CUDA、Python、Qt/QtHelp/QtWebEngine、Web、Serialization、Viskores、ANARI、带光线追踪的 OSPRAY/VisRTX、OpenVDB/NanoVDB、Alembic、GDAL、LAS/PDAL、OpenTURNS、MotionFX、MomentInvariants、LookingGlass、VisItBridge、Catalyst、XDMF2/3、ADIOS2、Fides、Catalyst-Fides、FFmpeg、OpenCASCADE/IFC、CosmoTools、CGNS、Examples、Translations、开发文件和可重定位安装。
- **62 个内置插件**：包含默认插件、CAVE/VRPN、CDI、DigitalSignalProcessing、DPvtk、E57/PDAL、Gmsh、GenericIO、LookingGlass、PythonQtPlugin、SpaceMouse、VDF、AdiosReaderPixie/Staging、CAVEInteraction、zSpace、XRInterface、pvNVIDIAIndeX、ParFlow、TemporalParallelism、NetCDFTimeAnnotation 等。
- **4 个远程 VTK 模块**：MomentInvariants、ParallelMomentInvariants、RenderingLookingGlass、DICOM。
- **ONNX 推理链**：VTK FiltersONNX 与 ONNXPlugin；ONNX Runtime 1.8.1 用 VS2017/Win7 工具链从源码构建，VTK API 适配补丁保存在 `win7/patches/vtk-0001-windows7-dpi-and-onnx-runtime-1.8.patch`，由构建脚本幂等应用到 VTK 子模块。
- **53 个依赖项目**：ADIOS1/2、OpenVDB、OpenTURNS、OpenCASCADE、PDAL/GDAL/PROJ 相关链、FFmpeg、Gmsh、Graphviz、GenericIO、DPvz、PythonQt、OSPRAY/Embree/OpenVKL/OIDN/rkcommon、OpenXR/OpenVR、ANARI、ONNX Runtime 1.8.1 源码构建、VisRTX、NVIDIA IndeX、VRPN、3DxWare、zSpace、ZeroMQ 等。
- **共享库与运行时**：ParaView、VTK、插件、Qt、Python、MPI、CUDA runtime/NVVM、第三方 DLL、VC141 与 UCRT 都按 app-local 方式部署。

`PARAVIEW_ENABLE_NVPIPE` 是唯一不启用的历史名字：当前上游已撤回对应模块并强制把它改回 OFF，当前 ParaView 源码中已没有可构建的 NvPipe 功能。除目标机自身的显卡/加速器驱动外，本仓库不再静默省略当前上游存在的组件；任何缺失都会让 `Check-FullFeatures.ps1` 或 `Check-Runtime.ps1` 失败。需要快速调试时，可显式传 `-WithoutFullComponents` 构建精简版，但该产物不会冒充全组件包。
