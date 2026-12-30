#Requires -Version 7.0
# Offline integration checks. No game install, network, or UE4SS checkout required.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$root/scripts/game.ps1"
function Assert-Failure([scriptblock]$Action, [string]$Message) {
    try { & $Action } catch { if ("$_" -like "*$Message*") { return }; throw }
    throw "Expected failure: $Message"
}
function Test-CheckTarget([string]$Expected, [string]$Definition, [bool]$Success) {
    [IO.File]::WriteAllText("$fixture/modfw-tests.txt", $Expected)
    [IO.File]::WriteAllText("$fixture/CTestTestfile.cmake", $Definition)
    $report = & cmake "-DCTEST=$ctest" "-DBUILD=$fixture" -P "$root/cmake/CheckTests.cmake" 2>&1
    if (($LASTEXITCODE -eq 0) -ne $Success) { throw "Unexpected CTest result: $report" }
}

$ctest = (Get-Command ctest -CommandType Application | Select-Object -First 1).Source
$fixture = Join-Path $root ('build/framework-test-' + [guid]::NewGuid().ToString('N'))
$stage = 'build/Demo/packages/stage/DemoMod/DemoMod'
$dirs = @("$stage/dlls",$stage,'build/Demo/packages/stage/DemoMod','build/Demo/packages/stage',
    'build/Demo/packages','build/Demo','build','mods/DemoTwo/src','mods/DemoTwo','runtime/Mods/DemoMod/dlls','runtime/Mods/DemoMod','runtime/Mods','runtime','scripts','bin',
    'game-configs/Demo','game-configs','mods/DemoMod/src','mods/DemoMod',
    'examples/Example/src','examples/Example','examples','mods','Testing/Temporary/LastTestRun','Testing/Temporary','Testing')
$files = @("$stage/dlls/main.dll","$stage/enabled.txt","$stage/other","$stage/build-info.json",
    'build/Demo/packages/DemoMod-v0.1.0.zip','mods/DemoTwo/CMakeLists.txt','mods/DemoTwo/src/dllmain.cpp','mod.ps1','scripts/game.ps1','scripts/deploy.ps1','scripts/package.ps1','bin/deployment-DemoMod.json',
    'bin/UE4SS.dll','bin/DemoMod.dll','runtime/UE4SS.dll','runtime/Mods/DemoMod/dlls/main.dll','runtime/UE4SS-settings.ini',
    'game-configs/Demo/game.json','mods/DemoMod/CMakeLists.txt','mods/DemoMod/src/dllmain.cpp',
    'examples/Example/game.json','examples/Example/CMakeLists.txt','examples/Example/src/dllmain.cpp','modfw-tests.txt','CTestTestfile.cmake',
    'Testing/Temporary/LastTestRun/755f85c2723bb39381c7379a604160d8.stamp',
    'Testing/Temporary/CTestCostData.txt','Testing/Temporary/LastTest.log','Testing/Temporary/LastTestsFailed.log')
