[CmdletBinding()]
param(
    [string]$SourceDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,
    [string]$BuildDir,
    [string]$DependenciesDir,
    [string]$QtDir = $env:PV_WIN7_QT_DIR,
    [string]$PythonRoot = $env:PV_WIN7_PYTHON_ROOT,
    [string]$MpiRoot = $env:PV_WIN7_MPI_ROOT,
    [string]$CudaRoot = $(if ($env:PV_WIN7_CUDA_ROOT) { $env:PV_WIN7_CUDA_ROOT } else { $env:CUDA_PATH }),
    [string]$CMakeExe,
    [string]$NinjaExe,
    [string]$GitExe,
    [string]$GitBashExe,
    [string]$MakeExe,
    [string]$NmakeExe,
    [string]$SuperbuildUrl = 'https://gitlab.kitware.com/paraview/paraview-superbuild.git',
    [string]$SuperbuildRef = 'master',
    [int]$Jobs = [Environment]::ProcessorCount,
    [switch]$Clean,
    [switch]$SkipSuperbuildUpdate,
    [switch]$ConfigureOnly
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-FullPath {
    param([string]$Path)
    return [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
}

function Assert-WorkspaceChild {
    param([string]$Path, [string]$Description)
    $full = Get-FullPath $Path
    if (-not $full.StartsWith($SourceDir + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "$Description must be inside the source workspace ($SourceDir): $full"
    }
    return $full
}

function Remove-GeneratedDirectory {
    param([string]$Path)
    $full = Assert-WorkspaceChild -Path $Path -Description 'Generated dependency directory'
    if (Test-Path -LiteralPath $full) {
        Remove-Item -LiteralPath $full -Recurse -Force
    }
}

function Resolve-Tool {
    param([string]$Requested, [string]$Name, [string]$DefaultRelative)
    $candidate = $Requested
    if ([string]::IsNullOrWhiteSpace($candidate)) {
        $command = Get-Command $Name -ErrorAction SilentlyContinue
        if ($command) {
            $candidate = $command.Source
        }
    }
    if ([string]::IsNullOrWhiteSpace($candidate) -and $DefaultRelative) {
        $candidate = Join-Path $SourceDir $DefaultRelative
    }
    if ([string]::IsNullOrWhiteSpace($candidate) -or
        -not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw "$Name was not found. Activate the VS2017 x64 environment and pass its path if necessary."
    }
    return (Resolve-Path -LiteralPath $candidate).Path
}

$SourceDir = (Resolve-Path -LiteralPath $SourceDir).Path
if ([string]::IsNullOrWhiteSpace($BuildDir)) {
    $BuildDir = Join-Path $SourceDir 'build-win7-x64'
}
if ([string]::IsNullOrWhiteSpace($DependenciesDir)) {
    $DependenciesDir = Join-Path $BuildDir 'dependencies'
}
$BuildDir = Assert-WorkspaceChild -Path $BuildDir -Description 'BuildDir'
$DependenciesDir = Assert-WorkspaceChild -Path $DependenciesDir -Description 'DependenciesDir'

if (-not $env:VCToolsVersion -or $env:VCToolsVersion -notmatch '^14\.1[0-9]\.') {
    throw "The VS2017 v141 x64 environment must be active (VCToolsVersion=$env:VCToolsVersion)."
}
if ($env:Platform -ne 'x64') {
    throw "The active Visual Studio environment is not x64 (Platform=$env:Platform)."
}
foreach ($required in @('QtDir', 'PythonRoot', 'MpiRoot')) {
    $value = Get-Variable -Name $required -ValueOnly
    if ([string]::IsNullOrWhiteSpace($value) -or
        -not (Test-Path -LiteralPath $value -PathType Container)) {
        throw "$required is required for the Windows 7 all-components dependency build: $value"
    }
}

$CMakeExe = Resolve-Tool -Requested $CMakeExe -Name 'cmake.exe'
$NinjaExe = Resolve-Tool -Requested $NinjaExe -Name 'ninja.exe'
$GitExe = Resolve-Tool -Requested $GitExe -Name 'git.exe'
$NmakeExe = Resolve-Tool -Requested $NmakeExe -Name 'nmake.exe'
if (-not [string]::IsNullOrWhiteSpace($GitBashExe)) {
    $GitBashExe = Resolve-Tool -Requested $GitBashExe -Name 'bash.exe'
}
else {
    $gitRoot = Split-Path -Parent (Split-Path -Parent $GitExe)
    foreach ($candidate in @(
        (Join-Path $gitRoot 'bin\bash.exe'),
        (Join-Path $gitRoot 'usr\bin\bash.exe'),
        'C:\Program Files\Git\bin\bash.exe')) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $GitBashExe = (Resolve-Path -LiteralPath $candidate).Path
            break
        }
    }
    if (-not $GitBashExe) {
        throw "Git Bash is required by the FFmpeg configure step. Pass -GitBashExe."
    }
}
if (-not [string]::IsNullOrWhiteSpace($MakeExe)) {
    $MakeExe = Resolve-Tool -Requested $MakeExe -Name 'make.exe'
}
else {
    foreach ($candidate in @(
        (Join-Path (Split-Path -Parent (Split-Path -Parent $GitBashExe)) 'usr\bin\make.exe'),
        'C:\Program Files\Git\usr\bin\make.exe')) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $MakeExe = (Resolve-Path -LiteralPath $candidate).Path
            break
        }
    }
    if (-not $MakeExe) {
        throw "GNU make is required by the FFmpeg build. Install it in Git for Windows or pass -MakeExe."
    }
}

