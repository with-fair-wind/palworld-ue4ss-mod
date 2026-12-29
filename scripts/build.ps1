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
if ($gameProfile.delivery -eq 'verified-runtime' -and ($Target -like 'package-*')) {
    . "$PSScriptRoot/providers/$Game.ps1"
    $triplet = 'Game__Shipping__Win64'
    if (-not $BuildDirectory) { $BuildDirectory = Join-Path $root (Get-GameProfile $root $Game).buildDirectory }
    if (-not [IO.Path]::IsPathRooted($BuildDirectory)) { $BuildDirectory = Join-Path $root $BuildDirectory }
    $BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory).TrimEnd('\', '/')
    $buildRoot = [IO.Path]::GetFullPath((Join-Path $root 'build'))
    if (-not $BuildDirectory.StartsWith($buildRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'BuildDirectory must be a child of this repository build directory.'
    }
    $checkPath = $BuildDirectory
    while ($checkPath -and $checkPath.Length -ge $buildRoot.Length) {
        if ((Test-Path -LiteralPath $checkPath) -and ((Get-Item -LiteralPath $checkPath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Build path cannot contain a reparse point: $checkPath"
        }
        $checkPath = Split-Path $checkPath -Parent
    }
    $receipt = Join-Path $BuildDirectory 'build-info.json'
    # Every invocation invalidates an earlier receipt, including preflight/configure-only failures.
    if (Test-Path -LiteralPath $receipt) { Remove-Item -LiteralPath $receipt -Force }
    try {
        if ($Jobs -lt 1 -or $Jobs -gt 64) { throw 'Jobs must be between 1 and 64.' }
        & pwsh -NoProfile -File (Join-Path $root 'scripts/setup.ps1') -Game $Game -VerifyOnly
        if ($LASTEXITCODE -ne 0) { throw 'Dependency verification failed.' }
        $sourceHashes = Get-BuildSourceHashes -Root $root
        $inputs = Get-VerifiedProfile -Root $root
        $nested = @(Get-DependencyRevisions (Join-Path $root (Get-GameProfile $root $Game).source))
        if ($LASTEXITCODE -ne 0) { throw 'Cannot read nested source revisions.' }
        $inputJson = $inputs | ConvertTo-Json -Depth 8 -Compress
        Initialize-BuildToolchain
        $compilerPath = (Get-Command cl.exe -CommandType Application | Select-Object -First 1).Source
        $compilerVersion = (Get-Item -LiteralPath $compilerPath).VersionInfo.FileVersion
        if ($compilerPath -notmatch '[\\/]VC[\\/]Tools[\\/]MSVC[\\/]' -or $compilerPath -notmatch '[\\/]Hostx64[\\/]x64[\\/]cl.exe$') { throw 'MSVC x64 compiler required; Clang is unsupported.' }
        $git = (Get-Command git.exe -CommandType Application | Select-Object -First 1).Source
        $bashPath = Join-Path (Split-Path (Split-Path (Split-Path (& $git --exec-path) -Parent) -Parent) -Parent) 'bin/bash.exe'
        if (-not (Test-Path -LiteralPath $bashPath)) { throw 'Git for Windows Bash is required.' }
        Assert-BuildCache -BuildDirectory $BuildDirectory
        $headers = Import-PowerShellDataFile (Join-Path $root 'mods/PBZEditor/header-dependencies.psd1')
        if (Test-Path -LiteralPath (Join-Path $BuildDirectory 'build.ninja')) {
            Assert-MsvcDependencyPrefix -BuildDirectory $BuildDirectory
            Assert-ModHeaderDependencies -BuildDirectory $BuildDirectory -Headers $headers -ExistingOnly
        }
        $cachePath = Join-Path $BuildDirectory 'CMakeCache.txt'
        if (Test-Path -LiteralPath $cachePath) {
            $cache = Get-Content -LiteralPath $cachePath -Raw
            foreach ($entry in @{
                CMAKE_HOME_DIRECTORY = $root.Replace('\', '/')
                CMAKE_BUILD_TYPE = $triplet
                CMAKE_GENERATOR = 'Ninja'
                CONFIGURED_UE4SS_COMMIT = $inputs.ue4ssCommit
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
        Write-Host "Verified source $($inputs.ue4ssCommit), MSVC $compilerVersion, SDK $env:WindowsSDKVersion"
        if ($PreflightOnly) { return }
        Push-Location $root
        try {
            Invoke-GameConfigure -Game $Game -BuildDirectory $BuildDirectory -Testing
            Assert-MsvcDependencyPrefix -BuildDirectory $BuildDirectory
            if ($ConfigureOnly) { return }
            Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target UE4SS,proxy,game-mods -Test
            Assert-ModHeaderDependencies -BuildDirectory $BuildDirectory -Headers $headers
        } finally { Pop-Location }
        & pwsh -NoProfile -File (Join-Path $root 'scripts/setup.ps1') -Game $Game -VerifyOnly
        if ($LASTEXITCODE -ne 0) { throw 'Source verification failed after build.' }
        if ((Get-BuildSourceHashes -Root $root | ConvertTo-Json -Depth 8 -Compress) -cne
            ($sourceHashes | ConvertTo-Json -Depth 8 -Compress)) { throw 'Project build sources changed during compilation.' }
        $after = Get-VerifiedProfile -Root $root
        $afterNested = @(Get-DependencyRevisions (Join-Path $root (Get-GameProfile $root $Game).source))
        if ($LASTEXITCODE -ne 0 -or ($after | ConvertTo-Json -Depth 8 -Compress) -cne $inputJson -or
            ($nested -join "`n") -cne ($afterNested -join "`n")) { throw 'Build inputs changed during compilation.' }
        $artifacts = @()
        foreach ($name in @('UE4SS.dll', 'dwmapi.dll', 'PBZEditor.dll')) {
            $relative = "$triplet/bin/$name"
            $file = Join-Path $BuildDirectory $relative
            if (-not (Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -eq 0) { throw "Missing build artifact: $relative" }
            $artifacts += [ordered]@{ path=$relative; sha256=(Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant() }
        }
        $info = [ordered]@{
            schemaVersion=1; purpose='PBZ-source-build'; status='success'; completedUtc=[DateTime]::UtcNow.ToString('o')
            ue4ssCommit=$inputs.ue4ssCommit; recursiveSubmodules=$nested
            profileManifestSha256=$inputs.profileManifestSha256; configSha256=$inputs.configSha256
            triplet=$triplet; msvcDependencyPrefixSha256=(Get-FileHash -LiteralPath (Join-Path $BuildDirectory 'CMakeFiles/MSVCShowIncludes/prefix.bin')).Hash.ToLowerInvariant(); headerDependencies='verified'
            toolchain=[ordered]@{ compiler='MSVC'; compilerPath=$compilerPath; compilerVersion=$compilerVersion; architecture='x64'; windowsSdk=$env:WindowsSDKVersion.TrimEnd('\'); cmake=(& cmake --version)[0]; ninja=(& ninja --version); rustc=(& rustc --version); cargo=(& cargo --version) }
            sourceFiles=$sourceHashes; artifacts=$artifacts
        }
        $info | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $receipt -Encoding utf8NoBOM
        Write-Host "Build complete: $receipt"
    } catch {
        if (Test-Path -LiteralPath $receipt) { Remove-Item -LiteralPath $receipt -Force }
        throw
    }
    Invoke-GameBuild -BuildDirectory $BuildDirectory -Jobs $Jobs -Target $Target
    return
}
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
