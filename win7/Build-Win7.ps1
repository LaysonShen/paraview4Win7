[CmdletBinding()]
param(
    [string]$SourceDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,
    [string]$BuildDir,
    [string]$InstallDir,
    [string]$StageDir,
    [string]$ArtifactDir,

    [string]$QtDir = $env:PV_WIN7_QT_DIR,
    [string]$PythonRoot = $env:PV_WIN7_PYTHON_ROOT,
    [string]$MpiRoot = $env:PV_WIN7_MPI_ROOT,
    [string]$MpiRuntimeDir = $env:PV_WIN7_MPI_RUNTIME_DIR,
    [string]$NsisExe = $env:PV_WIN7_NSIS,
    [string]$CMakeExe,
    [string]$VsWherePath,
    [string]$CrtDir,
    [string]$UcrtDir,
    [string]$UvExe = $env:PV_WIN7_UV_EXE,
    [string]$CudaRoot = $(if ($env:PV_WIN7_CUDA_ROOT) { $env:PV_WIN7_CUDA_ROOT } else { $env:CUDA_PATH }),
    [string]$DependenciesDir,
    [string]$VaporRoot = $env:PV_WIN7_VAPOR_ROOT,

    [int]$Jobs = [Environment]::ProcessorCount,
    [switch]$WithoutFullComponents,
    [switch]$WithoutMpi,
    [switch]$WithoutWebEngine,
    [switch]$InstallPythonDeps,
    [switch]$UpdateSubmodules,
    [switch]$Clean,
    [switch]$SkipConfigure,
    [switch]$SkipBuild,
    [switch]$SkipDependencyBuild,
    [switch]$SkipInstaller,
    [switch]$SkipRuntimeCheck
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
    throw "Source directory does not exist: $SourceDir"
}
$SourceDir = (Resolve-Path -LiteralPath $SourceDir).Path

if ([string]::IsNullOrWhiteSpace($BuildDir)) {
    $BuildDir = Join-Path $SourceDir 'build-win7-x64'
}
if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $InstallDir = Join-Path $BuildDir 'install'
}
if ([string]::IsNullOrWhiteSpace($ArtifactDir)) {
    $ArtifactDir = Join-Path $BuildDir 'artifacts'
}
if ([string]::IsNullOrWhiteSpace($StageDir)) {
    $StageDir = Join-Path $ArtifactDir 'stage'
}

function Get-FullPath {
    param([string]$Path)
    return [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
}

$SourceDir = Get-FullPath $SourceDir
$BuildDir = Get-FullPath $BuildDir
$InstallDir = Get-FullPath $InstallDir
$ArtifactDir = Get-FullPath $ArtifactDir
$StageDir = Get-FullPath $StageDir

function Assert-WorkspaceChild {
    param([string]$Path, [string]$Description)

    $full = Get-FullPath $Path
    $prefix = $SourceDir + '\'
    if (-not $full.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "$Description must be inside the source workspace ($SourceDir): $full"
    }
    return $full
}

$BuildDir = Assert-WorkspaceChild -Path $BuildDir -Description 'BuildDir'
$InstallDir = Assert-WorkspaceChild -Path $InstallDir -Description 'InstallDir'
$ArtifactDir = Assert-WorkspaceChild -Path $ArtifactDir -Description 'ArtifactDir'
$StageDir = Assert-WorkspaceChild -Path $StageDir -Description 'StageDir'

function Remove-GeneratedDirectory {
    param([string]$Path)

    $full = Assert-WorkspaceChild -Path $Path -Description 'Generated directory'
    if ($full -eq $SourceDir) {
        throw "Refusing to remove the source workspace: $full"
    }
    if (Test-Path -LiteralPath $full) {
        Remove-Item -LiteralPath $full -Recurse -Force
    }
}

function Import-Vs2017Environment {
    param([string]$VsWhere)

    $vsWhereCandidate = $null
    if ([string]::IsNullOrWhiteSpace($VsWhere)) {
        if (${env:ProgramFiles(x86)}) {
            $vsWhereCandidate = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        }
        if ([string]::IsNullOrWhiteSpace($VsWhere) -and
            -not [string]::IsNullOrWhiteSpace($vsWhereCandidate) -and
            (Test-Path -LiteralPath $vsWhereCandidate -PathType Leaf)) {
            $VsWhere = $vsWhereCandidate
        }
        if ([string]::IsNullOrWhiteSpace($VsWhere)) {
            $command = Get-Command vswhere.exe -ErrorAction SilentlyContinue
            if ($command) {
                $VsWhere = $command.Source
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($VsWhere) -or
        -not (Test-Path -LiteralPath $VsWhere -PathType Leaf)) {
        throw "vswhere.exe was not found. Install Visual Studio 2017 with the C++ x64 toolset."
    }

    $vsPath = & $VsWhere -version '[15.0,16.0)' -products * `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
        -latest -property installationPath
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($vsPath)) {
        throw "Visual Studio 2017 with the C++ x64 toolset was not found."
    }
    $vsPath = ($vsPath | Select-Object -First 1).Trim()
    $vcvarsall = Join-Path $vsPath 'VC\Auxiliary\Build\vcvarsall.bat'
    if (-not (Test-Path -LiteralPath $vcvarsall -PathType Leaf)) {
        throw "VS2017 vcvarsall.bat was not found: $vcvarsall"
    }

    $commandLine = "`"$vcvarsall`" x64 >nul && set"
    $environmentLines = & cmd.exe /d /s /c $commandLine
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to initialize the VS2017 x64 environment: $vcvarsall"
    }

    foreach ($line in $environmentLines) {
        $separator = $line.IndexOf('=')
        if ($separator -le 0) {
            continue
        }
        $name = $line.Substring(0, $separator)
        $value = $line.Substring($separator + 1)
        Set-Item -Path "Env:$name" -Value $value
    }

    if (-not $env:VCToolsVersion -or $env:VCToolsVersion -notmatch '^14\.1[0-9]\.') {
        throw "VS2017 v141 is required, but the active VCToolsVersion is '$env:VCToolsVersion'."
    }
    if ($env:Platform -ne 'x64') {
        throw "The VS2017 environment is not x64 (Platform=$env:Platform)."
    }

    $cmakeCandidates = @()
    if ($CMakeExe) {
        $cmakeCandidates += $CMakeExe
    }
    $cmakeCommand = Get-Command cmake.exe -ErrorAction SilentlyContinue
    if ($cmakeCommand) {
        $cmakeCandidates += $cmakeCommand.Source
    }
    $cmakeCandidates += Join-Path $vsPath 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'

    $resolvedCMake = $null
    foreach ($candidate in $cmakeCandidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            $resolvedCMake = (Resolve-Path -LiteralPath $candidate).Path
            break
        }
    }
    if (-not $resolvedCMake) {
        throw "CMake 3.15 or newer was not found. Pass -CMakeExe."
    }
    $cmakeVersionLine = (& $resolvedCMake --version | Select-Object -First 1)
    if ($LASTEXITCODE -ne 0 -or $cmakeVersionLine -notmatch 'version\s+(?<version>\d+\.\d+\.\d+)') {
        throw "Unable to determine CMake version: $resolvedCMake"
    }
    $cmakeVersion = [version]$Matches['version']
    if ($cmakeVersion -lt [version]'3.15.0') {
        throw "CMake 3.15 or newer is required, but $resolvedCMake is $cmakeVersion."
    }

    $ninjaCandidates = @()
    $ninjaCommand = Get-Command ninja.exe -ErrorAction SilentlyContinue
    if ($ninjaCommand) {
        $ninjaCandidates += $ninjaCommand.Source
    }
    $ninjaCandidates += Join-Path (Split-Path -Parent $resolvedCMake) 'ninja.exe'
    $resolvedNinja = $null
    foreach ($candidate in $ninjaCandidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            $resolvedNinja = (Resolve-Path -LiteralPath $candidate).Path
            break
        }
    }
    if (-not $resolvedNinja) {
        throw "ninja.exe was not found. Install Ninja or pass VS2017 with its CMake component."
    }

    $env:PATH = "$(Split-Path -Parent $resolvedCMake);$(Split-Path -Parent $resolvedNinja);$env:PATH"
    return [pscustomobject]@{
        VisualStudio = $vsPath
        CMake = $resolvedCMake
        Ninja = $resolvedNinja
        Toolset = $env:VCToolsVersion
    }
}

