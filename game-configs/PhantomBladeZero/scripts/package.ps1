#Requires -Version 7.0
param([Parameter(Mandatory)][string]$BuildDirectory, [switch]$VerifyOnly)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'runtime.ps1')
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
if ($VerifyOnly) { $null = Get-PBZBuild $root $BuildDirectory; return }
$runtime = New-PBZRuntime $root $BuildDirectory
$gameProfile = Get-Content -Raw (Join-Path $PSScriptRoot '../game.json') | ConvertFrom-Json
$out = Join-Path $BuildDirectory 'packages'
$zip = Join-Path $out "PBZEditor-v$($gameProfile.mods.PBZEditor)-runtime.zip"
$tmp = Join-Path $out ([guid]::NewGuid().ToString('N') + '.tmp')
Assert-PBZPaths @($zip, $tmp)
[IO.Directory]::CreateDirectory($out) | Out-Null
try {
    [IO.Compression.ZipFile]::CreateFromDirectory($runtime, $tmp)
    [IO.File]::Move($tmp, $zip, $true)
} finally {
    if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
}
Write-Host "Packaged $zip"