$qtDir = (Resolve-Path -LiteralPath $QtDir).Path
$pythonRoot = (Resolve-Path -LiteralPath $PythonRoot).Path
$mpiRoot = (Resolve-Path -LiteralPath $MpiRoot).Path
if ([string]::IsNullOrWhiteSpace($CudaRoot) -or
    -not (Test-Path -LiteralPath (Join-Path $CudaRoot 'bin\nvcc.exe') -PathType Leaf)) {
    throw "The all-components profile enables CUDA and raytracing. Set CUDA_PATH or pass -CudaRoot to a Windows 7-compatible CUDA Toolkit."
}
$cudaRoot = (Resolve-Path -LiteralPath $CudaRoot).Path
$nvccVersion = (& (Join-Path $cudaRoot 'bin\nvcc.exe') --version 2>&1 | Out-String)
if ($LASTEXITCODE -ne 0 -or $nvccVersion -notmatch 'release\s+(?<major>\d+)\.(?<minor>\d+)') {
    throw "Unable to determine the CUDA Toolkit version under $cudaRoot"
}
$cudaMajor = [int]$Matches['major']
$cudaMinor = [int]$Matches['minor']
if ($cudaMajor -gt 11 -or ($cudaMajor -eq 11 -and $cudaMinor -gt 4)) {
    throw "CUDA $($Matches['major']).$($Matches['minor']) is newer than the last CUDA release supporting Windows 7 (11.4)."
}

$depsBuild = Assert-WorkspaceChild -Path (Join-Path $DependenciesDir 'build') -Description 'dependency build directory'
$depsInstall = Assert-WorkspaceChild -Path (Join-Path $DependenciesDir 'install') -Description 'dependency install directory'
$superbuildSource = Assert-WorkspaceChild -Path (Join-Path $DependenciesDir 'paraview-superbuild') -Description 'Superbuild checkout'
$superbuildExtension = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot 'superbuild')).Path

if ($Clean) {
    foreach ($path in @($depsBuild, $depsInstall, $superbuildSource)) {
        Remove-GeneratedDirectory -Path $path
    }
}
New-Item -ItemType Directory -Path $DependenciesDir -Force | Out-Null

