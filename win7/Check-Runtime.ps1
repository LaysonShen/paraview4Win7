[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Root,

    [string]$ReportPath,
    [switch]$AllowX86,
    [switch]$SkipLayoutChecks,
    [switch]$RequirePython,
    [switch]$RequireQt,
    [switch]$RequireMpi,
    [switch]$RequireFullComponents
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$peInspectorPath = Join-Path $scriptDir 'tools\PeInspector.cs'
if (-not ('ParaView.Win7.PeReader' -as [type])) {
    Add-Type -Path $peInspectorPath
}

if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
    throw "Runtime root does not exist: $Root"
}
$rootPath = (Resolve-Path -LiteralPath $Root).Path
$extensions = @('.exe', '.dll', '.pyd', '.ocx', '.node')
$peFiles = @(Get-ChildItem -LiteralPath $rootPath -Recurse -File |
    Where-Object { $extensions -contains $_.Extension.ToLowerInvariant() })

if ($peFiles.Count -eq 0) {
    throw "No PE files were found under $rootPath"
}

$errors = New-Object System.Collections.Generic.List[string]
$peResults = New-Object System.Collections.Generic.List[object]
$presentDlls = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($file in $peFiles) {
    if ($file.Extension -ieq '.dll' -or $file.Extension -ieq '.ocx' -or $file.Extension -ieq '.pyd') {
        $presentDlls.Add($file.Name) | Out-Null
    }
}

function Test-SystemDll {
    param([string]$Name)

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
        'wintrust.dll', 'wkscli.dll', 'wlanapi.dll', 'ws2_32.dll', 'wsock32.dll',
        'wtsapi32.dll'
    )
    $lower = $Name.ToLowerInvariant()
    if ($system -contains $lower) {
        return $true
    }
    return $false
}

function Test-MicrosoftRuntimeRedistributable {
    param([string]$Name)

    # Microsoft's app-local UCRT redistributable is intentionally built for
    # Windows 7+, but its PE headers carry subsystem/OS version 10.0. These
    # exact forwarders and ucrtbase come from Windows 10 SDK 10.0.19041.0;
    # architecture, imports, and forbidden-API checks still run on them.
    $redistributables = @(
        'api-ms-win-core-console-l1-1-0.dll',
        'api-ms-win-core-console-l1-2-0.dll',
        'api-ms-win-core-datetime-l1-1-0.dll',
        'api-ms-win-core-debug-l1-1-0.dll',
        'api-ms-win-core-errorhandling-l1-1-0.dll',
        'api-ms-win-core-file-l1-1-0.dll',
        'api-ms-win-core-file-l1-2-0.dll',
        'api-ms-win-core-file-l2-1-0.dll',
        'api-ms-win-core-handle-l1-1-0.dll',
        'api-ms-win-core-heap-l1-1-0.dll',
        'api-ms-win-core-interlocked-l1-1-0.dll',
        'api-ms-win-core-libraryloader-l1-1-0.dll',
        'api-ms-win-core-localization-l1-2-0.dll',
        'api-ms-win-core-memory-l1-1-0.dll',
        'api-ms-win-core-namedpipe-l1-1-0.dll',
        'api-ms-win-core-processenvironment-l1-1-0.dll',
        'api-ms-win-core-processthreads-l1-1-0.dll',
        'api-ms-win-core-processthreads-l1-1-1.dll',
        'api-ms-win-core-profile-l1-1-0.dll',
        'api-ms-win-core-rtlsupport-l1-1-0.dll',
        'api-ms-win-core-string-l1-1-0.dll',
        'api-ms-win-core-synch-l1-1-0.dll',
        'api-ms-win-core-synch-l1-2-0.dll',
        'api-ms-win-core-sysinfo-l1-1-0.dll',
        'api-ms-win-core-timezone-l1-1-0.dll',
        'api-ms-win-core-util-l1-1-0.dll',
        'api-ms-win-crt-conio-l1-1-0.dll',
        'api-ms-win-crt-convert-l1-1-0.dll',
        'api-ms-win-crt-environment-l1-1-0.dll',
        'api-ms-win-crt-filesystem-l1-1-0.dll',
        'api-ms-win-crt-heap-l1-1-0.dll',
        'api-ms-win-crt-locale-l1-1-0.dll',
        'api-ms-win-crt-math-l1-1-0.dll',
        'api-ms-win-crt-multibyte-l1-1-0.dll',
        'api-ms-win-crt-private-l1-1-0.dll',
        'api-ms-win-crt-process-l1-1-0.dll',
        'api-ms-win-crt-runtime-l1-1-0.dll',
        'api-ms-win-crt-stdio-l1-1-0.dll',
        'api-ms-win-crt-string-l1-1-0.dll',
        'api-ms-win-crt-time-l1-1-0.dll',
        'api-ms-win-crt-utility-l1-1-0.dll',
        'ucrtbase.dll'
    )
    return $redistributables -contains $Name.ToLowerInvariant()
}

