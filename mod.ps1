#Requires -Version 7.0
<#
.SYNOPSIS
Build and deliver UE4SS C++ mods. Run without arguments to list profiles.
#>
[CmdletBinding()]
param(
    [Parameter(Position=0)]
    [ValidateSet('list','new','add','setup','build','test','package','clean','deploy','install','restore')]
    [string]$Action = 'list',
    [string]$Game = 'Palworld',
    [string]$Mod,
    [string]$BuildDirectory,
    [ValidateRange(1,64)][int]$Jobs = 4,
    [switch]$Update,
    [switch]$Migrate,
    [string]$SeedDirectory,
    [string]$Ref,
    [switch]$Runtime,
    [switch]$Apply,
    [string]$InstallDirectory,
    [string]$RuntimeDirectory,
    [string]$Receipt
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. "$root/scripts/game.ps1"

if ($Action -eq 'list') {
    Get-ChildItem "$root/game-configs/*/game.json" -File | ForEach-Object {
        $id = $_.Directory.Name
        $config = Get-GameProfile $root $id
        [pscustomobject]@{ Game=$id; Mods=$config.mods.Keys -join ', '; Build=$config.buildDirectory; Delivery=$config.delivery }
    }
    return
}

Assert-FrameworkName $Game
if ($Apply -and $Action -ne 'clean') { throw '-Apply requires clean.' }
if ($Runtime -and $Action -ne 'package') { throw '-Runtime is only for package.' }
if (($Ref -or $Update -or $Migrate -or $SeedDirectory) -and $Action -ne 'setup') { throw 'Dependency options require setup.' }
if ($Action -in 'new','add') {
    New-GameProfile $root $Game $Mod -Add:($Action -eq 'add')
    return
}
$config = Get-GameProfile $root $Game
if ($Mod -and $Mod -cnotin $config.mods.Keys) { throw "$Mod does not belong to $Game." }
if ($Action -eq 'clean') {
    if ($BuildDirectory) { throw 'Clean only supports the buildDirectory in game.json.' }
    $options = @{ Game=$Game; Clean=$true; Apply=$Apply }
    if ($Mod) { $options.Mod = $Mod }
    & "$root/scripts/package.ps1" @options
    return
}
if ($Action -eq 'setup') {
    $options = @{ Game=$Game; Update=$Update; Migrate=$Migrate; SeedDirectory=$SeedDirectory }
    if ($Ref) { $options.Ref = $Ref }
    & "$root/scripts/setup.ps1" @options
    return
}
if (!$BuildDirectory) { $BuildDirectory = Join-Path $root $config.buildDirectory }
$BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory)
$provider = Join-Path $root "game-configs/$Game/scripts"
$verified = $config.delivery -eq 'verified-runtime'

if ($Action -in 'build','test','package') {
    if ($Runtime -and (!$verified -or $Mod)) { throw 'Runtime packages require a supported game and include the entire profile.' }
    $target = if ($Mod) { $Mod } else { 'game-mods' }
    if ($Action -eq 'package') {
        $target = if ($Runtime) { 'package-runtime' } elseif ($Mod) { "package-$Mod" } else { 'package-mod' }
        if ($verified) {
            # The provider checks source and artifact hashes before issuing a receipt.
            & "$provider/build.ps1" -BuildDirectory $BuildDirectory -Jobs $Jobs
            . "$root/scripts/toolchain.ps1"
            Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target $target
            return
        }
    }
    & "$root/scripts/build.ps1" -Game $Game -BuildDirectory $BuildDirectory -Jobs $Jobs -Target $target -Test:($Action -eq 'test')
    return
}

# No game writes are reachable above this point.
if ($Action -ne 'restore' -and $Receipt) { throw 'Use restore -Receipt <receipt.json>.' }
if ($verified) {
    if ($RuntimeDirectory -or $Mod) { throw 'Verified delivery operates on the whole game installation.' }
    if ($Action -eq 'restore') {
        if (!$Receipt -or $InstallDirectory) { throw 'Use restore -Receipt <receipt.json>.' }
        & "$provider/deploy.ps1" -Restore $Receipt
    } else {
        if (!$InstallDirectory) { throw 'Specify -InstallDirectory.' }
        & "$provider/deploy.ps1" -InitialInstall:($Action -eq 'install') -InstallDirectory $InstallDirectory -BuildDirectory $BuildDirectory
    }
} elseif ($Action -eq 'deploy' -and $config.delivery -eq 'existing-runtime') {
    & "$root/scripts/deploy.ps1" -Game $Game -Mod $Mod -BuildDirectory $BuildDirectory -InstallDirectory $InstallDirectory -RuntimeDirectory $RuntimeDirectory
} else {
    throw "$Game does not support $Action."
}
