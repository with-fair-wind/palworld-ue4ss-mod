#Requires -Version 7.0
[CmdletBinding()]
param([switch]$Update, [switch]$VerifyOnly, [string]$Ref = 'main', [string]$Game = 'Palworld')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'dependencies.ps1')
. (Join-Path $PSScriptRoot 'game.ps1')
$root = Split-Path $PSScriptRoot -Parent
$gameProfile = Get-GameProfile $root $Game
if ($gameProfile.dependency -eq 'gitlink') {
    if ($Update -or $PSBoundParameters.ContainsKey('Ref')) { throw "This game uses the repository's tested gitlink." }
    Sync-GameGitlink $root $gameProfile.source -VerifyOnly:$VerifyOnly | Write-Host
    return
}
if ($gameProfile.commit) {
    if ($PSBoundParameters.ContainsKey('Ref')) { throw 'Change the pinned commit in game.json first.' }
    $Ref = $gameProfile.commit
}
$directory = Join-Path $root $gameProfile.source
if ([string]::IsNullOrWhiteSpace($Ref) -or $Ref.StartsWith('-')) { throw 'Specify a branch, tag, or commit.' }
if ($VerifyOnly) {
    $commit = Get-DependencyCommit $directory
    if ($gameProfile.commit -and $gameProfile.commit -cne $commit) { throw 'Wrong checkout revision.' }
    return
}
$created = -not (Test-Path -LiteralPath $directory)
if (-not (Test-Path -LiteralPath $directory)) {
    Invoke-DependencyGit @('clone', '--no-checkout', '--', 'https://github.com/UE4SS-RE/RE-UE4SS.git', $directory) | Out-Host
} else {
    Assert-DependencyClean $directory
}
if ($created -or $Update) {
    Invoke-DependencyGit @('-C', $directory, 'fetch', 'origin', $Ref) | Out-Host
    $commit = Invoke-DependencyGit @('-C', $directory, 'rev-list', '-n', '1', 'FETCH_HEAD')
} else {
    if ($PSBoundParameters.ContainsKey('Ref')) { throw '-Ref requires -Update for an existing checkout.' }
    $commit = Invoke-DependencyGit @('-C', $directory, 'rev-parse', 'HEAD')
}
if ($gameProfile.commit -and $commit -cne $gameProfile.commit) {
    throw 'Checkout differs from game.json. Use setup -Update to synchronize explicitly.'
}
Sync-DependencyCommit $directory $commit
Write-Host "UE4SS ready: $commit. After an update, use a new build directory."
