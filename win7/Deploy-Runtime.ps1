[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$StageDir,

    [Parameter(Mandatory = $true)]
    [string]$QtDir,

    [string]$PythonRoot,
    [string]$CrtDir,
    [string]$UcrtDir,
    [string]$MpiRoot,
    [string[]]$DependencyRoots = @(),
    [string]$ReportPath,
    [switch]$SkipWindeployQt
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$peInspectorPath = Join-Path $scriptDir 'tools\PeInspector.cs'

if (-not ('ParaView.Win7.PeReader' -as [type])) {
    Add-Type -Path $peInspectorPath
}

function Resolve-RequiredDirectory {
    param([string]$Path, [string]$Description)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "$Description path was not supplied."
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "$Description directory does not exist: $Path"
    }
    return (Resolve-Path -LiteralPath $Path).Path
}

function Get-PeFiles {
    param([string]$Root)

    $extensions = @('.exe', '.dll', '.pyd', '.ocx', '.node')
    Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction Stop |
        Where-Object { $extensions -contains $_.Extension.ToLowerInvariant() } |
        ForEach-Object { [ParaView.Win7.PeReader]::Read($_.FullName) }
}

function Copy-FileIfPresent {
    param(
        [string]$Source,
        [string]$DestinationDirectory
    )

    if (-not [string]::IsNullOrWhiteSpace($Source) -and
        (Test-Path -LiteralPath $Source -PathType Leaf)) {
        if (-not (Test-Path -LiteralPath $DestinationDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $DestinationDirectory -Force | Out-Null
        }
        Copy-Item -LiteralPath $Source -Destination $DestinationDirectory -Force
        return $true
    }
    return $false
}

function Copy-MissingTree {
    param(
        [string]$Source,
        [string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
        return
    }
    if (-not (Test-Path -LiteralPath $Destination -PathType Container)) {
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    }

    Get-ChildItem -LiteralPath $Source -Force | ForEach-Object {
        $target = Join-Path $Destination $_.Name
        if ($_.PSIsContainer) {
            Copy-MissingTree -Source $_.FullName -Destination $target
        }
        elseif (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
            Copy-Item -LiteralPath $_.FullName -Destination $target
        }
    }
}

function Copy-DirectoryDlls {
    param(
        [string]$Source,
        [string]$Destination,
        [string[]]$ExcludeNamePatterns = @()
    )

    if ([string]::IsNullOrWhiteSpace($Source) -or
        -not (Test-Path -LiteralPath $Source -PathType Container)) {
        return
    }
    Get-ChildItem -LiteralPath $Source -File -Filter '*.dll' | ForEach-Object {
        $excluded = $false
        foreach ($pattern in $ExcludeNamePatterns) {
            if ($_.Name -match $pattern) {
                $excluded = $true
                break
            }
        }
        if (-not $excluded) {
            Copy-FileIfPresent -Source $_.FullName -DestinationDirectory $Destination | Out-Null
        }
    }
}

function Invoke-WindeployQt {
    param(
        [string]$Root,
        [string]$Qt
    )

    $windeployqt = Join-Path $Qt 'bin\windeployqt.exe'
    if (-not (Test-Path -LiteralPath $windeployqt -PathType Leaf)) {
        throw "windeployqt.exe was not found under Qt: $windeployqt"
    }

    $binDir = Join-Path $Root 'bin'
    $before = @(Get-PeFiles -Root $Root)
    $candidates = @()
    foreach ($pe in $before) {
        if (-not $pe.IsPe -or -not $pe.Is64Bit) {
            continue
        }
        $modules = @($pe.Imports) + @($pe.DelayImports)
        $importsQt = @($modules | Where-Object { $_ -match '^Qt5[A-Za-z0-9_]+\.dll$' })
        $importsWebEngine = @($modules | Where-Object { $_ -match '^Qt5WebEngine(Core|Widgets)\.dll$' })
        if (($pe.Path.ToLowerInvariant().EndsWith('.exe') -and $importsQt.Count -gt 0) -or
            $importsWebEngine.Count -gt 0) {
            $candidates += $pe.Path
        }
    }

    $candidates = @($candidates | Sort-Object -Unique)
    if ($candidates.Count -eq 0) {
        throw "No Qt5-linked executables or WebEngine importers were found in $Root"
    }

    $oldPath = $env:PATH
    try {
        $env:PATH = "$(Join-Path $Qt 'bin');$binDir;$oldPath"
        foreach ($candidate in $candidates) {
            Write-Host "windeployqt: $candidate"
            & $windeployqt --release --no-compiler-runtime --dir $binDir $candidate
            if ($LASTEXITCODE -ne 0) {
                throw "windeployqt failed for $candidate (exit code $LASTEXITCODE)"
            }
        }
    }
    finally {
        $env:PATH = $oldPath
    }
}

function Copy-PythonRuntime {
    param(
        [string]$Root,
        [string]$BinDir
    )

    if ([string]::IsNullOrWhiteSpace($Root)) {
        return
    }

    $pythonRoot = Resolve-RequiredDirectory -Path $Root -Description 'Python'
    foreach ($name in @('python.exe', 'pythonw.exe', 'python3.dll')) {
        Copy-FileIfPresent -Source (Join-Path $pythonRoot $name) -DestinationDirectory $BinDir | Out-Null
    }

    Get-ChildItem -LiteralPath $pythonRoot -File -Filter 'python*.dll' |
        ForEach-Object {
            Copy-FileIfPresent -Source $_.FullName -DestinationDirectory $BinDir | Out-Null
        }
    Get-ChildItem -LiteralPath $pythonRoot -File -Filter 'python*.zip' |
        ForEach-Object {
            Copy-FileIfPresent -Source $_.FullName -DestinationDirectory $BinDir | Out-Null
        }

    Copy-MissingTree -Source (Join-Path $pythonRoot 'Lib') -Destination (Join-Path $BinDir 'Lib')
    Copy-MissingTree -Source (Join-Path $pythonRoot 'DLLs') -Destination (Join-Path $BinDir 'DLLs')
    Copy-MissingTree -Source (Join-Path $pythonRoot 'Scripts') -Destination (Join-Path $BinDir 'Scripts')
    Copy-MissingTree -Source (Join-Path $pythonRoot 'include') -Destination (Join-Path $BinDir 'include')
    Copy-MissingTree -Source (Join-Path $pythonRoot 'libs') -Destination (Join-Path $BinDir 'libs')
    Copy-MissingTree -Source (Join-Path $pythonRoot 'tcl') -Destination (Join-Path $BinDir 'tcl')
}

function Get-RuntimeSearchDirectories {
    param(
        [string]$Root,
        [string]$Qt,
        [string]$Python,
        [string]$Crt,
        [string]$Ucrt,
        [string]$Mpi
        ,[string[]]$DependencyRoots = @()
    )

    $result = New-Object System.Collections.Generic.List[string]
    $initial = @(
        (Join-Path $Root 'bin'),
        $Root,
        (Join-Path $Qt 'bin'),
        $Python,
        $(if ($Python) { Join-Path $Python 'DLLs' }),
        $Crt,
        $Ucrt,
        $Mpi,
        $(if ($Mpi) { Join-Path $Mpi 'bin' }),
        $(if ($Mpi) { Join-Path $Mpi 'Bin' }),
        $env:MSMPI_BIN
    )
    foreach ($path in $initial) {
        if (-not [string]::IsNullOrWhiteSpace($path) -and
            (Test-Path -LiteralPath $path -PathType Container)) {
            $resolved = (Resolve-Path -LiteralPath $path).Path
            if (-not $result.Contains($resolved)) {
                $result.Add($resolved)
            }
        }
    }

    # Python wheels keep native dependencies in versioned .libs or pywin32
    # subdirectories below site-packages. Include those directories in the
    # dependency catalog so their DLLs are promoted next to the interpreters.
    if (-not [string]::IsNullOrWhiteSpace($Python)) {
        $sitePackages = Join-Path $Python 'Lib\site-packages'
        if (Test-Path -LiteralPath $sitePackages -PathType Container) {
            $directories = @((Resolve-Path -LiteralPath $sitePackages).Path)
            $directories += @(Get-ChildItem -LiteralPath $sitePackages -Recurse -Directory |
                ForEach-Object { $_.FullName })
            foreach ($directory in $directories) {
                if (-not $result.Contains($directory)) {
                    $result.Add($directory)
                }
            }
        }
    }
    foreach ($dependencyRoot in @($DependencyRoots)) {
        if ([string]::IsNullOrWhiteSpace($dependencyRoot) -or
            -not (Test-Path -LiteralPath $dependencyRoot -PathType Container)) {
            continue
        }
        $directories = @((Resolve-Path -LiteralPath $dependencyRoot).Path)
        $directories += @(Get-ChildItem -LiteralPath $dependencyRoot -Recurse -Directory |
            ForEach-Object { $_.FullName })
        foreach ($directory in $directories) {
            if (-not $result.Contains($directory)) {
                $result.Add($directory)
            }
        }
    }

    $rootDirectories = @((Resolve-Path -LiteralPath $Root).Path)
    $rootDirectories += @(Get-ChildItem -LiteralPath $Root -Recurse -Directory |
        ForEach-Object { $_.FullName })
    foreach ($directory in $rootDirectories) {
        if (-not $result.Contains($directory)) {
            $result.Add($directory)
        }
    }
    return $result.ToArray()
}

function Test-SystemDll {
    param([string]$Name)

    # System modules present on Windows 7 SP1.  UCRT modules and the VC++
    # runtime are deliberately absent: they are deployed beside the binaries
    # so that Windows 7 does not need either redistributable installed.
    $system = @(
        'advapi32.dll', 'bcrypt.dll', 'bcryptprimitives.dll', 'cabinet.dll',
        'cfgmgr32.dll', 'comctl32.dll', 'comdlg32.dll', 'credui.dll',
        'crypt32.dll', 'cryptbase.dll', 'cryptsp.dll', 'd2d1.dll', 'd3d9.dll',
        'd3d11.dll', 'dbghelp.dll', 'dnsapi.dll', 'dwmapi.dll', 'dwrite.dll',
        'dxgi.dll', 'esent.dll', 'fltlib.dll', 'gdi32.dll', 'gdiplus.dll',
        'glu32.dll', 'hid.dll', 'httpapi.dll', 'imm32.dll', 'iphlpapi.dll',
        'kernel32.dll', 'kernelbase.dll', 'mpr.dll', 'msi.dll', 'msimg32.dll',
        'mswsock.dll', 'msvcrt.dll', 'netapi32.dll', 'normaliz.dll', 'ntdll.dll',
        'ole32.dll', 'oleacc.dll', 'oleaut32.dll', 'opengl32.dll', 'pdh.dll',
        'powrprof.dll', 'propsys.dll', 'psapi.dll', 'rasapi32.dll', 'rpcrt4.dll',
        'secur32.dll', 'sensapi.dll', 'setupapi.dll', 'shell32.dll', 'shlwapi.dll',
        'user32.dll', 'userenv.dll', 'usp10.dll', 'uxtheme.dll', 'version.dll',
        'wer.dll', 'winhttp.dll', 'wininet.dll', 'winmm.dll', 'winspool.drv',
        # Driver-installed APIs. NVIDIA's driver stack is not app-local and
        # must not be copied from CUDA Toolkit development files.
        'nvcuda.dll', 'nvml.dll', 'nvapi64.dll', 'opencl.dll',
        'wintrust.dll', 'wkscli.dll', 'wlanapi.dll', 'ws2_32.dll', 'wsock32.dll',
        'wtsapi32.dll'
    )
    $lower = $Name.ToLowerInvariant()
    if ($system -contains $lower) {
        return $true
    }
    return $false
}

function Resolve-RuntimeDependencies {
    param(
        [string]$Root,
        [string[]]$SearchDirectories
    )

    $binDir = Join-Path $Root 'bin'
    $catalog = @{}
    foreach ($directory in $SearchDirectories) {
        Get-ChildItem -LiteralPath $directory -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^\.(dll|drv|exe)$' } |
            ForEach-Object {
                $key = $_.Name.ToLowerInvariant()
                if (-not $catalog.ContainsKey($key)) {
                    $catalog[$key] = $_.FullName
                }
            }
    }

    $queue = New-Object System.Collections.Generic.Queue[string]
    foreach ($file in Get-ChildItem -LiteralPath $Root -Recurse -File |
        Where-Object { @('.exe', '.dll', '.pyd', '.ocx', '.node') -contains $_.Extension.ToLowerInvariant() }) {
        $queue.Enqueue($file.FullName)
    }

    $visited = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $missing = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $copied = New-Object System.Collections.Generic.List[string]

    while ($queue.Count -gt 0) {
        $path = $queue.Dequeue()
        if (-not $visited.Add($path)) {
            continue
        }

        $pe = [ParaView.Win7.PeReader]::Read($path)
        if (-not $pe.IsPe) {
            continue
        }

        $modules = @($pe.Imports) + @($pe.DelayImports)
        foreach ($module in ($modules | Sort-Object -Unique)) {
            if ([string]::IsNullOrWhiteSpace($module) -or (Test-SystemDll $module)) {
                continue
            }

            $key = $module.ToLowerInvariant()
            $inBin = Join-Path $binDir $module
            if (Test-Path -LiteralPath $inBin -PathType Leaf) {
                continue
            }

            if (-not $catalog.ContainsKey($key)) {
                $missing.Add($module) | Out-Null
                continue
            }

            $source = $catalog[$key]
            Copy-Item -LiteralPath $source -Destination $inBin -Force
            $copied.Add("$module <- $source")
            $queue.Enqueue($inBin)
        }
    }

    if ($missing.Count -gt 0) {
        $list = ($missing | Sort-Object) -join ', '
        throw "Unresolved non-system runtime dependencies: $list"
    }
    return $copied.ToArray()
}

$stage = Resolve-RequiredDirectory -Path $StageDir -Description 'Stage'
$qt = Resolve-RequiredDirectory -Path $QtDir -Description 'Qt 5.15'
$stageBin = Join-Path $stage 'bin'
if (-not (Test-Path -LiteralPath $stageBin -PathType Container)) {
    New-Item -ItemType Directory -Path $stageBin -Force | Out-Null
}

if (-not $SkipWindeployQt) {
    Invoke-WindeployQt -Root $stage -Qt $qt
}

$pythonPath = $null
if (-not [string]::IsNullOrWhiteSpace($PythonRoot)) {
    $pythonPath = Resolve-RequiredDirectory -Path $PythonRoot -Description 'Python 3.8'
    Copy-PythonRuntime -Root $pythonPath -BinDir $stageBin
}

Copy-DirectoryDlls -Source $CrtDir -Destination $stageBin -ExcludeNamePatterns @('^vccorlib')
Copy-DirectoryDlls -Source $UcrtDir -Destination $stageBin

if (-not [string]::IsNullOrWhiteSpace($MpiRoot) -and
    (Test-Path -LiteralPath $MpiRoot -PathType Container)) {
    $mpi = (Resolve-Path -LiteralPath $MpiRoot).Path
    $mpiBinCandidates = @(
        (Join-Path $mpi 'bin'),
        (Join-Path $mpi 'Bin'),
        $mpi,
        $env:MSMPI_BIN
    )
    foreach ($dir in $mpiBinCandidates) {
        if ([string]::IsNullOrWhiteSpace($dir) -or
            -not (Test-Path -LiteralPath $dir -PathType Container)) {
            continue
        }
        Get-ChildItem -LiteralPath $dir -File |
            Where-Object { $_.Name -match '^(msmpi|smpd|mpiexec|mpi).*\.(dll|exe)$' } |
            ForEach-Object {
                Copy-FileIfPresent -Source $_.FullName -DestinationDirectory $stageBin | Out-Null
            }
    }
}
foreach ($dependencyRoot in @($DependencyRoots)) {
    if ([string]::IsNullOrWhiteSpace($dependencyRoot) -or
        -not (Test-Path -LiteralPath $dependencyRoot -PathType Container)) {
        continue
    }
    Get-ChildItem -LiteralPath $dependencyRoot -Recurse -File -Filter '*.dll' |
        Where-Object { $_.Name -notmatch '^vccorlib' } |
        ForEach-Object {
            $target = Join-Path $stageBin $_.Name
            if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                Copy-Item -LiteralPath $_.FullName -Destination $target
            }
        }
}

$qtConf = Join-Path $scriptDir 'qt.conf'
Copy-Item -LiteralPath $qtConf -Destination (Join-Path $stageBin 'qt.conf') -Force

$searchDirectories = Get-RuntimeSearchDirectories `
    -Root $stage -Qt $qt -Python $pythonPath -Crt $CrtDir -Ucrt $UcrtDir -Mpi $MpiRoot -DependencyRoots $DependencyRoots
$copiedDependencies = @(Resolve-RuntimeDependencies -Root $stage -SearchDirectories $searchDirectories)

$peFiles = @(Get-PeFiles -Root $stage)
$report = [ordered]@{
    generated_utc = [DateTime]::UtcNow.ToString('o')
    stage = $stage
    pe_count = $peFiles.Count
    dll_count = @($peFiles | Where-Object { $_.Path.ToLowerInvariant().EndsWith('.dll') }).Count
    dependency_copies = $copiedDependencies
}
if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
    $parent = Split-Path -Parent $ReportPath
    if (-not [string]::IsNullOrWhiteSpace($parent) -and
        -not (Test-Path -LiteralPath $parent -PathType Container)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
}

Write-Host "Runtime deployment complete: $($peFiles.Count) PE files, $($copiedDependencies.Count) resolved dependencies."
