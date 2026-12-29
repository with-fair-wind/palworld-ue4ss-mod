#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$BuildDirectory,
    [string[]]$Target = @('game-mods'),
    [ValidateRange(1,64)][int]$Jobs = 4,
    [switch]$Test,
    [string]$Game = 'Palworld'
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/game.ps1"
. "$PSScriptRoot/dependencies.ps1"

function Initialize-BuildToolchain {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) { throw 'Visual Studio Installer/vswhere.exe is missing.' }
    $installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'Install Visual Studio Desktop development with C++.' }
    & (Join-Path $installation 'Common7/Tools/Launch-VsDevShell.ps1') -Arch amd64 -HostArch amd64 -SkipAutomaticLocation
    foreach ($name in @('cmake', 'ninja', 'ml64', 'link', 'rc', 'mt', 'cargo', 'rustc')) {
        if (-not (Get-Command $name -CommandType Application -ErrorAction SilentlyContinue)) { throw "Missing required tool: $name" }
    }
    $compiler = 'cl'
    if (-not (Get-Command $compiler -CommandType Application -ErrorAction SilentlyContinue)) { throw "Missing compiler: $compiler" }
    $cmakeVersion = & cmake --version
    if ($LASTEXITCODE -ne 0 -or $cmakeVersion[0] -notmatch 'cmake version (\d+\.\d+\.\d+)' -or [version]$Matches[1] -lt [version]'3.26.0') {
        throw 'CMake 3.26 or newer is required.'
    }
    if (-not $env:WindowsSdkDir -or -not $env:WindowsSDKVersion -or
        -not (Test-Path (Join-Path $env:WindowsSdkDir "Include/$($env:WindowsSDKVersion.TrimEnd('\'))/um/Windows.h"))) {
        throw 'Windows SDK headers are unavailable.'
    }
    if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') { throw 'Visual Studio did not activate the x64 target environment.' }
    Write-Host 'Toolchain ready: MSVC x64'
}

function Assert-BuildCache {
    param([string]$BuildDirectory)
    $cachePath = Join-Path $BuildDirectory 'CMakeCache.txt'
    if (-not (Test-Path -LiteralPath $cachePath)) { return }
    $cache = Get-Content -LiteralPath $cachePath -Raw
    $compiler = 'cl.exe'
    foreach ($language in @('C', 'CXX')) {
        $pattern = '(?m)^CMAKE_' + $language + '_COMPILER:[^=]+=(.+)\r?$'
        if ($cache -notmatch $pattern -or
            [IO.Path]::GetFileName($Matches[1].Trim()) -ine $compiler) {
            throw "Existing cache uses a different or unknown $language compiler. Choose a new BuildDirectory."
        }
    }
}

