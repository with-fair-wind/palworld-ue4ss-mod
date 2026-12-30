#Requires -Version 7.0
# Windows-only file operations. Configuration and release validation belong to CMake.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('deploy','install','restore','runtime')][string]$Action,
    [Parameter(Mandatory)][string]$ProfileName,
    [Parameter(Mandatory)][string]$BuildDirectory,
    [string]$InstallDirectory,
    [string]$RuntimeDirectory,
    [string]$Receipt
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory)

function Invoke-ProfileCheck([string]$Phase, [string]$Directory) {
    $argsList = @("-Droot=$($root.Replace('\','/'))", "-DUE4SS_GAME=$ProfileName")
    if ($Phase -eq 'Release') { $argsList += @("-Dbuild=$($Directory.Replace('\','/'))", '-Daction=verify') }
    $log = & cmake @argsList -P "$root/cmake/$Phase.cmake" 2>&1
    if ($LASTEXITCODE) { throw ($log -join "`n") }
}

function Get-VerifiedProfile([string]$Root) {
    if (!$config.runtime.initialInstall) { return @{manifest=@{files=@{}}} }
    $dir = "$Root/game-configs/$ProfileName"
    $path = "$dir/manifest.json"
    Assert-VerifiedPaths @($path)
    if ((Get-RuntimeHash $path) -cne $config.runtime.manifestSha256) { throw 'Adaptation baseline changed.' }
    $manifest = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
    foreach ($relative in $manifest.files.Keys) {
        if ($relative -cnotmatch '^(MemberVariableLayout\.ini|UE4SS_Signatures/[A-Za-z0-9_-]+\.lua)$') { throw 'Unexpected adaptation file.' }
        $file = Join-Path $dir $relative
        Assert-VerifiedPaths @($file)
        if ((Get-RuntimeHash $file) -cne $manifest.files[$relative]) { throw "Profile hash mismatch: $relative" }
    }
    return @{manifest=$manifest}
}