function Find-CrtRedist {
    param([string]$VisualStudio)

    if ($CrtDir) {
        if (-not (Test-Path -LiteralPath $CrtDir -PathType Container)) {
            throw "CRT runtime directory does not exist: $CrtDir"
        }
        return (Resolve-Path -LiteralPath $CrtDir).Path
    }

    $root = Join-Path $VisualStudio 'VC\Redist\MSVC'
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        throw "VS2017 VC redistributable directory was not found: $root"
    }
    $candidates = Get-ChildItem -LiteralPath $root -Directory |
        ForEach-Object {
            $path = Join-Path $_.FullName 'x64\Microsoft.VC141.CRT'
            if ((Test-Path -LiteralPath (Join-Path $path 'vcruntime140.dll')) -and
                (Test-Path -LiteralPath (Join-Path $path 'msvcp140.dll'))) {
                $path
            }
        } |
        Sort-Object -Descending
    if (-not $candidates) {
        throw "The VS2017 x64 Microsoft.VC141.CRT redistributable was not found under $root."
    }
    return @($candidates)[0]
}

function Find-UcrtRedist {
    if ($UcrtDir) {
        if (-not (Test-Path -LiteralPath $UcrtDir -PathType Container)) {
            throw "UCRT runtime directory does not exist: $UcrtDir"
        }
        return (Resolve-Path -LiteralPath $UcrtDir).Path
    }

    $roots = @()
    if (${env:ProgramFiles(x86)}) {
        $roots += Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Redist'
    }
    $candidates = @()
    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) {
            continue
        }
        $candidates += Get-ChildItem -LiteralPath $root -Directory |
            Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.0$' } |
            ForEach-Object {
                [pscustomobject]@{
                    Version = [version]$_.Name
                    Path = Join-Path $_.FullName 'ucrt\DLLs\x64'
                }
            } |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.Path 'ucrtbase.dll') -PathType Leaf }
    }

    # Windows 10 SDK 10.0.19041.0 is the last UCRT redistributable released
    # while Windows 7 was still an officially serviced target. Newer SDK
    # redistributables may use APIs and subsystems unavailable on Windows 7.
    $compatible = @($candidates |
        Where-Object { $_.Version -ge [version]'10.0.14393.0' -and $_.Version -le [version]'10.0.19041.0' } |
        Sort-Object Version -Descending)
    if ($compatible.Count -eq 0) {
        $found = ($candidates | ForEach-Object { $_.Version.ToString() } | Sort-Object -Unique) -join ', '
        throw @"
No Windows 7-compatible app-local UCRT was found (supported SDK versions are
10.0.14393.0 through 10.0.19041.0). Found: $found.
Install Windows SDK 10.0.19041.0 or pass -UcrtDir with a vetted app-local UCRT.
"@
    }
    return $compatible[0].Path
}

