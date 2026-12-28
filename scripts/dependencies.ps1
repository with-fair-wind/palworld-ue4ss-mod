#Requires -Version 7.0
# Shared dependency operations. Never discard local work or advance submodules independently.
function Invoke-DependencyGit {
    param([string[]]$Arguments)
    # Native Git plumbing needs neither MSYS path translation nor a Bash process.
    if ($Arguments[0] -eq '-C' -and $Arguments[2] -in 'rev-parse','ls-files','status') {
        $output = & git.exe @Arguments
        if ($LASTEXITCODE -ne 0) { throw "git failed: $($Arguments -join ' ')" }
        return $output
    }
    $git = (Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $gitRoot = Split-Path (Split-Path (Split-Path (& $git --exec-path) -Parent) -Parent) -Parent
    $oldPath = $env:PATH
    $oldLocale = $env:LC_ALL
    try {
        # Git for Windows submodule scripts require its bundled Unix utilities.
        $unixTools = Join-Path $gitRoot 'usr/bin'
        if (Test-Path -LiteralPath $unixTools) { $env:PATH = "$unixTools;$gitRoot/mingw64/bin;$oldPath" }
        $env:LC_ALL = 'C'
        $bash = Join-Path $gitRoot 'bin/bash.exe'
        if (Test-Path -LiteralPath $bash) {
            $output = & $bash --noprofile --norc -c 'export PATH="/mingw64/bin:/usr/bin:$PATH"; exec git -c url.https://github.com/.insteadOf=git@github.com: "$@"' dependency-git @Arguments
        } else {
            $output = & $git -c 'url.https://github.com/.insteadOf=git@github.com:' @Arguments
        }
    } finally {
        $env:PATH = $oldPath
        $env:LC_ALL = $oldLocale
    }
    if ($LASTEXITCODE -ne 0) { throw "git failed: $($Arguments -join ' ')" }
    return $output
}
function Assert-DependencyClean {
    param([string]$Directory)
    $status = Invoke-DependencyGit @('-C', $Directory, 'status', '--porcelain', '--untracked-files=all', '--ignore-submodules=none')
    if ($status) { throw 'RE-UE4SS has local changes or changed submodules; preserve them before synchronizing.' }
    Invoke-DependencyGit @('-C', $Directory, 'submodule', 'foreach', '--quiet', '--recursive',
        'test -z "$(git status --porcelain --untracked-files=all)"') | Out-Null
}
function Sync-DependencyCommit {
    param([string]$Directory, [string]$Commit)
    Invoke-DependencyGit @('-C', $Directory, 'checkout', '--detach', $Commit) | Out-Host
    Invoke-DependencyGit @('-C', $Directory, 'submodule', 'sync', '--recursive') | Out-Host
    Invoke-DependencyGit @('-C', $Directory, 'submodule', 'update', '--init', '--recursive') | Out-Host
    $status = Invoke-DependencyGit @('-C', $Directory, 'submodule', 'status', '--recursive')
    if ($status | Where-Object { $_ -match '^[+U-]' }) { throw 'Submodules do not match the selected commit.' }
    Assert-DependencyClean $Directory
}
function Get-DependencyCommit {
    param([string]$Directory)
    if (-not (Test-Path -LiteralPath (Join-Path $Directory '.git'))) { throw 'Initialize UE4SS with setup.ps1.' }
    $actual = Invoke-DependencyGit @('-C', $directory, 'rev-parse', 'HEAD')
    Assert-DependencyClean $directory
    $status = Invoke-DependencyGit @('-C', $directory, 'submodule', 'status', '--recursive')
    if ($status | Where-Object { $_ -match '^[+U-]' }) { throw 'Initialize matching submodules with setup.ps1.' }
    return $actual.Trim()
}

function Assert-GitlinkClean {
    param([string]$Directory, [switch]$VerifyOnly)
    if (-not (Test-Path -LiteralPath "$Directory/.git")) {
        if ((Test-Path -LiteralPath $Directory) -and
            @(Get-ChildItem -LiteralPath $Directory -Force).Count -gt 0) {
            throw "Dependency directory is not an initialized submodule and is not empty: $Directory"
        }
        if ($VerifyOnly) { throw "Dependency is not initialized: $Directory" }
        return
    }

    $alternate = Invoke-DependencyGit @('-C', $Directory, 'rev-parse', '--git-path', 'objects/info/alternates')
    if (-not [IO.Path]::IsPathRooted($alternate)) { $alternate = Join-Path $Directory $alternate }
    if (Test-Path -LiteralPath $alternate) { throw "Dependency uses an external object store: $Directory" }
    $changes = @(Invoke-DependencyGit @('-C', $Directory, 'status', '--porcelain=v1', '--untracked-files=all', '--ignore-submodules=all'))
    if ($changes.Count -gt 0) {
        throw "Dirty dependency preserved; commit or move your changes before setup: $Directory`n$($changes -join "`n")"
    }
    foreach ($entry in @(Invoke-DependencyGit @('-C', $Directory, 'ls-files', '--stage'))) {
        if ($entry -match '^160000 [0-9a-f]{40} 0\t(.+)$') {
            Assert-GitlinkClean (Join-Path $Directory $Matches[1]) -VerifyOnly:$VerifyOnly
        }
    }
}

function Sync-GameGitlink([string]$Root, [string]$Source, [switch]$VerifyOnly) {
    $gitlink = @(Invoke-DependencyGit @('-C', $Root, 'ls-files', '--stage', '--', $Source))
    if ($gitlink.Count -ne 1 -or $gitlink[0] -notmatch ('^160000 ([0-9a-f]{40}) 0\t' + [regex]::Escape($Source) + '$')) {
        throw 'The parent repository must record RE-UE4SS as one stage-0 Git submodule.'
    }
    $expectedCommit = $Matches[1]
    Assert-GitlinkClean (Join-Path $Root $Source) -VerifyOnly:$VerifyOnly

    # Upstream SSH URLs use HTTPS for this invocation only; pins come from gitlinks.
    if (-not $VerifyOnly) { Invoke-DependencyGit @('-C', $Root,
        '-c', 'url.https://github.com/.insteadOf=ssh://git@github.com/',
        'submodule', 'update', '--init', '--recursive', '--', $Source
    ) | Write-Host }

    $actualCommit = Invoke-DependencyGit @('-C', (Join-Path $Root $Source), 'rev-parse', 'HEAD')
    if ($actualCommit -ne $expectedCommit) {
        throw "RE-UE4SS HEAD does not match parent gitlink: $expectedCommit"
    }
    $states = @(Invoke-DependencyGit @('-C', $Root, 'submodule', 'status', '--recursive', '--', $Source))
    if ($states.Count -eq 0 -or @($states | Where-Object { $_ -notmatch '^ [0-9a-f]{40} ' }).Count -gt 0) {
        throw "Recursive submodules do not match their recorded gitlinks:`n$($states -join "`n")"
    }
    return $states
}