function Get-RuntimeHash([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Assert-VerifiedPaths([string[]]$Paths) {
    # Check each ancestor once, before any write, including ancestors outside the repository.
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $Paths) {
        $current = [IO.Path]::GetFullPath($path)
        while ($current -and $seen.Add($current)) {
            if (Test-Path -LiteralPath $current) {
                if ((Get-Item -LiteralPath $current -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                    throw "Reparse paths are unsupported: $current"
                }
            }
            $current = Split-Path $current -Parent
        }
    }
}

# Preserve the original primary mod and file ordering for old recovery receipts.
function Get-RuntimeMods($Config) {
    $primary = $Config.runtime.packageName
    if ($primary) { $primary }
    $Config.mods.Keys | Where-Object { $_ -cne $primary } | Sort-Object
}
function Get-RuntimeMarkers([string[]]$Names) {
    foreach ($name in $Names) { "ue4ss/Mods/$name/enabled.txt" }
}
function Get-RuntimeFiles([string]$Root, [string]$BuildDirectory, [string[]]$Names) {
    if (!$Names) { $Names = @(Get-RuntimeMods $config) }
    $source = Join-Path $Root "build/dependencies/$ProfileName"
    $bin = Join-Path $BuildDirectory 'Game__Shipping__Win64/bin'
    $primary = $config.runtime.packageName
    $dir = Join-Path $Root "game-configs/$ProfileName"
    $files = [ordered]@{
        'dwmapi.dll' = (Join-Path $bin 'dwmapi.dll')
        'ue4ss/UE4SS.dll' = (Join-Path $bin 'UE4SS.dll')
        "ue4ss/Mods/$primary/dlls/main.dll" = (Join-Path $bin "$primary.dll")
        'ue4ss/UE4SS-settings.ini' = (Join-Path $dir 'UE4SS-settings.ini')
    }
    foreach ($path in ((Get-VerifiedProfile $Root).manifest.files.Keys | Sort-Object)) {
        $files["ue4ss/$path"] = Join-Path $dir $path
    }
    $files['ue4ss/Mods/Keybinds/Scripts/main.lua'] = Join-Path $source 'assets/Mods/Keybinds/Scripts/main.lua'
    $files['ue4ss/LICENSE-UE4SS.txt'] = Join-Path $source 'LICENSE'
    foreach ($name in $Names) {
        $files["ue4ss/Mods/$name/dlls/main.dll"] = Join-Path $bin "$name.dll"
    }
    return $files
}

function New-VerifiedRuntime([string]$Root, [string]$Directory) {
    if (!$config.runtime.initialInstall) { throw 'Runtime packaging is disabled.' }
    if (!$Directory) { $Directory = $script:BuildDirectory }
    Assert-VerifiedPaths @($Directory, "$Directory/build-info.json")
    Invoke-ProfileCheck Release $Directory
    $names = @(Get-RuntimeMods $config)
    $files = Get-RuntimeFiles $Root $Directory $names
    $generated = @('ue4ss/Mods/mods.txt') + @(Get-RuntimeMarkers $names)
    $destination = Join-Path $Directory "runtime/$ProfileName"
    $allowed = @($files.Keys) + $generated
    $paths = @($destination) + @($allowed | ForEach-Object { Join-Path $destination $_ }) + @($files.Values)
    Assert-VerifiedPaths @($destination)
    if (Test-Path -LiteralPath $destination) {
        # Enumeration does not follow junctions; every discovered entry is checked below.
        $entries = @(Get-ChildItem -LiteralPath $destination -Recurse -Force)
        $paths += @($entries.FullName)
        foreach ($file in @($entries | Where-Object { -not $_.PSIsContainer })) {
            if ([IO.Path]::GetRelativePath($destination, $file.FullName).Replace('\', '/') -cnotin $allowed) { throw "Unexpected staging file preserved: $($file.FullName)" }
        }
    }
    Assert-VerifiedPaths $paths
    foreach ($relative in $allowed) {
        $target = Join-Path $destination $relative
        [IO.Directory]::CreateDirectory((Split-Path $target -Parent)) | Out-Null
        if ($files.Contains($relative)) { [IO.File]::Copy($files[$relative], $target, $true) }
        elseif ($relative -eq 'ue4ss/Mods/mods.txt') { [IO.File]::WriteAllText($target, "Keybinds : 1`n") }
        else { [IO.File]::WriteAllText($target, '') }
    }
    return $destination
}

# These OS boundaries are independently replaceable in test scope, never through CLI flags.
function Get-RuntimeGameVersion([string]$Executable) { return (Get-Item -LiteralPath $Executable).VersionInfo.FileVersion }
function Assert-RuntimeStopped {
    if (Get-Process -Name $config.runtime.processes -ErrorAction SilentlyContinue) { throw "Fully exit $ProfileName before delivery or restore." }
}
function Copy-RuntimeFile([string]$Source, [string]$Destination) { [IO.File]::Copy($Source, $Destination, $true) }
function Assert-RuntimeFile([string]$Path, [string]$Hash) {
    if ((Get-RuntimeHash $Path) -cne $Hash) { throw "Readback mismatch: $Path" }
}

function Assert-RuntimeUnlocked([string[]]$Paths) {
    $handles = [Collections.Generic.List[IDisposable]]::new()
    try {
        foreach ($path in $Paths) {
            if (Test-Path -LiteralPath $path) {
                $handles.Add([IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None))
            }
        }
    } finally { foreach ($handle in $handles) { $handle.Dispose() } }
}

function Save-RuntimeDeliveryReceipt([hashtable]$Receipt, [string]$Path) {
    $Receipt | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding utf8NoBOM
}

function Restore-RuntimeFiles([hashtable]$Receipt, [string]$BackupDirectory, $Files, $Directories) {
    $errors = [Collections.Generic.List[string]]::new()
    foreach ($item in $Files) {
        $target = Join-Path $Receipt.destination $item.path
        try {
            if ($item.existed) {
                Copy-RuntimeFile (Join-Path $BackupDirectory $item.backup) $target
                Assert-RuntimeFile $target $item.originalHash
            } else {
                if (Test-Path -LiteralPath $target) { [IO.File]::Delete($target) }
                if (Test-Path -LiteralPath $target) { throw "Expected absent after restore: $target" }
            }
        } catch { $errors.Add("$($item.path): $($_.Exception.Message)") }
        try { $item.actualHash = if (Test-Path -LiteralPath $target) { Get-RuntimeHash $target } else { 'absent' } }
        catch { $item.actualHash = 'unknown' }
    }
    foreach ($directory in @($Directories | Sort-Object Length -Descending)) {
        try {
            if ((Test-Path -LiteralPath $directory) -and @(Get-ChildItem -LiteralPath $directory -Force).Count -eq 0) {
                [IO.Directory]::Delete($directory, $false)
            }
        } catch { $errors.Add("$directory`: $($_.Exception.Message)") }
    }
    $Receipt.restoreErrors = @($errors.ToArray())
    $Receipt.status = if ($errors.Count) { 'restore-failed' } else { 'restored' }
    return ($errors.Count -eq 0)
}

function Invoke-VerifiedDelivery {
    param([string]$Root, [string]$InstallDirectory, [string]$BuildDirectory, [switch]$InitialInstall, [string]$Restore)
    $Root = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    $backupRoot = Join-Path $Root 'build/deploy-backups'
    $profile = Get-VerifiedProfile $Root
    $full = $config.runtime.initialInstall
    $identity = if ($full) { $config.runtime.receiptId } else { $ProfileName }
    if (!$BuildDirectory) { $BuildDirectory = $script:BuildDirectory }
    if ($InitialInstall -and !$full) { throw 'Initial installation is disabled.' }
    if ($RuntimeDirectory -and $full) { throw 'Custom runtime directory is unsupported.' }
    $names = @(Get-RuntimeMods $config)
    $receipt = $null
    if ($Restore) {
        $receiptPath = [IO.Path]::GetFullPath($Restore)
        $backupDirectory = Split-Path $receiptPath -Parent
        if ((Split-Path $backupDirectory -Parent) -ine $backupRoot -or (Split-Path $receiptPath -Leaf) -cne 'receipt.json') { throw 'Restore requires a receipt inside this repository build/deploy-backups/<id>/.' }
        Assert-VerifiedPaths @($receiptPath)
        $receipt = Get-Content -LiteralPath $receiptPath -Raw | ConvertFrom-Json -AsHashtable
        if ($receipt.schemaVersion -notin 1,2 -or $receipt.purpose -cne "$identity-delivery" -or $receipt.repository -ine $Root -or
            $receipt.mode -cnotin @('install', 'deploy')) { throw 'Invalid delivery receipt.' }
        if ($InstallDirectory -and [IO.Path]::GetFullPath($InstallDirectory).TrimEnd('\', '/') -ine $receipt.installDirectory) { throw 'InstallDirectory differs from restore receipt.' }
        # A later mod addition must never expand the set restored by an older receipt.
        if (!$full) {
            if ($receipt.schemaVersion -ne 2 -or $receipt.mode -cne 'deploy' -or ($receipt.mods -join ',') -cne ($names -join ',')) { throw 'Wrong recovery profile.' }
        } elseif ($receipt.schemaVersion -eq 1) {
            $names = @($config.runtime.packageName)
        } else {
            $subset = @($names | Where-Object { $_ -cin $receipt.mods })
            if ($receipt.mods -isnot [array] -or $subset -cnotcontains $config.runtime.packageName -or
                $subset.Count -ne $receipt.mods.Count -or ($subset -join ',') -cne ($receipt.mods -join ',')) {
                throw 'Invalid recovery mod list.'
            }
            $names = $subset
        }
        $InstallDirectory = $receipt.installDirectory
        $InitialInstall = $receipt.mode -ceq 'install'
    }
    if (!$full -and $RuntimeDirectory -and !$Restore) { $InstallDirectory = $RuntimeDirectory }
    if (!$InstallDirectory) { throw 'Specify MODFW_INSTALL_DIR or a receipt.' }
    $InstallDirectory = [IO.Path]::GetFullPath($InstallDirectory).TrimEnd('\', '/')
    $destination = Join-Path $InstallDirectory $config.runtime.binaryDirectory
    if ($full) {
        $executable = Join-Path $destination $config.runtime.executable
        $markers = @(Get-RuntimeMarkers $names)
        $allFiles = Get-RuntimeFiles $Root $BuildDirectory $names
        $allowed = if ($InitialInstall) { @($allFiles.Keys) + @('ue4ss/Mods/mods.txt') + $markers }
            else { @('ue4ss/UE4SS.dll') + @($names | ForEach-Object { "ue4ss/Mods/$_/dlls/main.dll" }) }
    } else {
        if (!$Restore -and !$RuntimeDirectory) {
            if (Test-Path -LiteralPath "$destination/override.txt") { throw 'override.txt requires MODFW_RUNTIME_DIR.' }
            $InstallDirectory = Join-Path $destination 'ue4ss'
        }
        $destination = $InstallDirectory
        $executable = Join-Path $destination 'UE4SS.dll'
        $markers = @()
        $allowed = @('UE4SS.dll') + @($names | ForEach-Object { "Mods/$_/dlls/main.dll" })
    }
    if ([IO.Path]::GetPathRoot($destination) -ine [IO.Path]::GetPathRoot($backupRoot)) { throw 'Game and repository backup directory must be on the same volume.' }
    if ($destination.StartsWith($Root + '\', [StringComparison]::OrdinalIgnoreCase) -and
        -not $InstallDirectory.StartsWith($Root + '\.qa-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Game destination collides with the repository.' }
    if ($Root.StartsWith($InstallDirectory + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Repository is inside game destination.' }
    $targets = @($allowed | ForEach-Object { Join-Path $destination $_ })
    $paths = @($executable, $backupRoot) + $targets + @($markers | ForEach-Object { Join-Path $destination $_ }) +
        @($profile.manifest.files.Keys | ForEach-Object { Join-Path $destination "ue4ss/$_" })
    if ($Restore) {
        if ($receipt.destination -ine $destination -or @($receipt.files).Count -ne $allowed.Count -or
            @(Compare-Object @($receipt.files.path | Sort-Object) @($allowed | Sort-Object)).Count) { throw 'Restore file allowlist mismatch.' }
        $index = 0
        foreach ($item in $receipt.files) {
            if ($item.path -isnot [string] -or $item.path -cne $allowed[$index] -or
                $item.backup -isnot [string] -or $item.backup -cne "$index.bin" -or
                $item.existed -isnot [bool] -or -not $item.Contains('originalHash') -or
                ($item.existed -and ($item.originalHash -isnot [string] -or $item.originalHash -cnotmatch '^[0-9a-f]{64}$')) -or
                (-not $item.existed -and (-not $InitialInstall -or $null -ne $item.originalHash))) { throw 'Invalid backup entry.' }
            $paths += Join-Path $backupDirectory $item.backup
            $index++
        }
        $possibleDirectories = @($targets | ForEach-Object {
            $parent = Split-Path $_ -Parent
            while ($parent.Length -ge $destination.Length) { $parent; $parent = Split-Path $parent -Parent }
        })
        foreach ($directory in $receipt.createdDirectories) {
            if ($directory -notin $possibleDirectories) { throw 'Invalid created directory receipt.' }
        }
        $paths += @($receiptPath) + @($receipt.createdDirectories)
    }
    Assert-VerifiedPaths $paths
    if ($full -and (Get-RuntimeGameVersion $executable) -cne $profile.manifest.gameFileVersion) {
        throw "Unsupported $identity executable FileVersion."
    }
    Assert-RuntimeStopped
    Assert-RuntimeUnlocked $targets
    if ($Restore) {
        foreach ($item in $receipt.files) {
            $backup = Join-Path $backupDirectory $item.backup
            if ($item.existed) {
                if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { throw 'Missing original backup.' }
                Assert-RuntimeFile $backup $item.originalHash
            } elseif (Test-Path -LiteralPath $backup) { throw 'Unexpected backup for absent original.' }
        }
        $ok = Restore-RuntimeFiles $receipt $backupDirectory $receipt.files $receipt.createdDirectories
        Save-RuntimeDeliveryReceipt $receipt $receiptPath
        if (-not $ok) { throw "Recovery incomplete; backups retained: $receiptPath" }
        return $receiptPath
    }
    foreach ($relative in $profile.manifest.files.Keys) {
        $installed = Join-Path $destination "ue4ss/$relative"
        if (-not $InitialInstall) {
            Assert-RuntimeFile $installed $profile.manifest.files[$relative]
        }
    }
    if (-not $InitialInstall) {
        foreach ($relative in ($allowed + $markers)) {
            if (-not (Test-Path -LiteralPath (Join-Path $destination $relative) -PathType Leaf)) { throw 'Install the full runtime first, including every mod enable marker.' }
        }
    }
    # New-VerifiedRuntime validates dependency, receipt, source hashes and artifacts before staging.
    if ($full) {
        $runtime = New-VerifiedRuntime $Root $BuildDirectory
        $sources = @{}
        foreach ($relative in $allowed) { $sources[$relative] = Join-Path $runtime $relative }
    } else {
        $sources = @{}
        $bin = Join-Path $BuildDirectory 'Game__Shipping__Win64/bin'
        foreach ($name in $names) {
            $metadata = Join-Path $BuildDirectory "deployment-$name.json"
            Assert-VerifiedPaths @($metadata)
            $info = Get-Content -LiteralPath $metadata -Raw | ConvertFrom-Json
            if ($info.game -cne $ProfileName -or $info.commit -cne $config.ue4ss.commit -or
                [IO.Path]::GetFullPath($info.runtimeDll) -ine (Join-Path $bin 'UE4SS.dll') -or
                [IO.Path]::GetFullPath($info.modDll) -ine (Join-Path $bin "$name.dll")) { throw 'Wrong deployment build.' }
            $sources['UE4SS.dll'] = $info.runtimeDll
            $sources["Mods/$name/dlls/main.dll"] = $info.modDll
        }
        Assert-VerifiedPaths @($sources.Values)
        foreach ($file in $sources.Values) {
            if ($targets -contains [IO.Path]::GetFullPath($file) -or !(Get-Item -LiteralPath $file).Length) { throw "Invalid build output: $file" }
        }
    }
    $backupDirectory = Join-Path $backupRoot ([Guid]::NewGuid().ToString('N'))
    if (Test-Path -LiteralPath $backupDirectory) { throw 'Backup directory collision.' }
    $receiptPath = Join-Path $backupDirectory 'receipt.json'
    $receipt = @{
        schemaVersion=2; mods=$names; purpose="$identity-delivery"; repository=$Root; installDirectory=$InstallDirectory
        destination=$destination; mode=$(if ($InitialInstall) { 'install' } else { 'deploy' })
        status='prepared'; createdUtc=[DateTime]::UtcNow.ToString('o'); files=@(); createdDirectories=@(); restoreErrors=@()
    }
    [IO.Directory]::CreateDirectory($backupDirectory) | Out-Null
    # Copy every original before the first replacement. Failed backup preparation never mutates the game.
    $index = 0
    foreach ($relative in $allowed) {
        $target = Join-Path $destination $relative
        $exists = Test-Path -LiteralPath $target
        if (-not $InitialInstall -and -not $exists) { throw 'Daily deployment requires all originals.' }
        $originalHash = if ($exists) { Get-RuntimeHash $target } else { $null }
        if ($exists) {
            [IO.File]::Copy($target, (Join-Path $backupDirectory "$index.bin"), $false)
            Assert-RuntimeFile (Join-Path $backupDirectory "$index.bin") $originalHash
        }
        $receipt.files += @{ path=$relative; backup="$index.bin"; existed=[bool]$exists; originalHash=$originalHash; installedHash=(Get-RuntimeHash $sources[$relative]); actualHash=$originalHash }
        $index++
        $parent = Split-Path $target -Parent
        while (-not (Test-Path -LiteralPath $parent)) {
            if ($parent -notin $receipt.createdDirectories) { $receipt.createdDirectories += $parent }
            $parent = Split-Path $parent -Parent
        }
    }
    Save-RuntimeDeliveryReceipt $receipt $receiptPath
    Assert-RuntimeStopped
    Assert-RuntimeUnlocked $targets
    $attempted = [Collections.Generic.List[object]]::new()
    $directories = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    try {
        foreach ($item in $receipt.files) {
            $target = Join-Path $destination $item.path
            $parent = Split-Path $target -Parent
            while ($parent -in $receipt.createdDirectories -and -not (Test-Path -LiteralPath $parent)) {
                $null = $directories.Add($parent)
                $parent = Split-Path $parent -Parent
            }
            [IO.Directory]::CreateDirectory((Split-Path $target -Parent)) | Out-Null
            $attempted.Add($item)
            Copy-RuntimeFile $sources[$item.path] $target
            Assert-RuntimeFile $target $item.installedHash
            $item.actualHash = $item.installedHash
        }
        $receipt.status = 'installed'
        Save-RuntimeDeliveryReceipt $receipt $receiptPath
    } catch {
        $failure = $_.Exception.Message
        $ok = Restore-RuntimeFiles $receipt $backupDirectory $attempted $directories
        Save-RuntimeDeliveryReceipt $receipt $receiptPath
        if (-not $ok) { throw "Delivery failed: $failure. Recovery incomplete; backups retained: $receiptPath" }
        throw "Delivery failed and original files restored: $failure. Receipt: $receiptPath"
    }
    return $receiptPath
}

Invoke-ProfileCheck Game
$config = Get-Content -LiteralPath "$root/game-configs/$ProfileName/game.json" -Raw | ConvertFrom-Json -AsHashtable
if (!$config.runtime) { throw 'No runtime configured.' }
if ($MyInvocation.InvocationName -eq '.') { return }

if ($Action -eq 'runtime') {
    $tree = New-VerifiedRuntime $root $BuildDirectory
    $out = Join-Path $BuildDirectory 'packages'
    $name = $config.runtime.packageName
    $archive = Join-Path $out "$name-v$($config.mods[$name])-runtime.zip"
    $temp = Join-Path $out ([IO.Path]::GetRandomFileName())
    Assert-VerifiedPaths @($archive, $temp)
    [IO.Directory]::CreateDirectory($out) | Out-Null
    try {
        [IO.Compression.ZipFile]::CreateFromDirectory($tree, $temp)
        [IO.File]::Move($temp, $archive, $true)
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
    Write-Host "Packaged $archive"
} elseif ($Action -eq 'restore') {
    if (!$Receipt) { throw 'Specify MODFW_RECEIPT.' }
    Invoke-VerifiedDelivery -Root $root -Restore $Receipt
} else {
    Invoke-VerifiedDelivery -Root $root -InstallDirectory $InstallDirectory -InitialInstall:($Action -eq 'install')
}