function Test-QtInstallation {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "Qt 5.15.2 was not supplied. Set PV_WIN7_QT_DIR or pass -QtDir."
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "Qt directory does not exist: $Path"
    }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    foreach ($relative in @(
        'bin\Qt5Core.dll',
        'bin\qmake.exe',
        'bin\windeployqt.exe',
        'lib\cmake\Qt5\Qt5Config.cmake'
    )) {
        if (-not (Test-Path -LiteralPath (Join-Path $resolved $relative) -PathType Leaf)) {
            throw "Qt 5.15.2 msvc2017_64 installation is incomplete; missing $relative under $resolved"
        }
    }

    $qtVersion = (& (Join-Path $resolved 'bin\qmake.exe') -query QT_VERSION).Trim()
    if ($LASTEXITCODE -ne 0 -or $qtVersion -ne '5.15.2') {
        throw "Qt 5.15.2 is required for Windows 7, but qmake reported '$qtVersion'."
    }

    if (-not $WithoutWebEngine -and
        -not (Test-Path -LiteralPath (Join-Path $resolved 'lib\cmake\Qt5WebEngineWidgets'))) {
        throw @"
Qt WebEngine development files were not found under $resolved.
Install the Qt 5.15.2 WebEngine component for full functionality, or pass
-WithoutWebEngine to create a reduced build.
"@
    }

    $env:QTDIR = $resolved
    $env:Qt5_DIR = Join-Path $resolved 'lib\cmake\Qt5'
    $env:PATH = "$(Join-Path $resolved 'bin');$env:PATH"
    return $resolved
}

function Invoke-PythonChecked {
    param(
        [string]$Python,
        [string]$Code,
        [string]$Description
    )

    $output = & $Python -c $Code 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "$Description failed: $($output -join [Environment]::NewLine)"
    }
    return $output
}