$forbiddenDlls = @(
    'api-ms-win-core-winrt',
    'api-ms-win-shcore-scaling-l1-1-1',
    'dcomp.dll',
    'xinput1_4.dll',
    'windows.devices.',
    'windows.media.'
)

# Functions introduced after Windows 7. A static or delay-load import of one
# of these prevents the loader (or the delayed call) from working on Win7.
$forbiddenApis = @{
    'AddDllDirectory' = 'Windows 8'
    'AdjustWindowRectExForDpi' = 'Windows 10 1607'
    'AppPolicyGetProcessTerminationMethod' = 'Windows 8'
    'CreateFile2' = 'Windows 8'
    'DiscardVirtualMemory' = 'Windows 8.1'
    'EnableNonClientDpiScaling' = 'Windows 10 1607'
    'GetAwarenessFromDpiAwarenessContext' = 'Windows 10 1607'
    'GetCurrentPackageFullName' = 'Windows 8'
    'GetDpiForSystem' = 'Windows 10 1607'
    'GetDpiForWindow' = 'Windows 10 1607'
    'GetSystemMetricsForDpi' = 'Windows 10 1607'
    'GetSystemTimePreciseAsFileTime' = 'Windows 8'
    'GetThreadDescription' = 'Windows 10 1607'
    'MapViewOfFile3' = 'Windows 10 1803'
    'OfferVirtualMemory' = 'Windows 8.1'
    'ReclaimVirtualMemory' = 'Windows 8.1'
    'RemoveDllDirectory' = 'Windows 8'
    'RoInitialize' = 'Windows 8'
    'SetDefaultDllDirectories' = 'Windows 8'
    'SetProcessDpiAwareness' = 'Windows 8.1'
    'SetProcessDpiAwarenessContext' = 'Windows 10 1607'
    'SetThreadDescription' = 'Windows 10 1607'
    'SetThreadDpiAwarenessContext' = 'Windows 10 1607'
    'VirtualAlloc2' = 'Windows 10 1803'
    'WaitOnAddress' = 'Windows 8'
    'WakeByAddressAll' = 'Windows 8'
    'WakeByAddressSingle' = 'Windows 8'
    'WindowsCreateString' = 'Windows 8'
}