if ((Test-Path "$root/build") -and ((Get-Item "$root/build" -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Refuse redirected build directory.'
}
$null = New-Item -ItemType Directory -Path $fixture
try {
    $null = New-Item -ItemType Directory -Path "$fixture/examples/Example/src" -Force
    foreach ($file in 'game.json','CMakeLists.txt','src/dllmain.cpp') {
        Copy-Item -LiteralPath "$root/examples/Example/$file" -Destination "$fixture/examples/Example/$file"
    }
    $null = New-Item -ItemType Directory -Path "$fixture/scripts","$fixture/bin","$fixture/runtime"
    foreach ($file in 'mod.ps1','scripts/game.ps1','scripts/deploy.ps1','scripts/package.ps1') {
        Copy-Item -LiteralPath "$root/$file" -Destination "$fixture/$file"
    }
    & "$fixture/mod.ps1" new -Game Demo -Mod DemoMod
    $profile = Get-GameProfile $fixture Demo
    if ($profile.mods.DemoMod -ne '0.1.0' -or (Get-Content "$fixture/mods/DemoMod/src/dllmain.cpp" -Raw) -notmatch 'class DemoMod ') {
        throw 'Template substitution failed.'
    }
    Assert-Failure { New-GameProfile $fixture Demo DemoMod } 'never overwritten'
    Assert-Failure { New-GameProfile $fixture '../Demo' DemoMod } 'Invalid identifier'
    Assert-Failure { New-GameProfile $fixture Other 'bad-name' } 'Invalid mod target'
    Assert-Failure { New-GameProfile $fixture Example Extra -Add } 'outside the examples'
    Assert-Failure { New-GameProfile $fixture Demo DemoModTests -Add } 'Mod target collision'
    Assert-Failure { New-GameProfile $fixture Demo ModFrameworkTests -Add } 'Invalid mod target'
    if ($profile.commit -cne (Get-GameProfile $fixture Example).commit) { throw 'Missing template lock' }
    $path = "$fixture/game-configs/Demo/game.json"
    foreach ($case in @(
        @{key='source'; value='../external'; error='checkout path'},
        @{key='buildDirectory'; value='build/../escape'; error='buildDirectory'},
        @{key='mods'; value=@{}; error='Invalid game profile'},
        @{key='mods'; value=@{DemoMod='invalid'}; error='Invalid mod version'},
        @{key='commit'; value=$null; error='Invalid dependency commit'},
        @{key='commit'; value='main'; error='Invalid dependency commit'}
    )) {
        $original = $profile[$case.key]
        $profile[$case.key] = $case.value
        $profile | ConvertTo-Json | Set-Content -LiteralPath $path
        Assert-Failure { Get-GameProfile $fixture Demo } $case.error
        $profile[$case.key] = $original
    }
    # Exercise the actual public command against dummy bytes in an isolated runtime.
    $profile.delivery = 'existing-runtime'
    $profile.binaryDirectory = 'Binaries/Win64'
    $profile.processes = @('DemoTestProcessNeverRunning')
    $profile | ConvertTo-Json | Set-Content -LiteralPath $path
    $delivery = @{game='Other'; runtimeDll="$fixture/bin/UE4SS.dll"; modDll="$fixture/bin/DemoMod.dll"}
    $receipt = "$fixture/bin/deployment-DemoMod.json"
    $delivery | ConvertTo-Json | Set-Content -LiteralPath $receipt
    [IO.File]::WriteAllText($delivery.runtimeDll, 'new-runtime')
    [IO.File]::WriteAllText($delivery.modDll, 'new-mod')
    [IO.File]::WriteAllText("$fixture/runtime/UE4SS.dll", 'old')
    [IO.File]::WriteAllText("$fixture/runtime/UE4SS-settings.ini", 'user')
    $deploy = { & "$fixture/mod.ps1" deploy -Game Demo -BuildDirectory "$fixture/bin" -RuntimeDirectory "$fixture/runtime" }
    Assert-Failure $deploy 'Wrong deployment build'
    if ([IO.File]::ReadAllText("$fixture/runtime/UE4SS.dll") -ne 'old') { throw 'Unexpected update' }
    $delivery.game = 'Demo'
    $delivery | ConvertTo-Json | Set-Content -LiteralPath $receipt
    & $deploy
    if ([IO.File]::ReadAllText("$fixture/runtime/UE4SS.dll") -ne 'new-runtime' -or
        [IO.File]::ReadAllText("$fixture/runtime/Mods/DemoMod/dlls/main.dll") -ne 'new-mod' -or
        [IO.File]::ReadAllText("$fixture/runtime/UE4SS-settings.ini") -ne 'user') { throw 'Incorrect deployment' }
    Assert-Failure { & "$fixture/mod.ps1" package -Game Demo -Runtime } 'Runtime packages require'
    & "$fixture/mod.ps1" add -Game Demo -Mod DemoTwo
    $both = Get-GameProfile $fixture Demo
    if ($both.mods.Count -ne 2 -or $both.mods.DemoTwo -ne '0.1.0' -or
        $both.mods.DemoMod -ne '0.1.0' -or $both.source -ne $profile.source) { throw 'Add lost profile data' }
    Assert-Failure { & "$fixture/mod.ps1" add -Game Demo -Mod DemoTwo } 'never overwritten'
    Assert-Failure { & "$fixture/mod.ps1" clean -Game Demo -BuildDirectory $fixture } 'only supports'
    Assert-Failure { & "$fixture/mod.ps1" setup -Game Demo -Apply } '-Apply requires clean'
    $null = New-Item -ItemType Directory "$fixture/$stage/dlls" -Force
    [IO.File]::WriteAllText("$fixture/$stage/dlls/main.dll",'sample')
    [IO.File]::WriteAllText("$fixture/$stage/enabled.txt",'')
    [IO.File]::WriteAllText("$fixture/$stage/build-info.json",'{}')
    $archive = "$fixture/build/Demo/packages/DemoMod-v0.1.0.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory("$fixture/$stage",$archive,'Optimal',$true)
    [IO.File]::WriteAllText("$fixture/$stage/other",'unknown')
    [IO.File]::WriteAllText("$fixture/$stage/build-info.json",'changed')
    $preview = @(& "$fixture/mod.ps1" clean -Game Demo)
    if ($preview.Count -ne 2 -or !(Test-Path "$fixture/$stage/enabled.txt")) { throw 'Unsafe clean preview' }
    $removed = @(& "$fixture/mod.ps1" clean -Game Demo -Apply)
    if ($removed.Count -ne 2 -or (Test-Path "$fixture/$stage/enabled.txt") -or
        !(Test-Path "$fixture/$stage/other") -or !(Test-Path "$fixture/$stage/build-info.json") -or
        !(Test-Path $archive) -or @(& "$fixture/mod.ps1" clean -Game Demo -Apply).Count) { throw 'Unsafe clean' }
    $pass = 'add_test(good "cmake" "-E" "true")' + [char]10 + 'set_tests_properties(good PROPERTIES LABELS modfw)'
    Test-CheckTarget 'good' $pass $true
    Test-CheckTarget '' '' $false
    Test-CheckTarget 'good' '' $false
    Test-CheckTarget 'good;missing' $pass $false
    Test-CheckTarget 'good' ($pass.Replace('true','false')) $false
    Test-CheckTarget 'good' ($pass.Replace('LABELS','DISABLED TRUE LABELS')) $false
    Write-Host 'PASS new/add, safe package cleanup, profile validation, isolated deployment, missing/disabled/failing tests and success path'
} finally {
    foreach ($file in $files) {
        $path = Join-Path $fixture $file
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force }
    }
    foreach ($dir in $dirs) {
        $path = Join-Path $fixture $dir
        if (Test-Path -LiteralPath $path) { [IO.Directory]::Delete($path, $false) }
    }
    [IO.Directory]::Delete($fixture, $false)
}
