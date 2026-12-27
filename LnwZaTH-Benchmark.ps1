<#
  LnwZaTH benchmark helpers (optimization plan P0): environment snapshot,
  frame-time statistics from a PresentMon / frame-time CSV, and launch timing.
  Dot-sourced by LnwZaTH.ps1 and by tools\perf\*.ps1. Read-only except for the
  files it writes under logs\perf-baseline\ and docs\perf\raw\.

  Formulas (same as LnwZaTH-Analyze.ps1 for avg, 1% low and p99):
    avg FPS  = 1000 / mean(frame ms)
    1% low   = 1000 / mean(slowest 1% of frames)
    p95/p99  = sorted frame ms at ceil(n * 0.95) - 1 / ceil(n * 0.99) - 1
#>

function Get-LnwPercentile([double[]]$sorted, [double]$share) {
    $cnt = $sorted.Count
    if ($cnt -eq 0) { return [double]::NaN }
    return $sorted[[math]::Min($cnt - 1, [math]::Max(0, [math]::Ceiling($cnt * $share) - 1))]
}

function Measure-LnwFrameTimes([double[]]$ms, [string]$label = '') {
    $vals = @($ms | Where-Object { $_ -gt 0 -and $_ -lt 5000 })
    if ($vals.Count -lt 10) { return $null }
    $cnt = $vals.Count
    $sum = 0.0
    foreach ($one in $vals) { $sum += $one }
    $mean = $sum / $cnt
    $sorted = [double[]]($vals | Sort-Object)
    $slowCount = [math]::Max(1, [math]::Ceiling($cnt * 0.01))
    $slowSum = 0.0
    for ($idx = $cnt - $slowCount; $idx -lt $cnt; $idx++) { $slowSum += $sorted[$idx] }
    return [pscustomobject]@{
        label = $label; frames = $cnt
        avg_fps = [math]::Round(1000.0 / $mean, 2)
        low_1pct_fps = [math]::Round(1000.0 / ($slowSum / $slowCount), 2)
        p95_ms = [math]::Round((Get-LnwPercentile $sorted 0.95), 3)
        p99_ms = [math]::Round((Get-LnwPercentile $sorted 0.99), 3)
        mean_ms = [math]::Round($mean, 3)
    }
}

# Reads a frame-time CSV. Uses the first known column name.
function Read-LnwFrameTimesCsv([string]$file) {
    $rows = @(Import-Csv -LiteralPath $file)
    if ($rows.Count -eq 0) { return @() }
    $colName = $null
    foreach ($cand in @('MsBetweenPresents', 'msBetweenPresents', 'MsBetweenDisplayChange', 'FrameTime', 'frame_ms', 'frametime', 'ms')) {
        if ($rows[0].PSObject.Properties.Name -contains $cand) { $colName = $cand; break }
    }
    if (-not $colName) { return @() }
    $out = New-Object System.Collections.ArrayList
    foreach ($row in $rows) {
        $num = 0.0
        if ([double]::TryParse([string]$row.$colName, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$num)) { [void]$out.Add($num) }
    }
    return [double[]]$out.ToArray()
}

# Seconds from the first row to the first presented frame, when the CSV has a
# time column (PresentMon: TimeInSeconds / CPUStartTimeInSeconds).
function Get-LnwFirstFrameSeconds([string]$file) {
    try {
        $rows = @(Import-Csv -LiteralPath $file)
        if ($rows.Count -eq 0) { return $null }
        foreach ($cand in @('TimeInSeconds', 'CPUStartTimeInSeconds', 'time_s')) {
            if ($rows[0].PSObject.Properties.Name -contains $cand) {
                $num = 0.0
                if ([double]::TryParse([string]$rows[0].$cand, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$num)) { return $num }
            }
        }
    } catch { }
    return $null
}

# Environment snapshot (read-only). Missing items are written as "unknown".
function Get-LnwPerfEnvironment($gpu, $cpu) {
    $env0 = [ordered]@{ schema = 'lnwzath-perf-env-1'; captured = (Get-Date).ToString('s') }
    try { $os = Get-CimInstance Win32_OperatingSystem; $env0['windows'] = ('{0} build {1}' -f $os.Caption, $os.BuildNumber) } catch { $env0['windows'] = 'unknown' }
    if ($cpu) {
        $env0['cpu'] = $cpu.Name; $env0['cpu_cores'] = $cpu.Cores; $env0['cpu_threads'] = $cpu.Threads
        $env0['p_cores'] = $cpu.PCores; $env0['e_cores'] = $cpu.ECores; $env0['ram_gb'] = $cpu.RamGB
    }
    if ($gpu) {
        $env0['gpu'] = $gpu.Name; $env0['gpu_driver'] = $gpu.Driver; $env0['vram_gb'] = $gpu.VramGB
        $env0['refresh_hz'] = $gpu.RefreshHz
    }
    if (Get-Command Get-LnwActivePowerScheme -ErrorAction SilentlyContinue) { $pw = Get-LnwActivePowerScheme; $env0['power_scheme'] = $(if ($pw) { $pw } else { 'unknown' }) }
    if (Get-Command Get-LnwHagsState -ErrorAction SilentlyContinue) { $env0['hags'] = Get-LnwHagsState }
    if (Get-Command Get-LnwResizableBar -ErrorAction SilentlyContinue) { $rb = Get-LnwResizableBar $gpu; $env0['resizable_bar'] = $rb.State; $env0['resizable_bar_source'] = $rb.Source }
    try {
        $exeItem = Get-Item -LiteralPath (Join-Path $script:LnwPerfRoot 'bin\LnwZaTH.exe') -ErrorAction Stop
        $env0['engine_exe'] = ('{0} bytes, {1}' -f $exeItem.Length, $exeItem.LastWriteTime.ToString('s'))
    } catch { $env0['engine_exe'] = 'not found' }
    try {
        $head = (& git -C $script:LnwPerfRoot rev-parse --short HEAD 2>$null | Out-String).Trim()
        $env0['launcher_commit'] = $(if ($head) { $head } else { 'not a git checkout' })
    } catch { $env0['launcher_commit'] = 'not a git checkout' }
    return $env0
}

# Launch timing lines: logs\perf-baseline\launch-timing.csv
function Write-LnwLaunchTiming($row) {
    try {
        $dir = New-LnwPerfDir 'logs\perf-baseline'
        $file = Join-Path $dir 'launch-timing.csv'
        $cols = @('time', 'label', 'perf_ab', 'perf_profile', 'safe_mode', 'launch_to_process_ms', 'process_run_s', 'exit_code', 'sha_cache_hits', 'sha_cache_misses')
        if (-not (Test-Path -LiteralPath $file)) { [IO.File]::AppendAllText($file, (($cols -join ',') + "`r`n"), (New-Object System.Text.UTF8Encoding($false))) }
        $vals = foreach ($col in $cols) { ([string]$row[$col]) -replace ',', ';' }
        [IO.File]::AppendAllText($file, (($vals -join ',') + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}
