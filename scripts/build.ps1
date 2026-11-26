#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$BuildDirectory,
    [string[]]$Target = @('game-mods'),
    [string[]]$CMakeArguments = @(),
    [switch]$ConfigureOnly,
    [switch]$PreflightOnly,
    [switch]$Test,
    [string]$Game = 'Palworld'
)
$ErrorActionPreference = 'Stop'


. (Join-Path $PSScriptRoot 'toolchain.ps1')
. (Join-Path $PSScriptRoot 'dependencies.ps1')
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'game.ps1')
$gameProfile = Get-GameProfile $root $Game
Initialize-BuildToolchain
$commit = Get-DependencyCommit -Directory (Join-Path $root $gameProfile.source)
Write-Host "Building against UE4SS $commit"
if ($PreflightOnly) { return }
if (-not $BuildDirectory) { $BuildDirectory = Join-Path $root $gameProfile.buildDirectory }
$BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory)
Assert-BuildCache -BuildDirectory $BuildDirectory
Push-Location $root
try {
    Invoke-BuildCommand -Command 'cmake' -Arguments (@('--preset', 'ninja-msvc-x64', '-B', $BuildDirectory, "-DUE4SS_GAME=$Game") + $CMakeArguments)
    if ($ConfigureOnly) { return }
    if ($Test) {
        $Target = @($Target) + @('format-check', 'game-tests')
    }
    Invoke-BuildCommand -Command 'cmake' -Arguments (@('--build', $BuildDirectory, '--target') + $Target)
    if ($Test) {
        Invoke-BuildCommand -Command 'ctest' -Arguments @('--test-dir', $BuildDirectory, '--output-on-failure')
    }
} finally { Pop-Location }
