function Get-GameProfile([string]$Root, [string]$Game) {
    if ($Game -notmatch '^[A-Za-z0-9_-]+$') { throw "Invalid game identifier: $Game" }
    $path = Join-Path $Root "game-configs/$Game/game.json"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Unknown game: $Game" }
    return Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
}
