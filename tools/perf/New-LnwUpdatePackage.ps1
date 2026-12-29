<#
  Builds an offline update package (zip + lnwzath-update-manifest.json + .sha256) from a folder.
  Import with: LnwZaTH.cmd -NoGui -AutoUpdate -OfflineUpdate <zip> -OfflineUpdateSha256 <sha256>
  The installer checks the zip SHA-256, then every file against the manifest, backs up replaced files
  and swaps atomically. Keep the package contents to launcher files (no user ini, no game files).
    .\tools\perf\New-LnwUpdatePackage.ps1 -SourceDir .\repo-checkout -OutFile .\dist\LnwZaTH-update.zip
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$SourceDir, [Parameter(Mandatory = $true)][string]$OutFile, [string]$EntryPrefix = 'LnwZaTH-main')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) { throw 'source folder not found: ' + $SourceDir }
if (-not (Test-Path -LiteralPath (Join-Path $SourceDir 'LnwZaTH.ps1'))) { throw 'source folder has no LnwZaTH.ps1' }
$outDir = Split-Path -Parent $OutFile
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile -Force }
$srcFull = (Get-Item -LiteralPath $SourceDir).FullName.TrimEnd('\')
$files = @(Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.FullName -notmatch '\\(backups|logs|cache|cache\.prev|bin|data|mods)\\' })
$map = [ordered]@{}
$zip = [System.IO.Compression.ZipFile]::Open($OutFile, 'Create')
try {
    foreach ($f in $files) {
        $rel = ($f.FullName.Substring($srcFull.Length).TrimStart('\') -replace '\\', '/')
        if ($rel -eq 'lnwzath-update-manifest.json') { continue }
        $leaf = Split-Path -Leaf $rel
        if ($leaf -like '*.ini' -and $leaf -ine 'LnwZaTH.default.ini') { continue }
        $map[$rel] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        $entry = $zip.CreateEntry($EntryPrefix.TrimEnd('/') + '/' + $rel)
        $in = [IO.File]::OpenRead($f.FullName)
        try { $out = $entry.Open(); try { $in.CopyTo($out) } finally { $out.Close() } } finally { $in.Close() }
    }
    $man = [ordered]@{ schema = 'lnwzath-update-manifest-1'; created = (Get-Date).ToString('s'); files = $map }
    $manEntry = $zip.CreateEntry(($EntryPrefix.TrimEnd('/') + '/lnwzath-update-manifest.json'))
    $sw = New-Object IO.StreamWriter($manEntry.Open(), (New-Object System.Text.UTF8Encoding($false)))
    try { $sw.Write(($man | ConvertTo-Json -Depth 4)) } finally { $sw.Close() }
} finally { $zip.Dispose() }
$sha = (Get-FileHash -LiteralPath $OutFile -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText($OutFile + '.sha256', $sha, (New-Object System.Text.UTF8Encoding($false)))
Write-Host ('package: ' + $OutFile + ' (' + $map.Count + ' files)')
Write-Host ('sha256: ' + $sha)
Write-Host ('import: LnwZaTH.cmd -NoGui -OfflineUpdate "' + $OutFile + '" -OfflineUpdateSha256 ' + $sha)
