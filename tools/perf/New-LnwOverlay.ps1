<#
  LnwZaTH P3 overlay builder - creates a version-bound overlay package WITHOUT touching game files.
  An overlay is a folder (default <game>\lnwzath-overlay) with files + overlay-manifest.json:
  game_build, archive hashes, file list with SHA-256, and "enabled_by_default": false.
  A future patcher may only apply an overlay when the manifest's game_build and archive hashes match,
  after a dry-run, a backup and the user's confirmation (see docs/OVERLAY_SPEC.md).
    .\tools\perf\New-LnwOverlay.ps1 -OverlayId shadows-low -SourceDir .\overlay_files -GameDir "C:\Games\..." -OutDir .\dist\overlay-shadows-low
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$OverlayId,
    [Parameter(Mandatory = $true)][string]$SourceDir,
    [string]$GameDir = '',
    [Parameter(Mandatory = $true)][string]$OutDir,
    [string]$Description = ''
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) { throw 'source folder not found: ' + $SourceDir }
if ($OverlayId -notmatch '^[a-z0-9][a-z0-9._-]{1,40}$') { throw 'overlay id must be lowercase letters, digits, dot, dash or underscore' }
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$srcFull = (Get-Item -LiteralPath $SourceDir).FullName.TrimEnd('\')
$files = @(Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Force)
if ($files.Count -eq 0) { throw 'source folder has no files' }
$entries = @()
foreach ($f in $files) {
    $rel = $f.FullName.Substring($srcFull.Length).TrimStart('\')
    if ($rel -match '(^|\\|/)\.\.(\\|/)' -or [IO.Path]::IsPathRooted($rel)) { throw ('unsafe path: ' + $rel) }
    $dst = Join-Path $OutDir $rel
    $dstDir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
    Copy-Item -LiteralPath $f.FullName -Destination $dst -Force
    $entries += [ordered]@{ path = ($rel -replace '\\', '/'); bytes = [int64]$f.Length; sha256 = (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash.ToLowerInvariant() }
}
$build = ''
$archives = @()
if ($GameDir -and (Test-Path -LiteralPath $GameDir -PathType Container)) {
    $exe = Join-Path $GameDir 'game_scarlett_master.exe'
    if (Test-Path -LiteralPath $exe) {
        try { $build = ([string]([Diagnostics.FileVersionInfo]::GetVersionInfo($exe)).FileVersion).Trim() } catch { }
        if (-not $build) { $fi = Get-Item -LiteralPath $exe; $build = ('size-{0}-mtime-{1}' -f $fi.Length, $fi.LastWriteTimeUtc.ToString('yyyyMMddHHmmss')) }
    }
    foreach ($d in @($GameDir, (Join-Path $GameDir 'data'))) {
        if (-not (Test-Path -LiteralPath $d -PathType Container)) { continue }
        foreach ($a in @(Get-ChildItem -LiteralPath $d -Filter '*.rpf' -File -ErrorAction SilentlyContinue)) {
            $h = ''
            if ($a.Length -le 100MB) { try { $h = (Get-FileHash -LiteralPath $a.FullName -Algorithm SHA256).Hash.ToLowerInvariant() } catch { } }
            $archives += [ordered]@{ name = $a.Name; bytes = [int64]$a.Length; sha256 = $h }
        }
    }
}
$manifest = [ordered]@{
    schema = 'lnwzath-overlay-1'
    id = $OverlayId
    description = $Description
    game_build = $build
    archives = $archives
    enabled_by_default = $false
    dry_run_required = $true
    backup_required = $true
    created = (Get-Date).ToString('s')
    files = $entries
    apply_notes = 'Read docs/OVERLAY_SPEC.md. Applying an overlay requires matching game_build + archive hashes, a dry-run, a full backup (backups\game) and the user''s confirmation. Never modify an archive while the game is running.'
}
$manifestPath = Join-Path $OutDir 'overlay-manifest.json'
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
Write-Host ('overlay built: ' + $OutDir + ' (files ' + $entries.Count + ', game_build ' + $(if ($build) { $build } else { 'unknown' }) + ')')
Write-Host ('manifest sha256: ' + (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant())