function Invoke-BuildCommand {
    param([Parameter(Mandatory)][string]$Command, [string[]]$Arguments = @())
    $git = (Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $gitRoot = Split-Path (Split-Path (Split-Path (& $git --exec-path) -Parent) -Parent) -Parent
    $bash = Join-Path $gitRoot 'bin/bash.exe'
    if (-not (Test-Path -LiteralPath $bash)) { throw 'Git for Windows Bash is required for CMake dependency operations.' }
    $link = (Get-Command link.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    if ($link -notmatch '[\\/]VC[\\/]Tools[\\/]MSVC[\\/]') {
        throw 'Activate the Visual Studio x64 toolchain before invoking build commands.'
    }
    # Preserve every VS/SDK tool directory and its ordering when crossing into MSYS.
    & $bash --noprofile --norc -c 'build_path=$(/usr/bin/cygpath -p -u "$1") || exit; shift; export PATH="$build_path:/mingw64/bin:/usr/bin"; export LC_ALL=C; exec "$@"' build-command $env:PATH $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE." }
}

# Both development and verified release builds use the same preset and target semantics.
function Invoke-GameConfigure {
    param([string]$Game, [string]$BuildDirectory, [switch]$Testing)
    $arguments = @('--preset', 'ninja-msvc-x64', '-B', $BuildDirectory) + "-DUE4SS_GAME=$Game"
    if ($Testing) { $arguments += '-DBUILD_TESTING=ON' }
    Invoke-BuildCommand -Command cmake -Arguments $arguments
}

function Invoke-GameBuild {
    param([string]$BuildDirectory, [int]$Jobs, [string[]]$Target, [switch]$Test)
    if ($Test) { $Target += 'game-check' }
    Invoke-BuildCommand -Command cmake -Arguments (@('--build', $BuildDirectory, '--parallel', "$Jobs", '--target') + $Target)
}

function Assert-MsvcDependencyPrefix {
    param([string]$BuildDirectory)
    $rules = Join-Path $BuildDirectory 'CMakeFiles/rules.ninja'
    $expectedFile = Join-Path $BuildDirectory 'CMakeFiles/MSVCShowIncludes/prefix.bin'
    if (-not (Test-Path -LiteralPath $rules) -or -not (Test-Path -LiteralPath $expectedFile)) {
        throw 'MSVC include prefix has not been verified. Preserve this cache and choose a fresh BuildDirectory.'
    }
    # Latin1 maps each byte to one character without changing localized compiler output.
    $bytes = [Text.Encoding]::Latin1
    $expected = $bytes.GetString([IO.File]::ReadAllBytes($expectedFile))
    $prefixes = [regex]::Matches($bytes.GetString([IO.File]::ReadAllBytes($rules)), '(?m)^msvc_deps_prefix = ([^\r\n]*)')
    if (-not $expected -or $prefixes.Count -eq 0) { throw 'Missing MSVC dependency prefix.' }
    foreach ($prefix in $prefixes) {
        if ($prefix.Groups[1].Value -cne $expected) {
            throw 'Ninja include prefix differs from the compiler bytes. Preserve this cache and choose a fresh BuildDirectory.'
        }
    }
}
function Assert-ModHeaderDependencies {
    param([string]$BuildDirectory, [hashtable]$Headers, [switch]$ExistingOnly)
    foreach ($object in $Headers.Keys) {
        if ($ExistingOnly -and -not (Test-Path -LiteralPath (Join-Path $BuildDirectory $object))) { continue }
        $dependencies = @(& ninja -C $BuildDirectory -t deps $object 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Cannot verify header dependencies: $object" }
        $text = ($dependencies -join "`n").Replace('\', '/').ToLowerInvariant()
        if ($text -notmatch '#deps [1-9][0-9]*') {
            throw "Header dependency tracking failed: $object. No build receipt will be issued."
        }
        foreach ($header in $Headers[$object]) {
            if ($text -notmatch ('(?m)^\s*(?:[^\r\n]*/)?' + [regex]::Escape($header) + '\r?$')) {
                throw "Missing header dependency for ${object}: $header"
            }
        }
    }
}
function Get-BuildSourceHashes {
    param([string]$Root)
    $hashes = [ordered]@{}
    foreach ($relative in Get-VerifiedBuildSources $Root) {
        $hashes[$relative] = (Get-FileHash -LiteralPath (Join-Path $Root $relative)).Hash.ToLowerInvariant()
    }
    return $hashes
}
function Assert-ReleaseCache([string]$BuildDirectory, [string]$CompilerPath, [string]$Commit) {
    $cachePath = Join-Path $BuildDirectory 'CMakeCache.txt'
    if (Test-Path -LiteralPath $cachePath) {
        $cache = Get-Content -LiteralPath $cachePath -Raw
        foreach ($entry in @{
            CMAKE_HOME_DIRECTORY = $root.Replace('\', '/')
            CMAKE_BUILD_TYPE = $triplet
            CMAKE_GENERATOR = 'Ninja'
            CONFIGURED_UE4SS_COMMIT = $Commit
        }.GetEnumerator()) {
            $pattern = '(?m)^' + $entry.Key + ':[^=]+=(.+)\r?$'
            if ($cache -notmatch $pattern -or $Matches[1].Trim().Replace('\', '/') -cne $entry.Value) { throw "Foreign or incompatible cache: $($entry.Key). Choose a fresh BuildDirectory." }
        }
        foreach ($language in @('C', 'CXX')) {
            $pattern = '(?m)^CMAKE_' + $language + '_COMPILER:[^=]+=(.+)\r?$'
            if ($cache -notmatch $pattern) { throw 'Cache compiler is missing.' }
            $cachedCompiler = $Matches[1].Trim()
            if ($cachedCompiler -ieq 'cl.exe') {
                # The preset stores a command name; CMake records its resolved tool separately.
                $cacheVersion = @()
                foreach ($part in @('MAJOR', 'MINOR', 'PATCH')) {
                    if ($cache -notmatch "(?m)^CMAKE_CACHE_$($part)_VERSION:INTERNAL=(\d+)\r?$") { throw 'Cache CMake version is missing.' }
                    $cacheVersion += $Matches[1]
                }
                $compilerRecord = Join-Path $BuildDirectory "CMakeFiles/$($cacheVersion -join '.')/CMake${language}Compiler.cmake"
                $record = Get-Content -LiteralPath $compilerRecord -Raw
                $recordPattern = '(?m)^set\(CMAKE_' + $language + '_COMPILER "([^"]+)"\)'
                if ($record -notmatch $recordPattern) { throw 'Resolved cache compiler is missing.' }
                $cachedCompiler = $Matches[1]
            }
            if ([IO.Path]::GetFullPath($cachedCompiler) -ine [IO.Path]::GetFullPath($compilerPath)) { throw 'Cache compiler differs from selected Visual Studio installation.' }
        }
    }
}

$root = Split-Path $PSScriptRoot -Parent
$config = Get-GameProfile $root $Game
if (!$BuildDirectory) { $BuildDirectory = Join-Path $root $config.buildDirectory }
$BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory).TrimEnd('\','/')
$triplet = 'Game__Shipping__Win64'
$source = Join-Path $root $config.source
$packaging = [bool]($Target -like 'package-*')
$verify = $packaging -and $config.delivery -eq 'verified-runtime'
if ($verify) {
    . "$PSScriptRoot/providers/$Game.ps1"
    $buildRoot = Join-Path $root 'build'
    if (!$BuildDirectory.StartsWith($buildRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Verified builds must be inside build/.'
    }
    $receipt = Join-Path $BuildDirectory 'build-info.json'
    Assert-VerifiedPaths @($BuildDirectory, $receipt)
    if (Test-Path -LiteralPath $receipt) { Remove-Item -LiteralPath $receipt -Force }
}

Push-Location $root
try {
    Initialize-BuildToolchain
    Assert-BuildCache $BuildDirectory
    if ($verify) {
        if ((Get-DependencyCommit $source) -cne $config.commit) { throw 'Wrong dependency revision.' }
        $inputs = Get-VerifiedProfile $root
        $nested = @(Get-DependencyRevisions $source)
        $sourceHashes = Get-BuildSourceHashes $root
        $compilerPath = (Get-Command cl.exe -CommandType Application | Select-Object -First 1).Source
        $compilerVersion = (Get-Item -LiteralPath $compilerPath).VersionInfo.FileVersion
        if ($compilerPath -notmatch '[\\/]VC[\\/]Tools[\\/]MSVC[\\/]' -or
            $compilerPath -notmatch '[\\/]Hostx64[\\/]x64[\\/]cl.exe$') { throw 'MSVC x64 compiler required.' }
        Assert-ReleaseCache $BuildDirectory $compilerPath $config.commit
        $headers = @{}
        foreach ($name in $config.mods.Keys) {
            $path = Join-Path $root "mods/$name/header-dependencies.psd1"
            if (Test-Path -LiteralPath $path) { $headers += Import-PowerShellDataFile -LiteralPath $path }
        }
        if (Test-Path -LiteralPath "$BuildDirectory/build.ninja") {
            Assert-MsvcDependencyPrefix $BuildDirectory
            Assert-ModHeaderDependencies $BuildDirectory $headers -ExistingOnly
        }
    }

    Invoke-GameConfigure -Game $Game -BuildDirectory $BuildDirectory -Testing:($Test -or $packaging)
    if (!$verify) {
        Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target $Target -Test:$Test
        return
    }

    # Issue a receipt only for the exact tree and DLLs that were compiled and tested.
    Assert-MsvcDependencyPrefix $BuildDirectory
    Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target UE4SS,proxy,game-mods -Test
    foreach ($name in $config.mods.Keys) {
        $objects = @(Get-Content -LiteralPath "$BuildDirectory/objects-$name.txt" | Where-Object { $_ })
        if (!$objects.Count) { throw "Missing object list: $name" }
        foreach ($object in $objects) {
            $key = [IO.Path]::GetRelativePath($BuildDirectory,$object).Replace('\','/')
            if (!$headers.ContainsKey($key)) { $headers[$key] = @() }
        }
    }
    Assert-ModHeaderDependencies $BuildDirectory $headers
    if ((Get-DependencyCommit $source) -cne $config.commit -or
        (@(Get-DependencyRevisions $source) -join "`n") -cne ($nested -join "`n") -or
        ((Get-VerifiedProfile $root) | ConvertTo-Json -Depth 8 -Compress) -cne ($inputs | ConvertTo-Json -Depth 8 -Compress) -or
        ((Get-BuildSourceHashes $root) | ConvertTo-Json -Compress) -cne ($sourceHashes | ConvertTo-Json -Compress)) {
        throw 'Release inputs changed during compilation.'
    }
    $artifacts = @()
    foreach ($name in $inputs.artifactNames) {
        $relative = "$triplet/bin/$name"
        $file = Join-Path $BuildDirectory $relative
        if (-not (Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -eq 0) { throw "Missing build artifact: $relative" }
        $artifacts += [ordered]@{ path=$relative; sha256=(Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant() }
    }
    $info = [ordered]@{
        schemaVersion=1; purpose=$inputs.purpose; status='success'; completedUtc=[DateTime]::UtcNow.ToString('o')
        ue4ssCommit=$inputs.ue4ssCommit; recursiveSubmodules=$nested
        profileManifestSha256=$inputs.profileManifestSha256; configSha256=$inputs.configSha256
        triplet=$triplet; msvcDependencyPrefixSha256=(Get-FileHash -LiteralPath (Join-Path $BuildDirectory 'CMakeFiles/MSVCShowIncludes/prefix.bin')).Hash.ToLowerInvariant(); headerDependencies='verified'
        toolchain=[ordered]@{ compiler='MSVC'; compilerPath=$compilerPath; compilerVersion=$compilerVersion; architecture='x64'; windowsSdk=$env:WindowsSDKVersion.TrimEnd('\'); cmake=(& cmake --version)[0]; ninja=(& ninja --version); rustc=(& rustc --version); cargo=(& cargo --version) }
        sourceFiles=$sourceHashes; artifacts=$artifacts
    }
    $info | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $receipt -Encoding utf8NoBOM
    Write-Host "Build complete: $receipt"
    Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target $Target
} catch {
    if ($verify -and (Test-Path -LiteralPath $receipt)) { Remove-Item -LiteralPath $receipt -Force }
    throw
} finally { Pop-Location }