function Test-PythonInstallation {
    param(
        [string]$Path,
        [bool]$MpiEnabled,
        [bool]$InstallPackages
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "Python 3.8 was not supplied. Set PV_WIN7_PYTHON_ROOT or pass -PythonRoot."
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "Python directory does not exist: $Path"
    }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $python = Join-Path $resolved 'python.exe'
    foreach ($relative in @('python.exe', 'Include\Python.h', 'libs\python38.lib')) {
        if (-not (Test-Path -LiteralPath (Join-Path $resolved $relative) -PathType Leaf)) {
            throw "Python 3.8 development files are incomplete; missing $relative under $resolved"
        }
    }

    $versionLine = & Invoke-PythonChecked -Python $python `
        -Code 'import platform,struct,sys; print(platform.python_version()); print(struct.calcsize("P")*8)' `
        -Description 'Python version probe'
    $lines = @($versionLine | ForEach-Object { "$_".Trim() })
    $version = $lines | Where-Object { $_ -match '^3\.8\.' } | Select-Object -First 1
    if (-not $version) {
        throw "Python 3.8 is required, but $python reported '$($lines -join ', ')'."
    }
    if (@($lines | Where-Object { $_ -eq '64' }).Count -eq 0) {
        throw "The selected Python is not 64-bit: $python"
    }

    if ($InstallPackages) {
        Write-Host "Installing pinned Windows 7 Python requirements into $python"
        & $python -m pip install --disable-pip-version-check -r (Join-Path $scriptDir 'requirements-win7.txt')
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to install win7/requirements-win7.txt"
        }
        if ($MpiEnabled) {
            & $python -m pip install --disable-pip-version-check -r (Join-Path $scriptDir 'requirements-mpi-win7.txt')
            if ($LASTEXITCODE -ne 0) {
                throw "Failed to install win7/requirements-mpi-win7.txt"
            }
        }
    }

    $modules = @('numpy', 'matplotlib', 'pandas', 'cftime', 'aiohttp', 'win32api', 'wslink', 'setuptools')
    if ($MpiEnabled) {
        $modules += 'mpi4py'
    }
    foreach ($module in $modules) {
        $moduleCode = "import importlib.util,sys; sys.exit(0 if importlib.util.find_spec('$module') else 1)"
        & Invoke-PythonChecked -Python $python -Code $moduleCode `
            -Description "Python module check for '$module'" | Out-Null
    }

    $env:PYTHON38_ROOT = $resolved
    $env:PATH = "$resolved;$resolved\Scripts;$resolved\DLLs;$env:PATH"
    return $resolved
}

function Test-MpiInstallation {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "MS-MPI was not supplied. Set PV_WIN7_MPI_ROOT, pass -MpiRoot, or use -WithoutMpi."
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "MS-MPI SDK directory does not exist: $Path"
    }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $include = Join-Path $resolved 'Include'
    $library = Join-Path $resolved 'Lib\x64\msmpi.lib'
    if (-not (Test-Path -LiteralPath (Join-Path $include 'mpi.h')) -or
        -not (Test-Path -LiteralPath $library)) {
        throw "MS-MPI SDK is incomplete under $resolved (expected Include\mpi.h and Lib\x64\msmpi.lib)."
    }

    $runtime = $MpiRuntimeDir
    if ([string]::IsNullOrWhiteSpace($runtime) -and $env:MSMPI_BIN) {
        $runtime = $env:MSMPI_BIN
    }
    if ([string]::IsNullOrWhiteSpace($runtime)) {
        foreach ($candidate in @(
            (Join-Path $resolved 'bin'),
            (Join-Path $resolved 'Bin'),
            (Join-Path $resolved 'Redist\x64')
        )) {
            if (Test-Path -LiteralPath $candidate -PathType Container) {
                $runtime = $candidate
                break
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($runtime) -or
        -not (Test-Path -LiteralPath (Join-Path $runtime 'msmpi.dll') -PathType Leaf)) {
        throw @"
The MS-MPI runtime directory could not be located.
Pass -MpiRuntimeDir with the folder containing msmpi.dll and mpiexec.exe.
"@
    }
    $runtime = (Resolve-Path -LiteralPath $runtime).Path
    if (-not (Test-Path -LiteralPath (Join-Path $runtime 'mpiexec.exe') -PathType Leaf)) {
        throw "MS-MPI runtime is incomplete; mpiexec.exe was not found in $runtime"
    }

    $env:MSMPI_INC = $include
    $env:MSMPI_LIB64 = Split-Path -Parent $library
    $env:MSMPI_BIN = $runtime
    $env:PATH = "$runtime;$env:PATH"
    return [pscustomobject]@{
        Sdk = $resolved
        Runtime = $runtime
    }
}

function Get-Win7UvExecutable {
    param(
        [string]$Requested,
        [string]$BuildDirectory,
        [string]$DestinationDirectory
    )

    $expectedHash = 'a44eb417b0c1e1c7cffd7349b8019d684f6200d0b5cfaef7dc322e8312bb254c'
    $expectedExeHash = '279f4c7ba9fc8076cace96ab8d3596b22ed4dcbe1a4d2e2c303d3ac3ed1f7e9e'
    $source = $null
    if (-not [string]::IsNullOrWhiteSpace($Requested)) {
        if (-not (Test-Path -LiteralPath $Requested -PathType Leaf)) {
            throw "The supplied uv executable does not exist: $Requested"
        }
        $source = (Resolve-Path -LiteralPath $Requested).Path
        $sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($sourceHash -ne $expectedExeHash) {
            throw "Supplied uv.exe SHA-256 mismatch: expected $expectedExeHash, got $sourceHash"
        }
    }
    else {
        $downloadDirectory = Join-Path $BuildDirectory 'downloads'
        if (-not (Test-Path -LiteralPath $downloadDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $downloadDirectory -Force | Out-Null
        }
        $archive = Join-Path $downloadDirectory 'uv-0.1.39-x86_64-pc-windows-msvc.zip'
        $archiveValid = (Test-Path -LiteralPath $archive -PathType Leaf) -and
            ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -eq $expectedHash)
        if (-not $archiveValid) {
            $url = 'https://github.com/astral-sh/uv/releases/download/0.1.39/uv-x86_64-pc-windows-msvc.zip'
            $partial = "$archive.partial"
            if (Test-Path -LiteralPath $partial) {
                Remove-Item -LiteralPath $partial -Force
            }
            Write-Host "Downloading Windows 7-compatible uv 0.1.39..."
            try {
                [Net.ServicePointManager]::SecurityProtocol =
                    [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            }
            catch {
                # Newer runtime environments may already enforce TLS 1.2+.
            }
            Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $partial
            $downloadedHash = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($downloadedHash -ne $expectedHash) {
                throw "uv archive SHA-256 mismatch: expected $expectedHash, got $downloadedHash"
            }
            Move-Item -LiteralPath $partial -Destination $archive -Force
        }

        $extractDirectory = Join-Path $BuildDirectory 'uv-0.1.39'
        $candidate = Join-Path $extractDirectory 'uv.exe'
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            if (Test-Path -LiteralPath $extractDirectory) {
                Remove-Item -LiteralPath $extractDirectory -Recurse -Force
            }
            Expand-Archive -LiteralPath $archive -DestinationPath $extractDirectory
        }
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            throw "uv.exe was not found after extracting $archive"
        }
        $candidateHash = (Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($candidateHash -ne $expectedExeHash) {
            throw "Extracted uv.exe SHA-256 mismatch: expected $expectedExeHash, got $candidateHash"
        }
        $source = $candidate
    }

    if (-not (Test-Path -LiteralPath $DestinationDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $DestinationDirectory -Force | Out-Null
    }
    $destination = Join-Path $DestinationDirectory 'uv.exe'
    Copy-Item -LiteralPath $source -Destination $destination -Force
    return $destination
}

function Patch-ParaViewEnvironmentCli {
    param([string]$Stage)

    $envsPath = Join-Path $Stage 'bin\Lib\site-packages\paraview\envs.py'
    if (-not (Test-Path -LiteralPath $envsPath -PathType Leaf)) {
        throw "Installed paraview.envs module was not found: $envsPath"
    }
    $content = [System.IO.File]::ReadAllText($envsPath)
    $changed = $false

    # uv 0.1.39 automatically uses VIRTUAL_ENV; --active was added in newer uv.
    $oldCall = '[str(UV_EXEC), "run", "--active", str(dst_dep.resolve())]'
    $newCall = '[str(UV_EXEC), "run", str(dst_dep.resolve())]'
    if ($content.Contains($oldCall)) {
        $content = $content.Replace($oldCall, $newCall)
        $changed = $true
    }
    elseif ($content.Contains('"--active"')) {
        throw "paraview/envs.py changed its uv run invocation; review the Windows 7 uv 0.1.39 compatibility patch."
    }

    # CPython/uv venvs use Scripts on Windows, not the POSIX bin directory.
    $oldBinDir = 'bin_dir = str(venv_base / "bin")'
    $newBinDir = 'bin_dir = str(venv_base / ("Scripts" if sys.platform == "win32" else "bin"))'
    if ($content.Contains($oldBinDir)) {
        $content = $content.Replace($oldBinDir, $newBinDir)
        $changed = $true
    }
    $oldPython = 'python_exec = venv_base / "bin" / EXEC_PYTHON'
    $newPython = 'python_exec = venv_base / ("Scripts" if sys.platform == "win32" else "bin") / EXEC_PYTHON'
    if ($content.Contains($oldPython)) {
        $content = $content.Replace($oldPython, $newPython)
        $changed = $true
    }

    if ($changed) {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($envsPath, $content, $utf8NoBom)
    }
}
function Copy-Win7ThirdPartyLicenses {
    param([string]$Stage)

    $source = Join-Path $scriptDir 'licenses\uv'
    $destination = Join-Path $Stage 'share\licenses\uv'
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    foreach ($name in @('LICENSE-APACHE', 'LICENSE-MIT')) {
        $license = Join-Path $source $name
        if (-not (Test-Path -LiteralPath $license -PathType Leaf)) {
            throw "Bundled third-party license is missing: $license"
        }
        Copy-Item -LiteralPath $license -Destination (Join-Path $destination $name) -Force
    }
}
function Test-StagedUv {
    param([string]$Stage)

    $uv = Join-Path $Stage 'bin\uv.exe'
    $versionOutput = (& $uv --version 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $versionOutput -notmatch '^uv 0\.1\.39\b') {
        throw "The staged uv executable is not the pinned Windows 7 build: $versionOutput"
    }
}

function Find-Nsis {
    param([string]$Requested)

    $candidates = @()
    if ($Requested) {
        $candidates += $Requested
    }
    $command = Get-Command makensis.exe -ErrorAction SilentlyContinue
    if ($command) {
        $candidates += $command.Source
    }
    $candidates += 'C:\Program Files (x86)\NSIS\makensis.exe'
    $candidates += 'C:\Program Files\NSIS\makensis.exe'
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            $resolved = (Resolve-Path -LiteralPath $candidate).Path
            $versionOutput = (& $resolved /VERSION 2>&1 | Out-String).Trim()
            if ($LASTEXITCODE -ne 0 -or $versionOutput -notmatch '(?<version>\d+\.\d+)') {
                throw "Unable to determine NSIS version: $resolved ($versionOutput)"
            }
            $nsisVersion = [version]$Matches['version']
            if ($nsisVersion -lt [version]'3.08') {
                throw "NSIS 3.08 or newer is required, but $resolved is $nsisVersion."
            }
            return $resolved
        }
    }
    throw "NSIS (makensis.exe) was not found. Install NSIS 3.08+ or pass -NsisExe."
}

function Apply-Win7SourcePatches {
    param([string]$Root)

    $patchDirectory = Join-Path $scriptDir 'patches'
    if (-not (Test-Path -LiteralPath $patchDirectory -PathType Container)) {
        return
    }
    foreach ($patch in Get-ChildItem -LiteralPath $patchDirectory -File -Filter 'vtk-*.patch' | Sort-Object Name) {
        $target = Join-Path $Root 'VTK'
        $safeTarget = $target -replace '\\','/'
        & git -c "safe.directory=$safeTarget" -C $target apply --reverse --check --whitespace=nowarn $patch.FullName 2>$null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "VTK patch already applied: $($patch.Name)"
            continue
        }
        & git -c "safe.directory=$safeTarget" -C $target apply --check --whitespace=nowarn $patch.FullName 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "VTK patch cannot be applied cleanly: $($patch.FullName)"
        }
        & git -c "safe.directory=$safeTarget" -C $target apply --whitespace=nowarn $patch.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to apply VTK patch: $($patch.FullName)"
        }
        Write-Host "Applied VTK patch: $($patch.Name)"
    }
}
$vsEnv = Import-Vs2017Environment -VsWhere $VsWherePath
$cmake = $vsEnv.CMake

Apply-Win7SourcePatches -Root $SourceDir

if (-not (Test-Path -LiteralPath (Join-Path $SourceDir 'VTK\CMakeLists.txt') -PathType Leaf)) {
    if ($UpdateSubmodules) {
        & git -C $SourceDir submodule update --init --recursive
        if ($LASTEXITCODE -ne 0) {
            throw "git submodule update failed."
        }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $SourceDir 'VTK\CMakeLists.txt') -PathType Leaf)) {
        throw "ParaView submodules are missing. Run: git -C `"$SourceDir`" submodule update --init --recursive"
    }
}

