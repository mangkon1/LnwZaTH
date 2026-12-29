<#
  LnwZaTH P2 low-spec pack installer (tooling).
  Verifies manifest hashes, backs up every file it would replace, installs only into the game folder
  path named by the pack (never while the game is running), and can uninstall from the backup.
  It does not create game assets: a pack must come from files the user is allowed to use.
    .\tools\perf\Install-LnwLowSpecPack.ps1 -PackDir .\dist\lowtex-vram4 -GameDir "C:\Games\..." [-WhatIf] [-Uninstall]
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$PackDir,
    [Parameter(Mandatory = $true)][string]$GameDir,
    [switch]$WhatIf,
    [switch]$Uninstall,
    [string]$BackupRoot = ''
)
$ErrorActionPreference = 'Stop'
$manifestPath = Join-Path $PackDir 'manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) { throw 'manifest.json not found in ' + $PackDir }
$man = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
if ([string]$man.schema -ne 'lnwzath-lowspec-pack-1') { throw 'unsupported pack schema' }
if (-not (Test-Path -LiteralPath $GameDir -PathType Container)) { throw 'game folder not found: ' + $GameDir }
if (Get-Process -Name 'game_scarlett_master' -ErrorAction SilentlyContinue) { throw 'the game is running; close it before installing a pack' }
$packBase = if ($BackupRoot) { $BackupRoot } else { Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'backups\packs' }
$backupRoot = Join-Path $packBase ($man.id + '-' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
if ($Uninstall) {
    $latest = @(Get-ChildItem -LiteralPath $packBase -Directory -Filter ($man.id + '-*') -ErrorAction SilentlyContinue | Sort-Object Name -Descending) | Select-Object -First 1
    if (-not $latest) { throw 'no install backup found for pack ' + $man.id }
    foreach ($f in @($man.files)) {
        $rel = [string]$f.path
        if ($rel -match '(^|[\\/])\.\.([\\/]|$)' -or [IO.Path]::IsPathRooted($rel)) { throw ('unsafe path in manifest: ' + $rel) }
        $dest = Join-Path $GameDir ($rel -replace '/', '\')
        $bk = Join-Path $latest.FullName ($rel -replace '/', '\')
        if (Test-Path -LiteralPath $bk) { Copy-Item -LiteralPath $bk -Destination $dest -Force; Write-Host ('restored ' + $rel) }
        else { Write-Host ('no backup for ' + $rel + ' (skipped)') }
    }
    Write-Host 'uninstall done'
    exit 0
}
# verify first (all or nothing)
foreach ($f in @($man.files)) {
    $rel = [string]$f.path
    if ($rel -match '(^|[\\/])\.\.([\\/]|$)' -or [IO.Path]::IsPathRooted($rel)) { throw ('unsafe path in manifest: ' + $rel) }
    $src = Join-Path $PackDir ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { throw ('pack file missing: ' + $rel) }
    $sha = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($sha -ne ([string]$f.sha256).ToLowerInvariant()) { throw ('hash mismatch: ' + $rel) }
}
if ($WhatIf) { Write-Host ('Would install ' + @($man.files).Count + ' file(s) into ' + $GameDir + ' with backup in ' + $backupRoot); exit 0 }
if (-not (Test-Path -LiteralPath $backupRoot)) { New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null }
foreach ($f in @($man.files)) {
    $rel = [string]$f.path
    $src = Join-Path $PackDir ($rel -replace '/', '\')
    $dest = Join-Path $GameDir ($rel -replace '/', '\')
    $bk = Join-Path $backupRoot ($rel -replace '/', '\')
    $bkDir = Split-Path -Parent $bk
    if (-not (Test-Path -LiteralPath $bkDir)) { New-Item -ItemType Directory -Path $bkDir -Force | Out-Null }
    if (Test-Path -LiteralPath $dest) { Copy-Item -LiteralPath $dest -Destination $bk -Force } else { [IO.File]::WriteAllText($bk + '.absent', 'absent', (New-Object System.Text.UTF8Encoding($false))) }
    $dstDir = Split-Path -Parent $dest
    if (-not (Test-Path -LiteralPath $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
    Copy-Item -LiteralPath $src -Destination $dest -Force
    Write-Host ('installed ' + $rel)
}
Write-Host ('backup: ' + $backupRoot)
Write-Host 'Install complete. Uninstall with -Uninstall, or restore files from the backup folder.'