if (-not (Test-Path -LiteralPath (Join-Path $superbuildSource '.git') -PathType Container)) {
    if (Test-Path -LiteralPath $superbuildSource) {
        Remove-GeneratedDirectory -Path $superbuildSource
    }
    Write-Host "Cloning ParaView Superbuild ($SuperbuildRef)..."
    & $GitExe clone --depth 1 --branch $SuperbuildRef --recurse-submodules --shallow-submodules $SuperbuildUrl $superbuildSource
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to clone the ParaView Superbuild."
    }
}
elseif (-not $SkipSuperbuildUpdate) {
    & $GitExe -C $superbuildSource fetch --depth 1 origin $SuperbuildRef
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to fetch ParaView Superbuild updates."
    }
    & $GitExe -C $superbuildSource reset --hard FETCH_HEAD
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to update the ParaView Superbuild checkout."
    }
    & $GitExe -C $superbuildSource submodule update --init --recursive --depth 1
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to update Superbuild submodules."
    }
}

$gitBashDir = Split-Path -Parent $GitBashExe
$makeDir = Split-Path -Parent $MakeExe
$env:PATH = "$gitBashDir;$makeDir;$env:PATH"
# ADIOS1's CMake bridge reads these build selections from the environment.
$env:BUILD_FORTRAN = 'OFF'
$env:BUILD_WRITE = 'ON'
$env:BUILD_TESTS = 'OFF'
$env:BUILD_EXAMPLES = 'OFF'
$env:adios_timers = 'OFF'
$env:research_transports = 'OFF'
$superbuildCommit = (& $GitExe -C $superbuildSource rev-parse HEAD).Trim()

$projects = @(
    'adios1', 'adios2', 'alembic', 'anari', 'blosc', 'blosc2', 'cdi',
    'conduit', 'dpvz', 'eigen', 'exodus', 'ffmpeg', 'gdal', 'genericio',
    'gmsh', 'graphviz', 'ifcopenshell', 'libxslt', 'lookingglass', 'lz4',
    'netcdf', 'nlohmannjson', 'nvidiaoptix', 'nvidiaindex', 'occt', 'onnxruntime',
    'openimagedenoise', 'openpmd', 'openturns', 'openusd', 'openvdb',
    'openvr', 'openxrremoting', 'openxrsdk', 'ospray', 'ospraymaterials',
    'ospraymodulempi', 'pdal', 'pythonqt', 'seacas', 'silo', 'szip',
    'tbb', 'threedxwaresdk', 'viskores', 'visrtx', 'vrpn', 'xdmf3', 'xerces',
    'zeromq', 'zfp', 'zspace', 'zstd'
)

if (-not (Test-Path -LiteralPath $depsInstall)) {
    New-Item -ItemType Directory -Path $depsInstall -Force | Out-Null
}
$msmpiHeader = Get-ChildItem -LiteralPath $mpiRoot -Recurse -File -Filter 'mpi.h' | Select-Object -First 1
if (-not $msmpiHeader) {
    throw "MS-MPI mpi.h was not found under $mpiRoot"
}
$msmpiInclude = $msmpiHeader.DirectoryName
$msmpiLib = Get-ChildItem -LiteralPath $mpiRoot -Recurse -File -Filter 'msmpi.lib' |
    Where-Object { $_.FullName -match '[\\/]x64[\\/]' } | Select-Object -First 1
if (-not $msmpiLib) {
    throw "MS-MPI x64 msmpi.lib was not found under $mpiRoot"
}
$env:MSMPI_INC = $msmpiInclude
$env:MSMPI_LIB64 = $msmpiLib.FullName

