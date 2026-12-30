#Requires -Version 7.0
# Shared by the CLI and direct CMake configuration.
param([string]$ValidateGame)

function Assert-FrameworkName([string]$Name) {
    if ($Name -cnotmatch '^[A-Za-z][A-Za-z0-9_-]*$' -or
        $Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') { throw "Invalid identifier: $Name" }
}

function Get-GameFiles([string]$Root) {
    foreach ($folder in 'game-configs','examples') {
        if (Test-Path -LiteralPath "$Root/$folder") { Get-ChildItem "$Root/$folder/*/game.json" -File }
    }
}

function Get-GameProfile([string]$Root, [string]$Game) {
    Assert-FrameworkName $Game
    $path = Join-Path $Root "game-configs/$Game/game.json"
    $example = Test-Path -LiteralPath "$Root/examples/$Game/game.json" -PathType Leaf
    if ($example) {
        if (Test-Path -LiteralPath $path) { throw "Duplicate game profile: $Game" }
        $path = "$Root/examples/$Game/game.json"
    }
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Unknown game: $Game" }
    $config = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    if ($config.schemaVersion -ne 1 -or $config.Contains('dependency') -or
        $config.mods -isnot [Collections.IDictionary] -or !$config.mods.Count -or
        ($config.delivery -and $config.delivery -cnotin 'existing-runtime','verified-runtime')) {
        throw "Invalid game profile: $path"
    }
    if ($config.buildDirectory -cnotmatch '^build/[A-Za-z0-9_-]+$' -or
        $config.buildDirectory -in 'build/dependencies','build/deploy-backups') {
        throw "Invalid buildDirectory in $path"
    }
    if ($config.source -cne "build/dependencies/$Game") {
        throw "Invalid checkout path in $path"
    }
    if ($config.delivery -eq 'existing-runtime' -and
        ($config.binaryDirectory -cnotmatch '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$' -or
         $config.processes -isnot [array] -or !$config.processes.Count -or
         @($config.processes | Where-Object { $_ -notmatch '^[A-Za-z0-9_-]+\*?$' }).Count)) {
        throw "Invalid runtime directory or processes in $path"
    }
    if ($config.commit -isnot [string] -or $config.commit -cnotmatch '^[0-9a-f]{40}$') {
        throw "Invalid dependency commit in $path"
    }
    if (($config.environment -and $config.environment -cnotmatch '^[A-Z][A-Z0-9_]*$') -or
        ($config.deployAlias -and $config.deployAlias -cnotmatch '^deploy-[a-z0-9-]+$')) { throw 'Invalid deployment settings.' }
    if ($config.delivery -eq 'verified-runtime') {
        if ($config.runtimeName -cnotin $config.mods.Keys -or
            !(Test-Path -LiteralPath "$Root/scripts/providers/$Game.ps1" -PathType Leaf)) {
            throw "Missing runtime provider or primary mod for $Game"
        }
        $manifest = Get-Content -LiteralPath "$Root/game-configs/$Game/manifest.json" -Raw | ConvertFrom-Json
        if ($manifest.testedUE4SSCommit -cne $config.commit) { throw 'Runtime manifest and UE4SS lock disagree.' }
    }
    if ($example -and ($config.mods.Count -ne 1 -or $config.delivery)) { throw 'Examples contain one standalone mod.' }
    foreach ($name in $config.mods.Keys) {
        $directory = if ($example) { "examples/$Game" } else { "mods/$name" }
        Assert-FrameworkName $name
        if ($config.mods[$name] -isnot [string] -or $config.mods[$name] -cnotmatch '^\d+\.\d+\.\d+(-[A-Za-z0-9.-]+)?$' -or
            !(Test-Path -LiteralPath (Join-Path $Root "$directory/CMakeLists.txt") -PathType Leaf)) {
            throw "Invalid mod version or missing CMakeLists.txt for $name"
        }
    }
    foreach ($other in Get-GameFiles $Root) {
        if ($other.Directory.Name -ceq $Game) { continue }
        $sibling = Get-Content -LiteralPath $other.FullName -Raw | ConvertFrom-Json -AsHashtable
        if ($sibling.source -eq $config.source -or $sibling.buildDirectory -eq $config.buildDirectory) {
            throw "Profile path collision with $($other.Directory.Name)"
        }
    }
    return $config
}

function New-GameProfile([string]$Root, [string]$Game, [string]$Mod, [switch]$Add) {
    Assert-FrameworkName $Game
    Assert-FrameworkName $Mod
    if ($Mod -notmatch '^[A-Za-z][A-Za-z0-9_]*$' -or $Mod -in 'UE4SS','modfw','ExampleMod','ModFrameworkTests','proxy','dwmapi','all','clean','test','install','package','deploy') {
        throw "Invalid mod target: $Mod"
    }
    $template = Join-Path $Root 'examples/Example'
    $gameDir = Join-Path $Root "game-configs/$Game"
    $modDir = Join-Path $Root "mods/$Mod"
    if (Test-Path -LiteralPath "$Root/examples/$Game") { throw 'Choose a game outside the examples directory.' }
    if ((!$Add -and (Test-Path -LiteralPath $gameDir)) -or (Test-Path -LiteralPath $modDir)) {
        throw 'Choose unused game and mod names. Existing directories are never overwritten.'
    }
    if ($Add) {
        $profile = Get-GameProfile $Root $Game
        if ($profile.delivery -eq 'verified-runtime' -and $Mod -in 'Keybinds','UE4SS','dwmapi') {
            throw 'Reserved runtime name.'
        }
        if ($Mod -in $profile.mods.Keys -or "$($Mod)Tests" -in $profile.mods.Keys -or
            $Mod -in @($profile.mods.Keys | ForEach-Object { "$($_)Tests" })) { throw 'Mod target collision.' }
        $profile.mods.Add($Mod, '0.1.0')
    } else {
        $build = "build/$Game"
        if ($Game -in 'dependencies','deploy-backups') { throw 'Reserved build directory.' }
        if (!(Test-Path -LiteralPath "$Root/game-configs")) { [IO.Directory]::CreateDirectory("$Root/game-configs") | Out-Null }
        foreach ($file in Get-GameFiles $Root) {
            if ((Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json).buildDirectory -eq $build) {
                throw "Build directory already assigned: $build"
            }
        }
        $profile = [ordered]@{schemaVersion=1; commit=(Get-GameProfile $Root Example).commit; source="build/dependencies/$Game"
            buildDirectory=$build; mods=[ordered]@{ $Mod='0.1.0' }}
    }
    $cmake = [IO.File]::ReadAllText("$template/CMakeLists.txt").Replace('ExampleMod',$Mod)
    $cpp = [IO.File]::ReadAllText("$template/src/dllmain.cpp").Replace('ExampleMod',$Mod)
    if (!$Add) { $null = New-Item -Path $gameDir -ItemType Directory }
    $null = New-Item -Path $modDir -ItemType Directory
    $null = New-Item -Path "$modDir/src" -ItemType Directory
    [IO.File]::WriteAllText("$modDir/CMakeLists.txt", $cmake)
    [IO.File]::WriteAllText("$modDir/src/dllmain.cpp", $cpp)
    $json = ($profile | ConvertTo-Json -Depth 4).Replace([Environment]::NewLine, [string][char]10)
    $temp = Join-Path $gameDir ([IO.Path]::GetRandomFileName())
    [IO.File]::WriteAllText($temp, $json + [char]10)
    [IO.File]::Move($temp, "$gameDir/game.json", $Add.IsPresent)
    Write-Host "Created $Game / $Mod. Run pwsh ./mod.ps1 setup -Game $Game"
}

if ($ValidateGame) {
    $ErrorActionPreference = 'Stop'
    . "$PSScriptRoot/dependencies.ps1"
    $root = Split-Path $PSScriptRoot -Parent
    $profile = Get-GameProfile $root $ValidateGame
    if ((Get-DependencyCommit (Join-Path $root $profile.source)) -cne $profile.commit) {
        throw 'UE4SS differs from game.json. Use setup -Update.'
    }
}
