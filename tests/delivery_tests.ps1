#Requires -Version 7.0
# Use disposable trees to exercise both the checked-in profile and a new game with no custom code.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$workspace = Join-Path $repo ('build/delivery-' + [Guid]::NewGuid().ToString('N'))
foreach ($id in 'Palworld','AnotherGame') {
    $box = Join-Path $workspace $id
    $build = "$box/build/output"
    $bin = "$build/Game__Shipping__Win64/bin"
    $profile = Get-Content "$repo/game-configs/Palworld/game.json" -Raw | ConvertFrom-Json -AsHashtable
    if ($id -eq 'AnotherGame') {
        $profile.mods = @{Sample='1.2.3'; Extra='0.1.0'}
        $profile.runtime.binaryDirectory = 'Bin'
        $profile.runtime.processes = @('DemoGameOnly')
    }
    $install = "$box/.qa-fixture"
    $runtime = "$install/$($profile.runtime.binaryDirectory)/ue4ss"
    foreach ($dir in "$box/tools","$box/cmake","$box/game-configs/$id",$bin,$runtime) {
        [IO.Directory]::CreateDirectory($dir) | Out-Null
    }
    Copy-Item -LiteralPath "$repo/cmake/Game.cmake" -Destination "$box/cmake"
    Copy-Item -LiteralPath "$repo/tools/Delivery.ps1" -Destination "$box/tools"
    $profile | ConvertTo-Json -Depth 8 | Set-Content "$box/game-configs/$id/game.json"
    [IO.File]::WriteAllText("$runtime/UE4SS.dll",'original')
    [IO.File]::WriteAllText("$runtime/UE4SS-settings.ini",'preserve')
    [IO.File]::WriteAllText("$bin/UE4SS.dll",'new')
    foreach ($name in $profile.mods.Keys) {
        [IO.Directory]::CreateDirectory("$box/mods/$name") | Out-Null
        [IO.File]::WriteAllText("$box/mods/$name/CMakeLists.txt",'')
        [IO.Directory]::CreateDirectory("$runtime/Mods/$name/dlls") | Out-Null
        [IO.File]::WriteAllText("$runtime/Mods/$name/dlls/main.dll",'old')
        [IO.File]::WriteAllText("$bin/$name.dll",'updated')
        @{game=$id;commit=$profile.ue4ss.commit;runtimeDll="$bin/UE4SS.dll";modDll="$bin/$name.dll"} |
            ConvertTo-Json | Set-Content "$build/deployment-$name.json"
    }
    $tool = "$box/tools/Delivery.ps1"
    $options = @{ ProfileName=$id; BuildDirectory=$build }
    function Assert-Refused([scriptblock]$Operation, [string]$Pattern) {
        try { & $Operation } catch { if ($_.Exception.Message -match $Pattern) { return }; throw }
        throw "Missing refusal: $Pattern"
    }
    Assert-Refused { & $tool @options -Action install -InstallDirectory $install } 'disabled'
    $locked = [IO.File]::Open("$runtime/Mods/$name/dlls/main.dll",'Open','Read','None')
    try { Assert-Refused { & $tool @options -Action deploy -InstallDirectory $install } 'Open' }
    finally { $locked.Dispose() }
    if ([IO.File]::ReadAllText("$runtime/UE4SS.dll") -ne 'original') { throw 'Partial update' }
    $receipt = & $tool @options -Action deploy -InstallDirectory $install
    if ([IO.File]::ReadAllText("$runtime/UE4SS.dll") -ne 'new') { throw 'Update missing' }
    foreach ($name in $profile.mods.Keys) {
        if ([IO.File]::ReadAllText("$runtime/Mods/$name/dlls/main.dll") -ne 'updated') { throw 'Missing mod' }
    }
    & $tool @options -Action restore -Receipt $receipt | Out-Null
    [IO.File]::WriteAllText("$install/$($profile.runtime.binaryDirectory)/override.txt",'redirect')
    Assert-Refused { & $tool @options -Action deploy -InstallDirectory $install } 'override.txt'
    if ([IO.File]::ReadAllText("$runtime/UE4SS.dll") -ne 'original' -or
        [IO.File]::ReadAllText("$runtime/UE4SS-settings.ini") -ne 'preserve') { throw 'Recovery failed' }
    foreach ($name in $profile.mods.Keys) {
        if ([IO.File]::ReadAllText("$runtime/Mods/$name/dlls/main.dll") -ne 'old') { throw 'Mod not restored' }
    }
    Write-Host "PASS $id install refusal, lock, deployment, restore, redirection and user settings"
}
