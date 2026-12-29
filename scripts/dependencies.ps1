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
        'test ! -f "$(git rev-parse --git-path objects/info/alternates)" && test -z "$(git status --porcelain --untracked-files=all)"') | Out-Null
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
function Get-DependencyRevisions([string]$Directory) {
    $status = @(Invoke-DependencyGit @('-C',$Directory,'submodule','status','--recursive'))
    if (!$status.Count -or ($status | Where-Object { $_ -cnotmatch '^ [0-9a-f]{40} ' })) {
        throw 'Missing or mismatched recursive UE4SS submodules.'
    }
    # git describe suffixes vary between otherwise identical clones.
    return $status -replace ' \(.*\)$',''
}

function Get-DependencyCommit {
    param([string]$Directory)
    if (!(Test-Path -LiteralPath "$Directory/.git" -PathType Container)) { throw 'Initialize UE4SS with mod.ps1 setup.' }
    if ((Invoke-DependencyGit @('-C',$Directory,'remote','get-url','origin')) -ine 'https://github.com/UE4SS-RE/RE-UE4SS.git') {
        throw 'Unexpected UE4SS origin.'
    }
    $actual = Invoke-DependencyGit @('-C', $directory, 'rev-parse', 'HEAD')
    Assert-DependencyClean $directory
    if (Test-Path -LiteralPath "$Directory/.git/objects/info/alternates") { throw 'External object store.' }
    Get-DependencyRevisions $Directory | Out-Null
    return $actual.Trim()
}

# Local clones have independent refs and no alternates. Never copy a working tree.
function Copy-DependencyObjects([string]$Seed, [string]$Directory, [string]$Commit) {
    if ((Get-DependencyCommit $Seed) -cne $Commit) { throw "Expected a clean UE4SS seed at $Commit." }
    $modules = Invoke-DependencyGit @('-C',$Seed,'submodule','status','--recursive')
    $sources = [ordered]@{ '.'=$Commit }
    foreach ($line in $modules) {
        if ($line -cnotmatch '^ ([0-9a-f]{40}) ([\w.-]+(?:/[\w.-]+)*)(?: |$)' -or
            $Matches[2].Split('/') -contains '..') { throw "Invalid submodule path: $line" }
        $sources.Add($Matches[2],$Matches[1])
    }
    foreach ($path in $sources.Keys) {
        $src = Join-Path $Seed $path
        $dst = [IO.Path]::GetFullPath((Join-Path $Directory $path))
        $url = Invoke-DependencyGit @('-C',$src,'remote','get-url','origin')
        $store = Invoke-DependencyGit @('-C',$src,'rev-parse','--absolute-git-dir')
        if ((Test-Path -LiteralPath "$store/objects/info/alternates") -or
            (Test-Path -LiteralPath "$store/shallow")) { throw "Incomplete seed: $src" }
        Invoke-DependencyGit @('clone','--local','--no-checkout','--',$src,$dst) | Out-Host
        Invoke-DependencyGit @('-C',$dst,'remote','set-url','origin',$url) | Out-Host
        Invoke-DependencyGit @('-C',$dst,'checkout','--detach',$sources[$path]) | Out-Host
        Invoke-DependencyGit @('-C',$dst,'submodule','init') | Out-Host
        Invoke-DependencyGit @('-C',$dst,'fsck','--connectivity-only','--no-dangling') | Out-Host
    }
}

function Initialize-Dependency {
    param([string]$Root, [System.Collections.IDictionary]$Profile, [string]$SeedDirectory,
          [switch]$Update, [string]$Ref)
    if ($Ref -and $Ref -cne $Profile.commit) { throw 'Change the full commit in game.json first.' }
    $revision = $Profile.commit
    $directory = Join-Path $root $Profile.source
    $origin = 'https://github.com/UE4SS-RE/RE-UE4SS.git'
    foreach ($path in "$root/build","$root/build/dependencies",$directory) {
        if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing redirected dependency path: $path"
        }
    }
    if (Test-Path -LiteralPath $directory) {
        if ($SeedDirectory) { throw 'A seed requires a new checkout.' }
        if (!(Test-Path -LiteralPath "$directory/.git" -PathType Container)) { throw 'Expected an independent checkout.' }
        if (!$Update) {
            if ((Get-DependencyCommit $directory) -cne $revision) { throw 'Lock mismatch. Run setup -Update.' }
            return
        }
        Assert-DependencyClean $directory
    } else {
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
}
