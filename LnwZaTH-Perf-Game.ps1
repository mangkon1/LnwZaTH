<#
  LnwZaTH deep tuning helpers (optimization plan P3) - READ ONLY.
  Scans the game folder for archive files, records sizes/times/SHA-256 for small files only and writes
  a versioned mapping report (docs/perf/game_tables.<build>.json) that an overlay or a later patch
  would have to be bound to. Nothing here opens an archive for writing or changes a game file.
  The overlay itself is delivered as a spec + tooling (docs/OVERLAY_SPEC.md, tools/perf/New-LnwOverlay.ps1)
  and stays off by default; changing game data needs a backup, a hash manifest and the user's consent.
#>

function Invoke-LnwGameArchiveScan([string]$GameDir, $gpu) {
    if (-not $GameDir -or -not (Test-Path -LiteralPath $GameDir -PathType Container)) {
        return @{ Ok = $false; Why = 'game folder not found: ' + $GameDir }
    }
    $archives = New-Object System.Collections.ArrayList
    $dirs = @($GameDir, (Join-Path $GameDir 'data'))
    $totalFiles = 0
    foreach ($d in $dirs) {
        if (-not (Test-Path -LiteralPath $d -PathType Container)) { continue }
        $items = @(Get-ChildItem -LiteralPath $d -Filter '*.rpf' -File -ErrorAction SilentlyContinue)
        foreach ($it in $items) {
            $sha = ''
            if ($it.Length -le 100MB) { try { $sha = (Get-FileHash -LiteralPath $it.FullName -Algorithm SHA256).Hash.ToLowerInvariant() } catch { } }
            [void]$archives.Add([ordered]@{ name = $it.Name; path = $it.FullName; bytes = [int64]$it.Length; modified = $it.LastWriteTimeUtc.ToString('s'); sha256 = $sha; sha256_skipped_large = ($it.Length -gt 100MB) })
            $totalFiles++
        }
    }
    # Anything under an overlay folder is listed read-only too when present.
    $overlayDir = Join-Path $GameDir 'lnwzath-overlay'
    $overlayFiles = @()
    if (Test-Path -LiteralPath $overlayDir -PathType Container) {
        $overlayFiles = @(Get-ChildItem -LiteralPath $overlayDir -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName.Substring($overlayDir.Length).TrimStart('\', '/') })
    }
    $gv = @{ Build = ''; Source = '' }
    $cfgTmp = @{ game_dir = $GameDir }
    try { $gv = Get-LnwGameVersion $cfgTmp } catch { }
    $build = if ($gv.Build) { $gv.Build } else { 'unknown' }
    $safeBuild = ($build -replace '[^A-Za-z0-9._-]', '_')
    $report = [ordered]@{
        schema = 'lnwzath-game-tables-1'
        captured = (Get-Date).ToString('s')
        game_build = $build
        game_build_source = $gv.Source
        archive_hash_required = $true
        read_only = $true
        game_folder = $GameDir
        archives = @($archives)
        overlay_present = ($overlayFiles.Count -gt 0)
        overlay_files = @($overlayFiles)
        # Candidate tables for P3 tuning. None of these are applied; a value is only a candidate until a
        # build-bound overlay is tested with backup + game-version guard + rollback.
        candidate_settings = [ordered]@{
            draw_distance = @{ key = 'object_detail_distance'; state = 'not_applied' }
            streaming_budget = @{ key = 'streaming_budget_mb'; state = 'not_applied' }
            shadow = @{ key = 'shadow_tier'; state = 'not_applied' }
            texture = @{ key = 'texture_tier'; state = 'not_applied' }
            lod = @{ key = 'resolution_scale'; state = 'not_applied' }
            npc_crowd = @{ key = 'crowd_density'; state = 'not_applied' }
            worker_threads = @{ key = 'perf_mode'; state = 'not_applied' }
        }
        result = 'read-only scan only; no game file was modified'
    }
    $dir = New-LnwPerfDir 'docs\perf'
    $file = Join-Path $dir ('game_tables.{0}.json' -f $safeBuild)
    Write-LnwAtomicText $file ($report | ConvertTo-Json -Depth 6)
    return @{ Ok = $true; Path = $file; Archives = $archives.Count; Files = $totalFiles }
}
