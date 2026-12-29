#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$BuildDirectory,
    [string[]]$Target = @('game-mods'),
    [string[]]$CMakeArguments = @(),
    [ValidateRange(1,64)][int]$Jobs = 4,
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
if ($commit -cne $gameProfile.commit) { throw 'Lock mismatch. Run setup -Update.' }
Write-Host "Building against UE4SS $commit"
if ($PreflightOnly) { return }
if (-not $BuildDirectory) { $BuildDirectory = Join-Path $root $gameProfile.buildDirectory }
$BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory)
Assert-BuildCache -BuildDirectory $BuildDirectory
Push-Location $root
try {
    $testing = $Test -or ($Target -like 'package-*') -or ($Target -contains 'game-check')
    Invoke-GameConfigure -Game $Game -BuildDirectory $BuildDirectory -Extra $CMakeArguments -Testing:$testing
    if ($ConfigureOnly) { return }
    Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target $Target -Test:$Test
} finally { Pop-Location }
