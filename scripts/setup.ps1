#Requires -Version 7.0
[CmdletBinding()]
param([string]$SeedDirectory, [switch]$Update, [switch]$VerifyOnly, [string]$Ref, [string]$Game = 'Palworld')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/dependencies.ps1"
. "$PSScriptRoot/game.ps1"
$root = Split-Path $PSScriptRoot -Parent
$gameProfile = Get-GameProfile $root $Game
if ($Ref -and $Ref -cne $gameProfile.commit) { throw 'Change the full commit in game.json first.' }
$revision = $gameProfile.commit
$directory = Join-Path $root $gameProfile.source
$origin = 'https://github.com/UE4SS-RE/RE-UE4SS.git'
foreach ($path in "$root/build","$root/build/dependencies",$directory) {
    if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing redirected dependency path: $path"
    }
}
if (Test-Path -LiteralPath $directory) {
    if ($SeedDirectory) { throw 'A seed requires a new checkout.' }
    if (!(Test-Path -LiteralPath "$directory/.git" -PathType Container)) { throw 'Expected an independent checkout.' }
    if (!$Update -or $VerifyOnly) {
        if ((Get-DependencyCommit $directory) -cne $revision) { throw 'Lock mismatch. Run setup -Update.' }
        return
    }
    Assert-DependencyClean $directory
} else {
    if ($VerifyOnly) { throw "Missing checkout: $directory" }
    $candidates = @(Get-ChildItem -LiteralPath "$root/build/dependencies" -Directory -ErrorAction SilentlyContinue |
        Where-Object { !$_.LinkType -and (Test-Path -LiteralPath "$($_.FullName)/.git" -PathType Container) })
    if (!$SeedDirectory) {
        foreach ($candidate in $candidates) {
            if ((git -C $candidate.FullName rev-parse HEAD) -ceq $revision -and
                (git -C $candidate.FullName remote get-url origin) -eq $origin) {
                try { $null = Get-DependencyCommit $candidate.FullName }
                catch { Write-Verbose "Skipping unavailable seed: $candidate"; continue }
                $SeedDirectory = $candidate.FullName
                break
            }
        }
    }
    if ($SeedDirectory) {
        Copy-DependencyObjects ([IO.Path]::GetFullPath($SeedDirectory)) $directory $revision
        Sync-DependencyCommit $directory $revision
        return
    }
    Invoke-DependencyGit @('clone', '--no-checkout', '--', $origin, $directory) | Out-Host
}

if ((git -C $directory cat-file -t $revision 2>$null) -cne 'commit') {
    Invoke-DependencyGit @('-C',$directory,'fetch','origin',$revision) | Out-Host
}
Sync-DependencyCommit $directory $revision
Write-Host "UE4SS ready: $revision"