foreach ($file in $peFiles) {
    $relativePath = $file.FullName.Substring($rootPath.Length).TrimStart('\', '/')
    $pe = [ParaView.Win7.PeReader]::Read($file.FullName)
    $fileErrors = New-Object System.Collections.Generic.List[string]

    if (-not $pe.IsPe) {
        $fileErrors.Add('not a valid PE file')
    }
    else {
        if ($pe.Machine -ne 0x8664 -and -not ($AllowX86 -and $pe.Machine -eq 0x014c)) {
            $fileErrors.Add(('unexpected machine 0x{0:x4}' -f $pe.Machine))
        }
        $isMicrosoftRuntimeRedistributable = Test-MicrosoftRuntimeRedistributable $file.Name
        $nameLower = $file.Name.ToLowerInvariant()
        foreach ($pattern in $forbiddenDlls) {
            if ($nameLower.StartsWith($pattern)) {
                $fileErrors.Add("is a non-Win7 DLL: $($file.Name)")
            }
        }
        if (-not $isMicrosoftRuntimeRedistributable -and
            ($pe.MajorSubsystemVersion -gt 6 -or
            ($pe.MajorSubsystemVersion -eq 6 -and $pe.MinorSubsystemVersion -gt 1))) {
            $fileErrors.Add("subsystem version $($pe.MajorSubsystemVersion).$($pe.MinorSubsystemVersion) exceeds 6.1")
        }
        if (-not $isMicrosoftRuntimeRedistributable -and
            ($pe.MajorOperatingSystemVersion -gt 6 -or
            ($pe.MajorOperatingSystemVersion -eq 6 -and $pe.MinorOperatingSystemVersion -gt 1))) {
            $fileErrors.Add("OS version $($pe.MajorOperatingSystemVersion).$($pe.MinorOperatingSystemVersion) exceeds 6.1")
        }

        $modules = @($pe.Imports) + @($pe.DelayImports)
        foreach ($module in ($modules | Sort-Object -Unique)) {
            $moduleLower = $module.ToLowerInvariant()
            foreach ($pattern in $forbiddenDlls) {
                if ($moduleLower.StartsWith($pattern)) {
                    $fileErrors.Add("imports non-Win7 DLL $module")
                }
            }
            if (Test-SystemDll $module) {
                continue
            }
            if (-not $presentDlls.Contains($module)) {
                $fileErrors.Add("missing runtime DLL $module")
            }
        }

        $allFunctions = @{}
        foreach ($functions in @($pe.ImportedFunctions.Values) + @($pe.DelayImportedFunctions.Values)) {
            foreach ($function in $functions) {
                $allFunctions[$function] = $true
            }
        }
        foreach ($function in $allFunctions.Keys) {
            if ($forbiddenApis.ContainsKey($function)) {
                $fileErrors.Add("imports $function (requires $($forbiddenApis[$function]))")
            }
        }
    }

    foreach ($message in $fileErrors) {
        $errors.Add("${relativePath}: $message")
    }
    $peResults.Add([pscustomobject]@{
        path = $relativePath
        machine = ('0x{0:x4}' -f $pe.Machine)
        subsystem_version = "$($pe.MajorSubsystemVersion).$($pe.MinorSubsystemVersion)"
        os_version = "$($pe.MajorOperatingSystemVersion).$($pe.MinorOperatingSystemVersion)"
        is_dll = $pe.IsDll
        imports = @($pe.Imports)
        errors = $fileErrors.ToArray()
    })
}

function Assert-RelativePath {
    param(
        [string]$RelativePath,
        [string]$Description
    )
    $fullPath = Join-Path $rootPath $RelativePath
    if (-not (Test-Path -LiteralPath $fullPath)) {
        $errors.Add("missing required ${Description}: $RelativePath")
    }
}

if (-not $SkipLayoutChecks) {
    Assert-RelativePath 'bin\paraview.exe' 'ParaView GUI'
    Assert-RelativePath 'bin\ucrtbase.dll' 'app-local Universal CRT'
    Assert-RelativePath 'bin\vcruntime140.dll' 'app-local VC runtime'
    Assert-RelativePath 'bin\msvcp140.dll' 'app-local VC C++ runtime'
    Assert-RelativePath 'bin\api-ms-win-crt-runtime-l1-1-0.dll' 'app-local UCRT API set'
}

if ($RequireQt) {
    Assert-RelativePath 'bin\Qt5Core.dll' 'Qt 5.15 Core runtime'
    Assert-RelativePath 'bin\platforms\qwindows.dll' 'Qt Windows platform plugin'
    Assert-RelativePath 'bin\qt.conf' 'Qt deployment configuration'
}

if ($RequirePython) {
    Assert-RelativePath 'bin\pvpython.exe' 'ParaView Python launcher'
    Assert-RelativePath 'bin\python.exe' 'bundled Python interpreter'
    Assert-RelativePath 'bin\python38.dll' 'Python 3.8 runtime'
    Assert-RelativePath 'bin\Lib\site-packages\paraview\__init__.py' 'ParaView Python package'
    Assert-RelativePath 'bin\Lib\site-packages\vtkmodules\__init__.py' 'VTK Python package'
    Assert-RelativePath 'bin\Lib\site-packages\paraview\envs.py' 'ParaView Python environment module'
    Assert-RelativePath 'bin\uv.exe' 'Windows 7-compatible uv executable'
}

if ($RequireMpi) {
    Assert-RelativePath 'bin\msmpi.dll' 'Microsoft MPI runtime'
    Assert-RelativePath 'bin\mpiexec.exe' 'Microsoft MPI launcher'
}

if ($RequireFullComponents -and -not $SkipLayoutChecks) {
    $manifestFile = Join-Path $scriptDir 'full-components.json'
    if (-not (Test-Path -LiteralPath $manifestFile -PathType Leaf)) {
        $errors.Add("missing all-components manifest: $manifestFile")
    }
    else {
        $manifest = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
        $pluginRoots = @(Get-ChildItem -LiteralPath (Join-Path $rootPath 'bin') -Directory |
            Where-Object { $_.Name -match '^paraview-\d+\.\d+$' } |
            ForEach-Object { Join-Path $_.FullName 'plugins' })
        if ($pluginRoots.Count -eq 0) {
            $errors.Add('missing bin/paraview-<major>.<minor>/plugins')
        }
        foreach ($pluginRoot in $pluginRoots) {
            if (-not (Test-Path -LiteralPath (Join-Path $pluginRoot 'paraview.plugins.xml') -PathType Leaf)) {
                $errors.Add("missing plugin registry under $pluginRoot")
            }
            foreach ($plugin in $manifest.pluginToggles) {
                $pluginDll = Join-Path (Join-Path $pluginRoot $plugin) "$plugin.dll"
                if (-not (Test-Path -LiteralPath $pluginDll -PathType Leaf)) {
                    $errors.Add("missing all-components plugin: $pluginDll")
                }
            }
        }
    }
}

$result = [ordered]@{
    generated_utc = [DateTime]::UtcNow.ToString('o')
    root = $rootPath
    pe_count = $peFiles.Count
    error_count = $errors.Count
    errors = $errors.ToArray()
    files = $peResults.ToArray()
}

if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
    $parent = Split-Path -Parent $ReportPath
    if (-not [string]::IsNullOrWhiteSpace($parent) -and
        -not (Test-Path -LiteralPath $parent -PathType Container)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $result | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
}

if ($errors.Count -gt 0) {
    $preview = ($errors | Select-Object -First 40) -join [Environment]::NewLine
    throw "Windows 7 compatibility check failed with $($errors.Count) error(s):$([Environment]::NewLine)$preview"
}

Write-Host "Windows 7 compatibility check passed for $($peFiles.Count) PE files."
