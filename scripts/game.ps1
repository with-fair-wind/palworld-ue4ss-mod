#Requires -Version 7.0
# Shared by the CLI and direct CMake configuration.
param([string]$ValidateGame)

function Assert-FrameworkName([string]$Name) {
    if ($Name -cnotmatch '^[A-Za-z][A-Za-z0-9_-]*$' -or
        $Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') { throw "Invalid identifier: $Name" }
}

function Get-GameProfile([string]$Root, [string]$Game) {
    Assert-FrameworkName $Game
    $path = Join-Path $Root "game-configs/$Game/game.json"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Unknown game: $Game" }
    $config = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    if ($config.schemaVersion -ne 1 -or $config.dependency -cnotin 'checkout','gitlink' -or
        $config.mods -isnot [Collections.IDictionary] -or !$config.mods.Count -or
        ($config.delivery -and $config.delivery -cnotin 'existing-runtime','verified-runtime')) {
        throw "Invalid game profile: $path"
    }
    if ($config.buildDirectory -cnotmatch '^build/[A-Za-z0-9_-]+$' -or
        $config.buildDirectory -in 'build/dependencies','build/deploy-backups') {
        throw "Invalid buildDirectory in $path"
    }
    if ($config.dependency -ceq 'gitlink') {
        if ($config.source -cne "game-configs/$Game/RE-UE4SS") { throw "Invalid gitlink in $path" }
    } elseif ($config.source -cne "build/dependencies/$Game" -and
              !($Game -ceq 'Palworld' -and $config.source -ceq 'RE-UE4SS')) {
        throw "Invalid checkout path in $path"
    }
    if ($config.delivery -eq 'existing-runtime' -and
        ($config.binaryDirectory -cnotmatch '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$' -or
         $config.processes -isnot [array] -or !$config.processes.Count -or
         @($config.processes | Where-Object { $_ -notmatch '^[A-Za-z0-9_-]+\*?$' }).Count)) {
        throw "Invalid runtime directory or processes in $path"
    }
    if ($config.delivery -eq 'verified-runtime' -and
        ($config.dependency -ne 'gitlink' -or !(Test-Path -LiteralPath (Join-Path $Root "game-configs/$Game/scripts/build.ps1")))) {
        throw "Missing verified runtime provider for $Game"
    }
    if ($config.commit -and ($config.dependency -ne 'checkout' -or $config.commit -cnotmatch '^[0-9a-f]{40}$')) {
        throw "Invalid dependency commit in $path"
    }
    foreach ($name in $config.mods.Keys) {
        Assert-FrameworkName $name
        if ($config.mods[$name] -isnot [string] -or $config.mods[$name] -cnotmatch '^\d+\.\d+\.\d+(-[A-Za-z0-9.-]+)?$' -or
            !(Test-Path -LiteralPath (Join-Path $Root "mods/$name/CMakeLists.txt") -PathType Leaf)) {
            throw "Invalid mod version or missing CMakeLists.txt for $name"
        }
    }
    foreach ($other in Get-ChildItem -Path (Join-Path $Root 'game-configs/*/game.json') -File) {
        if ($other.Directory.Name -ceq $Game) { continue }
        $sibling = Get-Content -LiteralPath $other.FullName -Raw | ConvertFrom-Json -AsHashtable
        if ($sibling.source -eq $config.source -or $sibling.buildDirectory -eq $config.buildDirectory) {
            throw "Profile path collision with $($other.Directory.Name)"
        }
    }
    return $config
}

function New-GameProfile([string]$Root, [string]$Game, [string]$Mod) {
    Assert-FrameworkName $Game
    Assert-FrameworkName $Mod
    if ($Mod -notmatch '^[A-Za-z][A-Za-z0-9_]*$' -or $Mod -in 'UE4SS','modfw','all','clean','test','install','package','deploy') {
        throw "Invalid mod target: $Mod"
    }
    $gameDir = Join-Path $Root "game-configs/$Game"
    $modDir = Join-Path $Root "mods/$Mod"
    if ((Test-Path -LiteralPath $gameDir) -or (Test-Path -LiteralPath $modDir)) {
        throw 'Choose unused game and mod names. Existing directories are never overwritten.'
    }
    $build = "build/$Game"
    if ($Game -in 'dependencies','deploy-backups') { throw 'Reserved build directory.' }
    foreach ($file in Get-ChildItem -Path (Join-Path $Root 'game-configs/*/game.json') -File) {
        if ((Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json).buildDirectory -eq $build) {
            throw "Build directory already assigned: $build"
        }
    }
    $profile = [ordered]@{schemaVersion=1; dependency='checkout'; source="build/dependencies/$Game"
        buildDirectory=$build; mods=[ordered]@{ $Mod='0.1.0' }}
    $template = Join-Path $Root 'mods/ExampleMod'
    $cmake = [IO.File]::ReadAllText("$template/CMakeLists.txt").Replace('ExampleMod',$Mod)
    $cpp = [IO.File]::ReadAllText("$template/src/dllmain.cpp").Replace('ExampleMod',$Mod)
    $null = New-Item -Path $gameDir -ItemType Directory
    $null = New-Item -Path $modDir -ItemType Directory
    $null = New-Item -Path "$modDir/src" -ItemType Directory
    [IO.File]::WriteAllText("$modDir/CMakeLists.txt", $cmake)
    [IO.File]::WriteAllText("$modDir/src/dllmain.cpp", $cpp)
    $json = ($profile | ConvertTo-Json -Depth 4).Replace([Environment]::NewLine, [string][char]10)
    [IO.File]::WriteAllText("$gameDir/game.json", $json + [char]10)
    Write-Host "Created $Game / $Mod. Run pwsh ./mod.ps1 setup -Game $Game"
}

if ($ValidateGame) {
    $ErrorActionPreference = 'Stop'
    $null = Get-GameProfile (Split-Path $PSScriptRoot -Parent) $ValidateGame
}
