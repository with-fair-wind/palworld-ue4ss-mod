#Requires -Version 7.0
# Update an existing installation; no assets, settings, loader, or other mods are copied.
[CmdletBinding()]
param(
    [string]$Game = 'Palworld',
    [string]$Mod,
    [string]$BuildDirectory,
    [string]$InstallDirectory,
    [string]$RuntimeDirectory
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'game.ps1')
$config = Get-GameProfile $root $Game
if ($config.delivery -ne 'existing-runtime') { throw "Existing-runtime update unsupported for $Game" }
if (!$Mod) {
    if ($config.mods.Count -ne 1) { throw 'Choose a mod with -Mod.' }
    $Mod = @($config.mods.Keys)[0]
}
if ($Mod -cnotin $config.mods.Keys) { throw "Unknown mod: $Mod" }
if (!$BuildDirectory) { $BuildDirectory = Join-Path $root $config.buildDirectory }
if (!$InstallDirectory) { $InstallDirectory = [Environment]::GetEnvironmentVariable("$($Game.ToUpperInvariant())_INSTALL_DIR") }
if (Get-Process -Name $config.processes -ErrorAction SilentlyContinue) {
    throw "Exit $Game and its servers completely before deployment."
}
if (-not $RuntimeDirectory) {
    if (-not $InstallDirectory) { throw 'Pass -InstallDirectory or the actual -RuntimeDirectory.' }
    $win64 = Join-Path $InstallDirectory $config.binaryDirectory
    if (Test-Path -LiteralPath (Join-Path $win64 'override.txt')) {
        throw 'override.txt redirects UE4SS. Pass the actual -RuntimeDirectory explicitly.'
    }
    $RuntimeDirectory = Join-Path $win64 'ue4ss'
}
$RuntimeDirectory = [IO.Path]::GetFullPath($RuntimeDirectory)
if (-not (Test-Path -LiteralPath (Join-Path $RuntimeDirectory 'UE4SS.dll') -PathType Leaf)) {
    throw 'An existing UE4SS installation is required. Install the compatible runtime and game adaptation first.'
}
$receipt = Join-Path $BuildDirectory "deployment-$Mod.json"
$legacy = !(Test-Path -LiteralPath $receipt) -and $Game -ceq 'Palworld' -and $Mod -ceq 'PalworldEditor'
if ($legacy) {
    $receipt = Join-Path $BuildDirectory 'deployment-build.json'
}
$info = Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json
if (($info.game -cne $Game -and !($legacy -and !$info.game)) -or
    [IO.Path]::GetFileName($info.modDll) -ine "$Mod.dll" -or
    [IO.Path]::GetFileName($info.runtimeDll) -ine 'UE4SS.dll') {
    throw "Wrong deployment build for $Game / $Mod."
}
$sources = @($info.runtimeDll, $info.modDll)
$destinations = @((Join-Path $RuntimeDirectory 'UE4SS.dll'),
    (Join-Path $RuntimeDirectory "Mods/$Mod/dlls/main.dll"))
# Open both inputs and destinations before changing either DLL, so missing/locked files fail early.
$inputs = @()
$outputs = @()
try {
    foreach ($source in $sources) {
        if (-not $source -or -not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Build both DLLs first: $source" }
        if ($destinations -contains [IO.Path]::GetFullPath($source)) { throw 'Build outputs must be separate from the installed DLLs.' }
        $inputs += [IO.File]::Open($source, 'Open', 'Read', 'Read')
        if ($inputs[-1].Length -eq 0) { throw "Empty build output: $source" }
    }
    foreach ($destination in $destinations) {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
        $outputs += [IO.File]::Open($destination, 'OpenOrCreate', 'Write', 'None')
    }
    for ($i = 0; $i -lt 2; $i++) {
        $outputs[$i].SetLength(0)
        $inputs[$i].CopyTo($outputs[$i])
        $outputs[$i].Flush($true)
    }
} catch {
    throw "Deployment failed. Keep the game closed; fix the error and redeploy both DLLs before launching. Cause: $_"
} finally {
    foreach ($stream in $outputs + $inputs) { $stream.Dispose() }
}
Write-Host "Updated UE4SS.dll and Mods/$Mod/dlls/main.dll in $RuntimeDirectory"
Write-Host "Enable $Mod in your existing mod configuration, then verify the UE4SS log and GUI."
