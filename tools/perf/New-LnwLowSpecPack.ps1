<#
  LnwZaTH P2 low-spec pack builder.
  Builds a pack folder + manifest from files the user is allowed to distribute (never game assets you
  cannot redistribute). The pack layout follows docs/LOWSPEC_PACK_SPEC.md and can be published through
  the same D:\LnwZaTHSUB repository as the language packs.
    .\tools\perf\New-LnwLowSpecPack.ps1 -Id lowtex-vram4 -Kind texture -Version 1.0.0 -GameBuild 1.0.0.0 -SourceDir .\my_pack_files -OutDir .\dist\lowtex-vram4
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Id,
    [Parameter(Mandatory = $true)][ValidateSet('texture', 'audio', 'config')][string]$Kind,
    [string]$Version = '1.0.0',
    [string]$GameBuild = '',
    [Parameter(Mandatory = $true)][string]$SourceDir,
    [Parameter(Mandatory = $true)][string]$OutDir,
    [string]$Description = '',
    [string]$Uninstall = 'Delete the pack folder and restore the backup made at install time (backups\packs\<id>-<time>).'
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) { throw 'source folder not found: ' + $SourceDir }
if ($Id -notmatch '^[a-z0-9][a-z0-9._-]{1,40}$') { throw 'pack id must be lowercase letters, digits, dot, dash or underscore' }
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$files = @(Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Force)
if ($files.Count -eq 0) { throw 'source folder has no files' }
$srcFull = (Get-Item -LiteralPath $SourceDir).FullName.TrimEnd('\')
$entries = @()
[long]$total = 0
foreach ($f in $files) {
    $rel = $f.FullName.Substring($srcFull.Length).TrimStart('\')
    if ($rel -match '(^|[\\/])\.\.([\\/]|$)') { throw ('unsafe relative path: ' + $rel) }
    $dst = Join-Path $OutDir $rel
    $dstDir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
    Copy-Item -LiteralPath $f.FullName -Destination $dst -Force
    $sha = (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash.ToLowerInvariant()
    $entries += [ordered]@{ path = ($rel -replace '\\', '/'); bytes = [int64]$f.Length; sha256 = $sha }
    $total += $f.Length
}
$manifest = [ordered]@{
    schema = 'lnwzath-lowspec-pack-1'
    id = $Id
    kind = $Kind
    version = $Version
    game_build = $GameBuild
    description = $Description
    uninstall = $Uninstall
    created = (Get-Date).ToString('s')
    total_bytes = $total
    files = $entries
}
$manifestPath = Join-Path $OutDir 'manifest.json'
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
$mhash = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host ('pack built: ' + $OutDir)
Write-Host ('files: ' + $entries.Count + ' total bytes: ' + $total)
Write-Host ('manifest sha256: ' + $mhash)