$QtDir = Test-QtInstallation -Path $QtDir
$mpiEnabled = -not $WithoutMpi
$mpiPaths = $null
if ($mpiEnabled) {
    $mpiPaths = Test-MpiInstallation -Path $MpiRoot
}
$PythonRoot = Test-PythonInstallation -Path $PythonRoot -MpiEnabled $mpiEnabled `
    -InstallPackages:$InstallPythonDeps

$CrtDir = Find-CrtRedist -VisualStudio $vsEnv.VisualStudio
$UcrtDir = Find-UcrtRedist
$webEngineEnabled = -not $WithoutWebEngine
$fullComponents = -not $WithoutFullComponents
if ($fullComponents -and (-not $mpiEnabled -or -not $webEngineEnabled)) {
    throw "The all-components profile requires MPI and Qt WebEngine; omit -WithoutMpi/-WithoutWebEngine or pass -WithoutFullComponents for a reduced build."
}
if ($fullComponents -and
    ([string]::IsNullOrWhiteSpace($CudaRoot) -or
     -not (Test-Path -LiteralPath (Join-Path $CudaRoot 'bin\nvcc.exe') -PathType Leaf))) {
    throw "The all-components profile enables CUDA and raytracing. Set CUDA_PATH or pass -CudaRoot (CUDA 11.4 or older for Windows 7)."
}
if ($fullComponents) {
    if ([string]::IsNullOrWhiteSpace($VaporRoot) -or
        -not (Test-Path -LiteralPath (Join-Path $VaporRoot 'include\vaporinternal\common.h') -PathType Leaf) -or
        -not (Test-Path -LiteralPath (Join-Path $VaporRoot 'lib') -PathType Container)) {
        throw "The all-components profile includes VDFReaderPlugin, which requires the legacy NCAR Vapor 2.x SDK (include\vaporinternal\common.h and lib\vdf.lib/lib\common.lib). Set PV_WIN7_VAPOR_ROOT or pass -VaporRoot; NCAR no longer publishes a verified Vapor 2 source download."
    }
    $VaporRoot = (Resolve-Path -LiteralPath $VaporRoot).Path
    $vdfLibrary = Get-ChildItem -LiteralPath (Join-Path $VaporRoot 'lib') -Recurse -File -Filter 'vdf.lib' | Select-Object -First 1
    $commonLibrary = Get-ChildItem -LiteralPath (Join-Path $VaporRoot 'lib') -Recurse -File -Filter 'common.lib' | Select-Object -First 1
    if (-not $vdfLibrary -or -not $commonLibrary) {
        throw "The Vapor 2 SDK under $VaporRoot does not contain both vdf.lib and common.lib."
    }
    $vaporIncludeDir = Join-Path $VaporRoot 'include'
    $vaporVdfLib = $vdfLibrary.FullName
    $vaporCommonLib = $commonLibrary.FullName
}

if ($Clean) {
    foreach ($path in @($BuildDir, $InstallDir, $ArtifactDir)) {
        if ((Get-FullPath $path).StartsWith($SourceDir + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
            Remove-GeneratedDirectory -Path $path
        }
        elseif (Test-Path -LiteralPath $path) {
            throw "Refusing to clean a path outside the source workspace: $path"
        }
    }
}

$dependenciesInstall = $null
if ($fullComponents) {
    if ([string]::IsNullOrWhiteSpace($DependenciesDir)) {
        $DependenciesDir = Join-Path $BuildDir 'dependencies'
    }
    $DependenciesDir = Assert-WorkspaceChild -Path $DependenciesDir -Description 'DependenciesDir'
    $dependenciesInstall = Join-Path $DependenciesDir 'install'
    if ($SkipDependencyBuild) {
        if (-not (Test-Path -LiteralPath (Join-Path $dependenciesInstall 'lib') -PathType Container)) {
            throw "The all-components profile was told to reuse dependencies, but $dependenciesInstall is not installed."
        }
    }
    else {
        $dependencyArgs = @{
            SourceDir = $SourceDir
            BuildDir = $BuildDir
            DependenciesDir = $DependenciesDir
            QtDir = $QtDir
            PythonRoot = $PythonRoot
            MpiRoot = $mpiPaths.Sdk
            CudaRoot = $CudaRoot
            CMakeExe = $cmake
            NinjaExe = $vsEnv.Ninja
            Jobs = $Jobs
        }
        if ($Clean) {
            $dependencyArgs.Clean = $true
        }
        & (Join-Path $scriptDir 'Install-Win7Dependencies.ps1') @dependencyArgs
    }
}

Remove-GeneratedDirectory -Path $StageDir
New-Item -ItemType Directory -Path $StageDir, $ArtifactDir -Force | Out-Null

if (-not $SkipConfigure) {
    $prefixPath = $(if ($dependenciesInstall) { "$dependenciesInstall;$VaporRoot;$QtDir;$PythonRoot" } else { "$QtDir;$PythonRoot" })
    $configureArgs = @(
        '-S', $SourceDir,
        '-B', $BuildDir,
        '-G', 'Ninja',
        '--no-warn-unused-cli',
        '-DCMAKE_BUILD_TYPE=Release',
        "-DCMAKE_TOOLCHAIN_FILE=$($scriptDir -replace '\\','/')/cmake/Windows7Toolchain.cmake",
        "-DCMAKE_PROJECT_INCLUDE=$($scriptDir -replace '\\','/')/cmake/Windows7Project.cmake",
        "-DCMAKE_INSTALL_PREFIX=$($InstallDir -replace '\\','/')",
        "-DCMAKE_PREFIX_PATH=$($prefixPath -replace '\\','/')",
        "-DQt5_DIR=$($QtDir -replace '\\','/')/lib/cmake/Qt5",
        '-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreadedDLL',
        "-DPython3_ROOT_DIR=$($PythonRoot -replace '\\','/')",
        "-DPython3_EXECUTABLE=$($PythonRoot -replace '\\','/')/python.exe",
        "-DPython3_INCLUDE_DIR=$($PythonRoot -replace '\\','/')/include",
        "-DPython3_LIBRARY=$($PythonRoot -replace '\\','/')/libs/python38.lib",
        '-DPython3_FIND_STRATEGY=LOCATION',
        '-DPython3_FIND_REGISTRY=NEVER',
        '-DPARAVIEW_PYTHON_SITE_PACKAGES_SUFFIX=bin/Lib/site-packages',
        '-DPARAVIEW_BUILD_EDITION=CANONICAL',
        '-DPARAVIEW_BUILD_ALL_MODULES=ON',
        '-DBUILD_SHARED_LIBS=ON',
        '-DPARAVIEW_BUILD_SHARED_LIBS=ON',
        '-DPARAVIEW_USE_QT=ON',
        '-DPARAVIEW_QT_VERSION=5',
        '-DPARAVIEW_USE_QTHELP=ON',
        "-DPARAVIEW_USE_QTWEBENGINE=$(if ($webEngineEnabled) { 'ON' } else { 'OFF' })",
        '-DPARAVIEW_USE_PYTHON=ON',
        '-DPARAVIEW_ENABLE_WEB=ON',
        "-DPARAVIEW_USE_MPI=$(if ($mpiEnabled) { 'ON' } else { 'OFF' })",
        '-DPARAVIEW_PLUGINS_DEFAULT=ON',
        '-DPARAVIEW_ENABLE_EXAMPLES=ON',
        '-DPARAVIEW_BUILD_TESTING=OFF',
        '-DPARAVIEW_BUILD_TRANSLATIONS=ON',
        '-DPARAVIEW_INSTALL_DEVELOPMENT_FILES=ON',
        '-DPARAVIEW_BUILD_LEGACY_REMOVE=OFF',
        '-DPARAVIEW_ENABLE_CATALYST=ON',
        '-DPARAVIEW_USE_VISKORES=ON',
        '-DPARAVIEW_USE_SERIALIZATION=ON',
        '-DPARAVIEW_RELOCATABLE_INSTALL=ON',
        '-DVTK_USE_LARGE_DATA=ON',
        "-DWIN7_FULL_COMPONENTS=$(if ($fullComponents) { 'ON' } else { 'OFF' })",
        "-DCUDAToolkit_ROOT=$(if ($fullComponents) { $CudaRoot -replace '\\','/' } else { '' })",
        '-DPARAVIEW_PLUGIN_ENABLE_pvNVIDIAIndeX=ON',
        '-DPARAVIEW_PLUGIN_ENABLE_zSpace=ON',
        '-DPARAVIEW_PLUGIN_ENABLE_XRInterface=ON',
        '-DPARAVIEW_PLUGIN_ENABLE_ParFlow=ON',
        '-DPARAVIEW_PLUGIN_ENABLE_TemporalParallelismScriptGenerator=ON',
        '-DPARAVIEW_PLUGIN_ENABLE_NetCDFTimeAnnotationPlugin=ON',
        '-DVTK_SMP_IMPLEMENTATION_TYPE=STDThread',
        '-DCMAKE_VERBOSE_MAKEFILE=OFF'
    )
    if ($dependenciesInstall) {
        $configureArgs += "-DCMAKE_LIBRARY_PATH=$($dependenciesInstall -replace '\\','/')/lib"
        $configureArgs += "-DCMAKE_INCLUDE_PATH=$($dependenciesInstall -replace '\\','/')/include"
    }
    if ($fullComponents) {
        $configureArgs += "-DVapor_INCLUDE_DIR=$($vaporIncludeDir -replace '\\','/')"
        $configureArgs += "-DVapor_VDF_LIBRARY=$($vaporVdfLib -replace '\\','/')"
        $configureArgs += "-DVapor_COMMON_LIBRARY=$($vaporCommonLib -replace '\\','/')"
    }
    Write-Host "Configuring ParaView for Windows 7 x64..."
    & $cmake @configureArgs
    if ($LASTEXITCODE -ne 0) {
        throw "CMake configure failed."
    }
}

if (-not $SkipBuild) {
    Write-Host "Building ParaView with $Jobs job(s)..."
    & $cmake --build $BuildDir --target install --parallel $Jobs
    if ($LASTEXITCODE -ne 0) {
        throw "CMake build/install failed."
    }
} elseif (-not $SkipConfigure) {
    Write-Host "Installing the already configured build..."
    & $cmake --install $BuildDir
    if ($LASTEXITCODE -ne 0) {
        throw "CMake install failed."
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $InstallDir 'bin\paraview.exe') -PathType Leaf)) {
    throw "The install tree does not contain bin\paraview.exe: $InstallDir"
}

Remove-GeneratedDirectory -Path $StageDir
New-Item -ItemType Directory -Path $StageDir -Force | Out-Null
if ($dependenciesInstall) {
    Get-ChildItem -LiteralPath $dependenciesInstall -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $StageDir -Recurse -Force
    }
    # ADIOS 1 installs a Bash-only helper whose flags contain build-machine paths.
    # It is not part of the runtime and must not ship in the Windows installer.
    foreach ($obsolete in @(
        (Join-Path $StageDir 'bin\adios_config'),
        (Join-Path $StageDir 'etc\adios_config.flags'))) {
        if (Test-Path -LiteralPath $obsolete -PathType Leaf) {
            Remove-Item -LiteralPath $obsolete -Force
        }
    }
}
Get-ChildItem -LiteralPath $InstallDir -Force | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $StageDir -Recurse -Force
}

$stageParsedBin = Join-Path $StageDir 'bin'
$null = Get-Win7UvExecutable -Requested $UvExe -BuildDirectory $BuildDir `
    -DestinationDirectory $stageParsedBin
