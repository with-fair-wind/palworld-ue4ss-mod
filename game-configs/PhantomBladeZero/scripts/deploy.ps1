#Requires -Version 7.0
<#
.SYNOPSIS
Update the DLL pair, install the full runtime with -InitialInstall, or restore a backup.
.DESCRIPTION
InstallDirectory is the game root containing platform/steam/PBZ.exe. Exit PBZ first.
Backups remain in this repository's build/deploy-backups. Restore accepts its receipt.json.
File preflight and verified rollback do not guarantee atomicity across files or power loss.
#>
[CmdletBinding(DefaultParameterSetName='Deploy')]
param(
    [Parameter(Mandatory, ParameterSetName='Deploy')][string]$InstallDirectory,
    [Parameter(ParameterSetName='Deploy')][string]$BuildDirectory,
    [Parameter(ParameterSetName='Deploy')][switch]$InitialInstall,
    [Parameter(Mandatory, ParameterSetName='Restore')][string]$Restore
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'runtime.ps1')
# Propagate failures through mod.ps1 as well as direct script invocation.
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$receipt = Invoke-PBZDelivery -Root $root -InstallDirectory $InstallDirectory -BuildDirectory $BuildDirectory `
    -InitialInstall:$InitialInstall -Restore $Restore
Write-Host "Completed. Recovery receipt: $receipt"
