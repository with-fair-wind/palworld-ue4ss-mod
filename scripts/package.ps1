#Requires -Version 7.0
# Archive verified runtime trees or standalone DLLs. Never write to an installation.
[CmdletBinding(DefaultParameterSetName='Package')]
param(
    [Parameter(Mandatory)][string]$Game,
    [Parameter(Mandatory,ParameterSetName='Package')][Parameter(ParameterSetName='Clean')][string]$Mod,
    [Parameter(Mandatory,ParameterSetName='Package')][string]$Version,
    [Parameter(Mandatory,ParameterSetName='Package')][string]$Revision,
    [Parameter(Mandatory,ParameterSetName='Package')][string]$Dll,
    [Parameter(Mandatory,ParameterSetName='Package')][string]$Out,
    [Parameter(Mandatory,ParameterSetName='Runtime')][switch]$Runtime,
    [Parameter(Mandatory,ParameterSetName='Runtime')][string]$BuildDirectory,
    [Parameter(Mandatory,ParameterSetName='Clean')][switch]$Clean,
    [Parameter(ParameterSetName='Clean')][switch]$Apply
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/game.ps1"
$config = Get-GameProfile $root $Game
if ($Mod -and $Mod -cnotin $config.mods.Keys) { throw 'Unknown mod.' }

function Get-EntryHash([IO.Compression.ZipArchive]$Zip, [string]$Name) {
    $stream = $Zip.GetEntry($Name).Open()
    try { return (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
    finally { $stream.Dispose() }
}

# Check every ancestor before reading a legacy file. Never follow a junction into another tree.
function Test-LocalFile([string]$Relative) {
    $path = $root
    foreach ($part in $Relative.Split('/')) {
        $path = Join-Path $path $part
        if (!(Test-Path -LiteralPath $path) -or
            ((Get-Item -Force -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            return $false
        }
    }
    return Test-Path -LiteralPath $path -PathType Leaf
}

if ($Clean) {
    $packages = "$($config.buildDirectory)/packages"
    foreach ($name in $config.mods.Keys) {
        if ($Mod -and $name -cne $Mod) { continue }
        $archive = "$packages/$name-v$($config.mods[$name]).zip"
        if (!(Test-LocalFile $archive)) { continue }
        $zip = [IO.Compression.ZipFile]::OpenRead("$root/$archive")
        try {
            if ($zip.Entries.Count -ne 3) { continue }
            foreach ($leaf in 'dlls/main.dll','enabled.txt','build-info.json') {
                $entry = "$name/$leaf"
                $file = "$packages/stage/$name/$entry"
                if (!(Test-LocalFile $file) -or !$zip.GetEntry($entry) -or
                    (Get-FileHash -LiteralPath "$root/$file").Hash -ne (Get-EntryHash $zip $entry)) { continue }
                if ($Apply) { Remove-Item -LiteralPath "$root/$file" -ErrorAction Stop }
                Write-Output $file
            }
        } finally { $zip.Dispose() }
    }
    return
}

if ($config.delivery -eq 'verified-runtime') {
    . "$PSScriptRoot/providers/$Game.ps1"
    if ($Runtime) {
        $tree = New-VerifiedRuntime $root $BuildDirectory
        $Out = Join-Path $BuildDirectory 'packages'
        $archive = Join-Path $Out "$($config.runtimeName)-v$($config.mods[$config.runtimeName])-runtime.zip"
        $temp = Join-Path $Out ([IO.Path]::GetRandomFileName())
        Assert-VerifiedPaths @($archive,$temp)
        [IO.Directory]::CreateDirectory($Out) | Out-Null
        try {
            [IO.Compression.ZipFile]::CreateFromDirectory($tree,$temp)
            [IO.File]::Move($temp,$archive,$true)
        } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
        Write-Host "Packaged $archive"
        return
    }
    $null = Get-VerifiedBuild $root (Split-Path $Out -Parent)
} elseif ($Runtime) { throw "No runtime package for $Game." }

. "$PSScriptRoot/dependencies.ps1"
if ($Version -cne $config.mods[$Mod] -or $Revision -cne $config.commit -or
    (Get-DependencyCommit (Join-Path $root $config.source)) -cne $Revision) {
    throw 'Version or UE4SS revision changed. Reconfigure before packaging.'
}
$info = [ordered]@{game=$Game; mod=$Mod; version=$Version; ue4ssCommit=$Revision
    dllSha256=(Get-FileHash -LiteralPath $Dll).Hash.ToLowerInvariant()}
[IO.Directory]::CreateDirectory($Out) | Out-Null
$archive = Join-Path $Out "$Mod-v$Version.zip"
$temp = Join-Path $Out ([IO.Path]::GetRandomFileName())
$zip = [IO.Compression.ZipFile]::Open($temp, 'Create')
try {
    try {
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$Dll,"$Mod/dlls/main.dll") | Out-Null
        $zip.CreateEntry("$Mod/enabled.txt") | Out-Null
        $writer = [IO.StreamWriter]::new($zip.CreateEntry("$Mod/build-info.json").Open())
        try { $writer.Write(($info | ConvertTo-Json -Compress) + [char]10) }
        finally { $writer.Dispose() }
    } finally { $zip.Dispose() }
    $zip = [IO.Compression.ZipFile]::OpenRead($temp)
    try {
        if ($zip.Entries.Count -ne 3 -or !$zip.GetEntry("$Mod/build-info.json") -or
            !$zip.GetEntry("$Mod/enabled.txt") -or
            (Get-EntryHash $zip "$Mod/dlls/main.dll") -ne $info.dllSha256) { throw 'Invalid archive.' }
    } finally { $zip.Dispose() }
    [IO.File]::Move($temp,$archive,$true)
    Write-Host "Packaged $archive"
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
}