Copy-Win7ThirdPartyLicenses -Stage $StageDir
Patch-ParaViewEnvironmentCli -Stage $StageDir

$runtimeReport = Join-Path $ArtifactDir 'runtime-deploy.json'
$deployArgs = @{
    StageDir = $StageDir
    QtDir = $QtDir
    PythonRoot = $PythonRoot
    CrtDir = $CrtDir
    UcrtDir = $UcrtDir
    MpiRoot = $(if ($mpiEnabled) { $mpiPaths.Runtime } else { '' })
    ReportPath = $runtimeReport
}
if ($dependenciesInstall) {
    $dependencyRoots = @($dependenciesInstall)
    if ($VaporRoot) { $dependencyRoots += $VaporRoot }
    if ($CudaRoot) {
        $dependencyRoots += Join-Path $CudaRoot 'bin'
        $dependencyRoots += Join-Path $CudaRoot 'nvvm\bin'
    }
    $deployArgs.DependencyRoots = $dependencyRoots
}
& (Join-Path $scriptDir 'Deploy-Runtime.ps1') @deployArgs
if ($fullComponents) {
    & (Join-Path $scriptDir 'Check-FullFeatures.ps1') `
        -BuildDir $BuildDir `
        -StageDir $StageDir `
        -DependenciesDir $DependenciesDir `
        -CudaRoot $CudaRoot `
        -ReportPath (Join-Path $ArtifactDir 'full-features-check.json')

    Copy-Item -LiteralPath (Join-Path $DependenciesDir 'dependencies-manifest.json') -Destination (Join-Path $ArtifactDir 'dependencies-manifest.json') -Force
}

Test-StagedUv -Stage $StageDir

if (-not $SkipRuntimeCheck) {
    $checkArgs = @{
        Root = $StageDir
        ReportPath = Join-Path $ArtifactDir 'runtime-check.json'
        RequirePython = $true
        RequireQt = $true
        RequireFullComponents = $fullComponents
    }
    if ($mpiEnabled) {
        $checkArgs.RequireMpi = $true
    }
    & (Join-Path $scriptDir 'Check-Runtime.ps1') @checkArgs
}

$version = (Get-Content -LiteralPath (Join-Path $SourceDir 'version.txt') -TotalCount 1).Trim()
if ($version -notmatch '^(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)$') {
    throw "Unexpected ParaView version in version.txt: $version"
}
$patch = [int]$Matches['patch']
$fileVersion = "$($Matches['major']).$($Matches['minor']).$(if ($patch -le 65535) { $patch } else { 0 }).0"

$installerPath = $null
if (-not $SkipInstaller) {
    $nsis = Find-Nsis -Requested $NsisExe
    $installerPath = Join-Path $ArtifactDir "ParaView-$version-Win7-x64.exe"
    if (Test-Path -LiteralPath $installerPath) {
        Remove-Item -LiteralPath $installerPath -Force
    }

    $nsi = Join-Path $scriptDir 'installer\ParaView-Win7.nsi'
    Write-Host "Creating installer: $installerPath"
    $nsisArgs = @(
        "/DVERSION=$version",
        "/DOUTFILE=$installerPath",
        "/DSTAGE_DIR=$StageDir",
        "/DFILE_VERSION=$fileVersion",
        '/DHAS_PYTHON=1',
        $nsi
    )
    & $nsis @nsisArgs
    if ($LASTEXITCODE -ne 0 -or
        -not (Test-Path -LiteralPath $installerPath -PathType Leaf)) {
        throw "NSIS installer creation failed."
    }

    $installerVerifyDir = Join-Path $BuildDir 'installer-verify'
    if (Test-Path -LiteralPath $installerVerifyDir) {
        Remove-GeneratedDirectory -Path $installerVerifyDir
    }
    New-Item -ItemType Directory -Path $installerVerifyDir -Force | Out-Null
    Copy-Item -LiteralPath $installerPath -Destination $installerVerifyDir
    & (Join-Path $scriptDir 'Check-Runtime.ps1') `
        -Root $installerVerifyDir `
        -AllowX86 `
        -SkipLayoutChecks

    $hash = (Get-FileHash -LiteralPath $installerPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $hashFile = "$installerPath.sha256"
    Set-Content -LiteralPath $hashFile -Value "$hash  $(Split-Path -Leaf $installerPath)" -Encoding Ascii
}

$gitCommit = (& git -C $SourceDir rev-parse HEAD 2>$null)
if ($LASTEXITCODE -ne 0) {
    $gitCommit = 'unknown'
}
$manifest = [ordered]@{
    generated_utc = [DateTime]::UtcNow.ToString('o')
    paraview_version = $version
    source_commit = "$gitCommit".Trim()
    target = 'Windows 7 SP1 x64'
    toolset = 'VS2017 v141'
    qt = '5.15.2 msvc2017_64'
    python = '3.8 x64'
    mpi = $mpiEnabled
    webengine = $webEngineEnabled
    full_components = $fullComponents
    dependencies = $dependenciesInstall
    cuda_toolkit = $(if ($fullComponents) { $CudaRoot } else { $null })
    vapor2_sdk = $(if ($fullComponents) { $VaporRoot } else { $null })
    stage = $StageDir
    installer = $installerPath
    sha256 = $(if ($installerPath) { (Get-FileHash -LiteralPath $installerPath -Algorithm SHA256).Hash.ToLowerInvariant() } else { $null })
}
$manifest | ConvertTo-Json -Depth 4 |
    Set-Content -LiteralPath (Join-Path $ArtifactDir 'build-manifest.json') -Encoding UTF8

Write-Host "Windows 7 x64 build complete."
Write-Host "Stage: $StageDir"
if ($installerPath) {
    Write-Host "Installer: $installerPath"
}
