#Requires -Version 7.0
[CmdletBinding()]
param([switch]$Migrate, [string]$SeedDirectory, [switch]$Update, [switch]$VerifyOnly, [string]$Ref = 'main', [string]$Game = 'Palworld')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'dependencies.ps1')
. (Join-Path $PSScriptRoot 'game.ps1')
$root = Split-Path $PSScriptRoot -Parent
$gameProfile = Get-GameProfile $root $Game
if ($Migrate) {
    if ($Game -cne 'Palworld' -or $gameProfile.source -cne 'build/dependencies/Palworld' -or
        $Update -or $VerifyOnly -or $SeedDirectory -or $PSBoundParameters.ContainsKey('Ref')) {
        throw 'Use setup -Game Palworld -Migrate alone.'
    }
    Move-LegacyCheckout $root
    return
}
if ($gameProfile.dependency -eq 'gitlink') {
    if ($Update -or $SeedDirectory -or $PSBoundParameters.ContainsKey('Ref')) { throw "This game uses the repository's tested gitlink." }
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
$origin = 'https://github.com/UE4SS-RE/RE-UE4SS.git'
if ($SeedDirectory -and (!$created -or $Ref -cnotmatch '^[0-9a-f]{40}$')) { throw 'A seed requires a new checkout and a full commit.' }
if ($created) {
    if ($Game -eq 'Palworld' -and (Test-Path -LiteralPath "$root/RE-UE4SS")) { throw 'Run mod.ps1 setup -Migrate first.' }
    $candidates = @(Get-ChildItem -LiteralPath "$root/build/dependencies" -Directory -ErrorAction SilentlyContinue |
        Where-Object { !$_.LinkType -and (Test-Path -LiteralPath "$($_.FullName)/.git" -PathType Container) })
    $revision = $Ref
    if ($candidates.Count -and $Ref -ceq 'main') {
        # Never substitute a stale local branch for upstream main.
        $tip = Invoke-DependencyGit @('ls-remote','--exit-code',$origin,'refs/heads/main')
        $revision = ($tip -split '\s+')[0]
    }
    if (!$SeedDirectory -and $revision -cmatch '^[0-9a-f]{40}$') {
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
        Copy-DependencyObjects ([IO.Path]::GetFullPath($SeedDirectory)) $directory $revision $origin
        Sync-DependencyCommit $directory $revision
        return
    }
    Invoke-DependencyGit @('clone', '--no-checkout', '--', $origin, $directory) | Out-Host
} else {
    Assert-DependencyClean $directory
}
if ($created -or $Update) {
    if ($Ref -cmatch '^[0-9a-f]{40}$' -and (git -C $directory cat-file -t $Ref 2>$null) -ceq 'commit') {
        $commit = $Ref
    } else {
        Invoke-DependencyGit @('-C', $directory, 'fetch', 'origin', $Ref) | Out-Host
        $commit = Invoke-DependencyGit @('-C', $directory, 'rev-list', '-n', '1', 'FETCH_HEAD')
    }
} else {
    if ($PSBoundParameters.ContainsKey('Ref')) { throw '-Ref requires -Update for an existing checkout.' }
    $commit = Invoke-DependencyGit @('-C', $directory, 'rev-parse', 'HEAD')
}
if ($gameProfile.commit -and $commit -cne $gameProfile.commit) {
    throw 'Checkout differs from game.json. Use setup -Update to synchronize explicitly.'
}
Sync-DependencyCommit $directory $commit
Write-Host "UE4SS ready: $commit. After an update, use a new build directory."
