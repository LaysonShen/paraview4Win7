[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$BuildDir,

    [Parameter(Mandatory = $true)]
    [string]$StageDir,

    [Parameter(Mandatory = $true)]
    [string]$DependenciesDir,

    [string]$CudaRoot,
    [string]$ReportPath
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$manifestPath = Join-Path $scriptDir 'full-components.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "All-components manifest is missing: $manifestPath"
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$cachePath = Join-Path $BuildDir 'CMakeCache.txt'
if (-not (Test-Path -LiteralPath $cachePath -PathType Leaf)) {
    throw "CMakeCache.txt was not found for the all-components build: $cachePath"
}

$cache = @{}
foreach ($line in Get-Content -LiteralPath $cachePath) {
    if ($line -match '^(?<name>[A-Za-z0-9_.+/\\-]+):[^=]*=(?<value>.*)$') {
        $cache[$Matches['name']] = $Matches['value']
    }
}

$dependencyCachePath = Join-Path (Join-Path $DependenciesDir 'build') 'CMakeCache.txt'
$dependencyCache = @{}
if (Test-Path -LiteralPath $dependencyCachePath -PathType Leaf) {
    foreach ($line in Get-Content -LiteralPath $dependencyCachePath) {
        if ($line -match '^(?<name>[A-Za-z0-9_.+/\\-]+):[^=]*=(?<value>.*)$') {
            $dependencyCache[$Matches['name']] = $Matches['value']
        }
    }
}

function Test-DependencyCacheTrue {
    param([string]$Name)
    if (-not $dependencyCache.ContainsKey($Name) -or
        $dependencyCache[$Name] -notmatch '^(1|ON|TRUE|YES)$') {
        $actual = if ($dependencyCache.ContainsKey($Name)) { $dependencyCache[$Name] } else { '<missing>' }
        $errors.Add("$Name must be enabled in $dependencyCachePath (actual: $actual)")
    }
}

$errors = New-Object System.Collections.Generic.List[string]
function Test-CacheTrue {
    param([string]$Name)
    if (-not $cache.ContainsKey($Name) -or
        $cache[$Name] -notmatch '^(1|ON|TRUE|YES)$') {
        $actual = if ($cache.ContainsKey($Name)) { $cache[$Name] } else { '<missing>' }
        $errors.Add("$Name must be enabled (actual: $actual)")
    }
}

foreach ($feature in $manifest.features) {
    Test-CacheTrue $feature
}
foreach ($plugin in $manifest.pluginToggles) {
    Test-CacheTrue "PARAVIEW_PLUGIN_ENABLE_$plugin"
}
foreach ($module in @($manifest.vtkModules) + @($manifest.requiredVtkModules)) {
    if (-not $cache.ContainsKey("VTK_MODULE_ENABLE_VTK_$module") -or
        $cache["VTK_MODULE_ENABLE_VTK_$module"] -notmatch '^(YES|ON|TRUE|1)$') {
        $actual = if ($cache.ContainsKey("VTK_MODULE_ENABLE_VTK_$module")) {
            $cache["VTK_MODULE_ENABLE_VTK_$module"]
        } else { '<missing>' }
        $errors.Add("VTK_MODULE_ENABLE_VTK_$module must be YES (actual: $actual)")
    }
}
if (-not (Test-Path -LiteralPath $dependencyCachePath -PathType Leaf)) {
    $errors.Add("Dependency Superbuild CMakeCache.txt is missing: $dependencyCachePath")
}
foreach ($project in $manifest.dependencyProjects) {
    Test-DependencyCacheTrue "ENABLE_$project"
}
if ($cache.ContainsKey('PARAVIEW_ENABLE_NVPIPE') -and
    $cache['PARAVIEW_ENABLE_NVPIPE'] -match '^(1|ON|TRUE|YES)$') {
    $errors.Add('PARAVIEW_ENABLE_NVPIPE is withdrawn upstream and cannot be advertised')
}

$stage = (Resolve-Path -LiteralPath $StageDir).Path
$stageBin = Join-Path $stage 'bin'
if (-not (Test-Path -LiteralPath $stageBin -PathType Container)) {
    $errors.Add('Stage has no bin directory')
}
$versionedPluginRoots = @(Get-ChildItem -LiteralPath $stageBin -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^paraview-\d+\.\d+$' } |
    ForEach-Object { Join-Path $_.FullName 'plugins' })
if ($versionedPluginRoots.Count -eq 0) {
    $errors.Add('No bin/paraview-<major>.<minor>/plugins directory was installed')
}
foreach ($pluginRoot in $versionedPluginRoots) {
    if (-not (Test-Path -LiteralPath (Join-Path $pluginRoot 'paraview.plugins.xml') -PathType Leaf)) {
        $errors.Add("Missing installed plugin registry: $pluginRoot\paraview.plugins.xml")
    }
    foreach ($plugin in $manifest.pluginToggles) {
        $pluginDirectory = Join-Path $pluginRoot $plugin
        $pluginDll = Join-Path $pluginDirectory "$plugin.dll"
        if (-not (Test-Path -LiteralPath $pluginDll -PathType Leaf)) {
            $errors.Add("Missing plugin artifact: $pluginDll")
        }
    }
}

if ($CudaRoot) {
    $cudaFiles = @(Get-ChildItem -LiteralPath $stage -Recurse -File -Filter 'cudart64_*.dll' -ErrorAction SilentlyContinue)
    if ($cudaFiles.Count -eq 0) {
        $errors.Add('CUDA runtime (cudart64_*.dll) was not deployed app-local')
    }
}

$depsManifest = Join-Path $DependenciesDir 'dependencies-manifest.json'
if (-not (Test-Path -LiteralPath $depsManifest -PathType Leaf)) {
    $errors.Add("Dependency manifest is missing: $depsManifest")
}
else {
    try {
        $dependencyManifest = Get-Content -LiteralPath $depsManifest -Raw | ConvertFrom-Json
        foreach ($project in $manifest.dependencyProjects) {
            if (@($dependencyManifest.projects) -notcontains $project) {
                $errors.Add("Dependency manifest does not record project: $project")
            }
        }
    }
    catch {
        $errors.Add("Dependency manifest is not valid JSON: $($_.Exception.Message)")
    }
}
$dependencyInstall = Join-Path $DependenciesDir 'install'
if (-not (Test-Path -LiteralPath $dependencyInstall -PathType Container)) {
    $errors.Add("Dependency install tree is missing: $dependencyInstall")
}

$result = [ordered]@{
    generated_utc = [DateTime]::UtcNow.ToString('o')
    build_dir = (Resolve-Path -LiteralPath $BuildDir).Path
    stage_dir = $stage
    dependencies_dir = (Resolve-Path -LiteralPath $DependenciesDir).Path
    dependency_cache = $dependencyCachePath
    required_feature_count = @($manifest.features).Count
    required_plugin_count = @($manifest.pluginToggles).Count
    required_vtk_remote_module_count = @($manifest.vtkModules).Count
    required_vtk_module_count = @($manifest.vtkModules).Count + @($manifest.requiredVtkModules).Count
    dependency_project_count = @($manifest.dependencyProjects).Count
    errors = $errors.ToArray()
}
if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
    $parent = Split-Path -Parent $ReportPath
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $result | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
}
if ($errors.Count -gt 0) {
    $preview = ($errors | Select-Object -First 40) -join [Environment]::NewLine
    throw "All-components verification failed with $($errors.Count) error(s):$([Environment]::NewLine)$preview"
}

Write-Host "All-components verification passed: $($result.required_feature_count) features, $($result.required_plugin_count) plugins, $($result.required_vtk_module_count) VTK modules."