$prefixPath = "$depsInstall;$qtDir;$pythonRoot"
$configureArgs = @(
    '-S', $superbuildSource,
    '-B', $depsBuild,
    '-G', 'Ninja',
    "-DCMAKE_MAKE_PROGRAM=$($NinjaExe -replace '\\','/')",
    '-DCMAKE_BUILD_TYPE=Release',
    "-DCMAKE_TOOLCHAIN_FILE=$($PSScriptRoot -replace '\\','/')/cmake/Windows7Toolchain.cmake",
    "-DCMAKE_PROJECT_INCLUDE=$($PSScriptRoot -replace '\\','/')/cmake/Windows7Project.cmake",
    "-DCMAKE_INSTALL_PREFIX=$($depsInstall -replace '\\','/')",
    "-DCMAKE_PREFIX_PATH=$($prefixPath -replace '\\','/')",
    "-DCMAKE_CXX_STANDARD=17",
    "-DSUPERBUILD_ADDITIONAL_FOLDERS=$($superbuildExtension -replace '\\','/')",
    "-DSUPERBUILD_PROJECT_PARALLELISM=$Jobs",
    "-Dwin7_git_bash=$($GitBashExe -replace '\\','/')",
    "-Dwin7_make_exe=$($MakeExe -replace '\\','/')",
    "-Dwin7_nmake_exe=$($NmakeExe -replace '\\','/')",
    "-Dwin7_git_exe=$($GitExe -replace '\\','/')",
    "-Dwin7_python_executable=$($pythonRoot -replace '\\','/')/python.exe",
    "-Dwin7_qt_root=$($qtDir -replace '\\','/')",
    "-Dwin7_python_root=$($pythonRoot -replace '\\','/')",
    "-Dwin7_python_version=3.8",
    '-DBUILD_SHARED_LIBS=ON',
    '-DBUILD_TESTING=OFF',
    '-DGENERATE_SPDX=OFF',
    '-DUSE_NONFREE_COMPONENTS=ON',
    '-DENABLE_paraview=OFF',
    '-DENABLE_catalyst=OFF',
    '-DENABLE_paraviewsdk=OFF',
    '-DENABLE_qt5=ON',
    '-DENABLE_qt6=OFF',
    '-DENABLE_uv=OFF',
    '-DUSE_SYSTEM_qt5=ON',
    '-Dqt5_ENABLE_MULTIMEDIA=ON',
    '-Dqt5_ENABLE_WEBENGINE=ON',
    "-DQt5_DIR=$($qtDir -replace '\\','/')/lib/cmake/Qt5",
    '-DENABLE_python3=ON',
    '-DUSE_SYSTEM_python3=ON',
    '-Dpython3_FIND_LIBRARIES=ON',
    "-DPython3_ROOT_DIR=$($pythonRoot -replace '\\','/')",
    "-DPython3_EXECUTABLE=$($pythonRoot -replace '\\','/')/python.exe",
    '-DENABLE_mpi=ON',
    '-DUSE_SYSTEM_mpi=ON',
    "-DMSMPI_INC=$($msmpiInclude -replace '\\','/')",
    "-DMSMPI_LIB64=$($msmpiLib.FullName -replace '\\','/')",
    '-DENABLE_cuda=ON',
    '-DUSE_SYSTEM_cuda=ON',
    "-DCUDAToolkit_ROOT=$($cudaRoot -replace '\\','/')"
)

foreach ($project in $projects) {
    $configureArgs += "-DENABLE_${project}=ON"
}

Write-Host "Configuring Windows 7 all-components dependencies..."
& $CMakeExe @configureArgs
if ($LASTEXITCODE -ne 0) {
    throw "ParaView Superbuild dependency configuration failed."
}
if (-not $ConfigureOnly) {
    Write-Host "Building Windows 7 dependency set with $Jobs job(s)..."
    & $CMakeExe --build $depsBuild --parallel $Jobs
    if ($LASTEXITCODE -ne 0) {
        throw "The Windows 7 all-components dependency build failed."
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $depsInstall 'lib'))) {
    if (-not $ConfigureOnly) {
        throw "Dependency installation did not create $depsInstall\lib."
    }
}

$manifest = [ordered]@{
    generated_utc = [DateTime]::UtcNow.ToString('o')
    superbuild_url = $SuperbuildUrl
    superbuild_ref = $SuperbuildRef
    superbuild_commit = $superbuildCommit
    install_dir = $depsInstall
    toolset = $env:VCToolsVersion
    cuda = "$cudaMajor.$cudaMinor"
    projects = $projects
    configure_only = [bool]$ConfigureOnly
}
$manifest | ConvertTo-Json -Depth 5 |
    Set-Content -LiteralPath (Join-Path $DependenciesDir 'dependencies-manifest.json') -Encoding UTF8
