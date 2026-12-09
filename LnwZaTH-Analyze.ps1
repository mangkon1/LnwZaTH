<#
  LnwZaTH session analyzer (Windows PowerShell 5.1+).
  Reads one performance session (logs\perf\<date>_<time>_<preset>\: perf.csv,
  summary.json, launch.json) and suggests tuning: image quality vs. frame rate.
  Prints the report and saves it as analysis.txt in the session folder.

    .\LnwZaTH-Analyze.ps1                 # the newest session
    .\LnwZaTH-Analyze.ps1 -Session <dir>  # a given session
    .\LnwZaTH.cmd -Analyze                # same as the first, from the launcher
#>
[CmdletBinding()]
param([string]$Session, [int]$SkipSeconds = 30)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
if (-not $Session) {
    $perf = Join-Path $Root 'logs\perf'
    if (Test-Path -LiteralPath $perf) {
        $d = Get-ChildItem -LiteralPath $perf -Directory | Sort-Object Name -Descending | Select-Object -First 1
        if ($d) { $Session = $d.FullName }
    }
}
if (-not $Session -or -not (Test-Path -LiteralPath $Session)) { return 'No performance session found (logs\perf\ is empty).' }

$out = New-Object System.Collections.Generic.List[string]
function Say([string]$t) { $out.Add($t) }
function Num($v) { $d = 0.0; if ([double]::TryParse([string]$v, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return $d }; return [double]::NaN }
function Avg($xs) { $a = @($xs | Where-Object { -not [double]::IsNaN($_) }); if ($a.Count -eq 0) { return [double]::NaN }; return ($a | Measure-Object -Average).Average }
function Pct($xs, [double]$p) { $a = @($xs | Where-Object { -not [double]::IsNaN($_) } | Sort-Object); if ($a.Count -eq 0) { return [double]::NaN }; return $a[[math]::Min($a.Count - 1, [math]::Floor($a.Count * $p))] }
function F($x, [int]$dec = 1) { if ([double]::IsNaN([double]$x)) { return '-' }; return ([double]$x).ToString("F$dec", [Globalization.CultureInfo]::InvariantCulture) }

$csvFile = Join-Path $Session 'perf.csv'
$sumFile = Join-Path $Session 'summary.json'
$launchFile = Join-Path $Session 'launch.json'
$launch = if (Test-Path -LiteralPath $launchFile) { Get-Content -LiteralPath $launchFile -Raw | ConvertFrom-Json } else { $null }
$sum = if (Test-Path -LiteralPath $sumFile) { Get-Content -LiteralPath $sumFile -Raw | ConvertFrom-Json } else { $null }
if (-not (Test-Path -LiteralPath $csvFile)) {
    return @("Session: $Session", 'perf.csv is missing: the game did not reach its first frame, or this LnwZaTH.exe was built without the performance log.')
}

$rows = @(Import-Csv -LiteralPath $csvFile | ForEach-Object {
        [pscustomobject]@{
            t = Num $_.t_s; frames = Num $_.frames; fps = Num $_.fps; shown = Num $_.shown_fps; avg = Num $_.avg_ms; p99 = Num $_.p99_ms
            max = Num $_.max_ms; hitches = Num $_.hitches; cpu = Num $_.cpu_ms; gpu = Num $_.gpu_wait_ms; busy = Num $_.gpu_busy_pct
            vram = Num $_.vram_used_mb; target = Num $_.vram_target_mb; budget = Num $_.vram_budget_mb; over = Num $_.over_target_looks
            compiling = Num $_.pipelines_waiting; draws = Num $_.draws; dropped = Num $_.dropped_draws; fg = Num $_.fg_x
        } })
$all = $rows.Count
# Gameplay seconds: past the start, with frames, not a load screen.
$play = @($rows | Where-Object { $_.t -ge $SkipSeconds -and $_.frames -gt 0 -and $_.fps -ge 5 })
if ($play.Count -lt 10) { $play = @($rows | Where-Object { $_.frames -gt 0 }) }
if ($play.Count -eq 0) { return @("Session: $Session", 'No frames were recorded.') }

$cap = if ($launch -and $launch.frame_rate) { [double]$launch.frame_rate } elseif ($sum -and $sum.settings.frame_rate_applied) { [double]$sum.settings.frame_rate_applied } else { 30 }
$mult = if ($launch -and $launch.multiplier) { [int]$launch.multiplier } else { 1 }
$fpsAvg = Avg ($play | ForEach-Object { $_.fps }); $fpsMed = Pct ($play | ForEach-Object { $_.fps }) 0.5
$fpsLow = Pct ($play | ForEach-Object { $_.fps }) 0.05
$shownAvg = Avg ($play | ForEach-Object { $_.shown })
$avgMs = Avg ($play | ForEach-Object { $_.avg }); $p99 = Avg ($play | ForEach-Object { $_.p99 })
$cpu = Avg ($play | ForEach-Object { $_.cpu }); $gpu = Avg ($play | ForEach-Object { $_.gpu }); $busy = Avg ($play | ForEach-Object { $_.busy })
$draws = Avg ($play | ForEach-Object { $_.draws }); $drawsPeak = ($play | Measure-Object draws -Maximum).Maximum
$vramPeak = ($play | Measure-Object vram -Maximum).Maximum; $budget = ($play | Measure-Object budget -Maximum).Maximum
$overSec = @($play | Where-Object { $_.over -gt 0 }).Count
# VRAM trend (larp #3949: usage that keeps climbing): median of the first and the last quarter
# of the played seconds, and whether most 10%-steps in between went up.
$vramRows = @($play | Where-Object { -not [double]::IsNaN($_.vram) -and $_.vram -gt 0 })
$vramCreep = [double]::NaN; $vramRising = $false
if ($vramRows.Count -ge 120) {
    $q = [math]::Floor($vramRows.Count / 4)
    $vramCreep = (Pct ($vramRows[($vramRows.Count - $q)..($vramRows.Count - 1)] | ForEach-Object { $_.vram }) 0.5) - (Pct ($vramRows[0..($q - 1)] | ForEach-Object { $_.vram }) 0.5)
    $step = [math]::Floor($vramRows.Count / 10); $ups = 0
    for ($i = 1; $i -lt 10; $i++) { if ($vramRows[$i * $step].vram -gt $vramRows[($i - 1) * $step].vram) { $ups++ } }
    $vramRising = ($vramCreep -ge 1024 -and $ups -ge 7)
}
$cardMb = if ($launch -and $launch.vram_gb) { 1024.0 * [double]$launch.vram_gb } else { [double]::NaN }
$vramNearFull = ($vramPeak -gt 0) -and (($budget -gt 0 -and $vramPeak -ge 0.92 * $budget) -or (-not [double]::IsNaN($cardMb) -and $vramPeak -ge $cardMb - 1536))
$compSec = @($play | Where-Object { $_.compiling -gt 0 }).Count
$hitches = ($play | Measure-Object hitches -Sum).Sum
$fgSeen = ($rows | Measure-Object fg -Maximum).Maximum
$minutes = [math]::Max(1.0, $play.Count / 60.0)
$low1 = if ($sum) { [double]$sum.low_1pct_fps } else { 1000.0 / [math]::Max(1, (Avg ($play | ForEach-Object { $_.max }))) }
$compileHitches = if ($sum) { [int]$sum.hitches_while_compiling } else { 0 }
$deviceRemoved = if ($sum) { [int]$sum.device_removed } else { 0 }

# Per second: what held the frame back.
$gpuBound = 0; $cpuBound = 0; $capped = 0
foreach ($r in $play) {
    if ($r.fps -ge 0.95 * $cap) { $capped++ }
    elseif (-not [double]::IsNaN($r.busy) -and $r.busy -ge 90) { $gpuBound++ }
    elseif ((-not [double]::IsNaN($r.busy) -and $r.busy -lt 80) -or ($r.cpu -ge 0.6 * $r.avg)) { $cpuBound++ }
    elseif ($r.gpu -ge 0.3 * $r.avg) { $gpuBound++ } else { $cpuBound++ }
}
$n = [double]$play.Count
$heavy = @($play | Where-Object { $_.draws -ge 10000 })

$name = Split-Path -Leaf $Session
Say "LnwZaTH session  $name"
Say ('=' * 64)
if ($launch) {
    Say ("Setup     : {0} | {1} | FSR {2} | max {3} ({4})" -f $launch.preset, $launch.resolution, $launch.upscaler_mode, $launch.max_fps, $launch.fps_mode)
    Say ("Plan      : {0}" -f $launch.plan)
    Say ("GPU       : {0}  driver {1}  {2} GB  monitor {3} Hz" -f $launch.gpu, $launch.driver, $launch.vram_gb, $launch.monitor_hz)
    if ($null -ne $launch.exit_code -and [int]$launch.exit_code -ne 0) { Say ("Exit code : {0}  (crash bundle in logs\crash\)" -f $launch.exit_code) }
}
Say ("Played    : {0} s analysed of {1} s recorded" -f $play.Count, $all)
Say ("Real FPS  : avg {0}  median {1}  worst 5% {2}  1% low {3}   (cap {4})" -f (F $fpsAvg), (F $fpsMed), (F $fpsLow), (F $low1), $cap)
Say ("Shown FPS : avg {0}   frame generation seen: {1}" -f (F $shownAvg), $(if ($fgSeen -gt 0) { "${fgSeen}x" } else { 'no' }))
Say ("Frame     : {0} ms avg, p99 {1} ms; CPU preparing {2} ms, GPU wait {3} ms, GPU busy {4}%" -f (F $avgMs 2), (F $p99 2), (F $cpu 2), (F $gpu 2), (F $busy 0))
Say ("Draws     : {0}/frame avg, peak {1}" -f (F $draws 0), (F $drawsPeak 0))
Say ("VRAM      : peak {0} MB of {1} MB budget; {2} s over the stream target; trend {3} MB (last vs first quarter){4}" -f (F $vramPeak 0), (F $budget 0), $overSec, (F $vramCreep 0), $(if ($vramRising) { ', still climbing' } else { '' }))
Say ("Hitches   : {0} ({1}/min), {2} while compiling shaders; {3} s with shaders compiling" -f $hitches, (F ($hitches / $minutes)), $compileHitches, $compSec)
Say ("Limited by: at cap {0}%  GPU {1}%  CPU/draw calls {2}%" -f (F (100 * $capped / $n) 0), (F (100 * $gpuBound / $n) 0), (F (100 * $cpuBound / $n) 0))
if ($heavy.Count -gt 0) {
    Say ("Heavy     : {0} s at >= 10k draws/frame averaged {1} real FPS (CPU preparing {2} ms)" -f $heavy.Count, (F (Avg ($heavy | ForEach-Object { $_.fps }))), (F (Avg ($heavy | ForEach-Object { $_.cpu })) 2))
}
Say ''
Say 'Suggestions'
Say ('-' * 64)
$tips = 0
function Tip([string]$t) { $script:tips++; Say ("{0}. {1}" -f $script:tips, $t) }

$preset = if ($launch) { [string]$launch.preset } else { '' }
$ladder = @('rx9060xt16-performance', 'rx9060xt16-balanced', 'rx9060xt16-quality')
$pi = [array]::IndexOf($ladder, $preset)
$reached = $fpsMed / $cap

if ($deviceRemoved -gt 0) {
    Tip 'The GPU device was removed (driver reset/crash). Step the preset down one level, update Radeon Adrenalin, and remove any GPU overclock/undervolt. Crash bundle: logs\crash\.'
}
if ($mult -gt 1 -and $fgSeen -eq 0) {
    if ($launch.frame_generator -eq 'fsr') { Tip 'Frame generation never ran. Check bin\fsr\amd_fidelityfx_loader_dx12.dll (FSR runtime), or set fg_engine=mvfg in LnwZaTH.ini (needs no DLL).' }
    else { Tip 'Frame generation never ran. Look in console.log for "frame generation" messages; try fg_engine=fsr (2x) in LnwZaTH.ini.' }
}
if ($reached -ge 0.95 -and $low1 -ge 0.75 * $cap -and ([double]::IsNaN($busy) -or $busy -lt 80)) {
    $more = @()
    if ($pi -ge 0 -and $pi -lt 2) { $more += "preset $($ladder[$pi + 1])" }
    elseif ($launch -and $launch.resolution -eq '1080p') { $more += 'resolution 1440p' }
    if ($mult -gt 1 -and $cap -lt 60) { $more += "a higher real cap (Max FPS one step up, or frame_generation=2x for a 60 real cap)" }
    if ($more.Count -gt 0) { Tip ("Headroom: the real cap held with the GPU {0}% busy. Try {1}." -f (F $busy 0), ($more -join ', or ')) }
    else { Tip 'The real cap held with headroom. Settings look right; raise Max FPS only if your monitor can show it.' }
} elseif ($reached -lt 0.9) {
    $holds = 30; foreach ($b in @(30, 40, 60)) { if ($fpsLow -ge 0.95 * $b) { $holds = $b } }
    if ($cpuBound -ge $gpuBound) {
        Tip ("CPU/draw-call bound ({0}% of seconds; {1} draws/frame, CPU preparing {2} of {3} ms). Lower upscaler quality or resolution will NOT help much here." -f (F (100 * $cpuBound / $n) 0), (F $draws 0), (F $cpu 1), (F $avgMs 1))
        if ($launch -and $launch.fps_mode -eq 'native') { Tip 'Use Frame Gen mode instead of Native: the game cannot hold its native cap on the CPU side.' }
        Tip ("Set a real cap that holds: about {0} FPS (worst 5% = {1}). Let frame generation multiply it (e.g. Max FPS {2} = {0} x {3})." -f $holds, (F $fpsLow), ($holds * [math]::Max(2, $mult)), [math]::Max(2, $mult))
        Tip 'In F10 (Untested page), shorter object/LOD distances cut draws per frame; close background apps that use the CPU.'
        if ($pi -ge 0 -and $pi -lt 2 -and $busy -lt 70) { Tip ("The GPU has spare time ({0}% busy): you can raise image quality (preset {1}) at almost no FPS cost." -f (F $busy 0), $ladder[$pi + 1]) }
    } else {
        $down = if ($pi -gt 0) { "preset $($ladder[$pi - 1])" } elseif ($launch -and $launch.resolution -ne '1080p') { 'resolution 1080p' } else { 'a lower Max FPS' }
        Tip ("GPU bound ({0}% of seconds, GPU {1}% busy). Try {2}; or keep quality and use a real cap of {3} with frame generation." -f (F (100 * $gpuBound / $n) 0), (F $busy 0), $down, $holds)
    }
}
if ($mult -gt 1 -and $fpsAvg -lt 40) {
    Tip ("Frame generation from {0} real FPS adds latency and artifacts; about 40+ real FPS feels best. Prefer a lower real cap that holds over a higher multiplier." -f (F $fpsAvg 0))
}
$vramAdvice = ''
$lowerRes = if ($launch -and $launch.resolution -eq '4k') { 'resolution 1440p' } elseif ($launch -and $launch.resolution -eq '1440p') { 'resolution 1080p' } else { 'a lower preset' }
if ($vramRising) {
    $vramAdvice = "VRAM kept climbing (+$(F ($vramCreep / 1024) 1) GB over the session, larp #3949): texture detail one level down in F10, or $lowerRes; restart the game after long sessions."
    Tip $vramAdvice
} elseif ($vramNearFull) {
    $vramAdvice = "VRAM near full (peak $(F ($vramPeak / 1024) 1) GB): texture detail one level down in F10, stream_budget=3000, or $lowerRes."
}
if ($budget -gt 0 -and ($overSec -gt 0.05 * $n -or $vramPeak -ge 0.95 * $budget)) {
    Tip ("VRAM pressure (peak {0} of {1} MB, {2} s over the target). Set stream_budget=3000 in LnwZaTH.ini, or texture detail '1 level down' in F10, or a lower preset." -f (F $vramPeak 0), (F $budget 0), $overSec)
} elseif ($budget -gt 0 -and $vramPeak -lt 0.7 * $budget -and $overSec -eq 0) {
    Tip ("VRAM headroom: {0} GB free at peak. Higher texture streaming (stream_budget=5000 or 6000) or a higher preset fits." -f (F (($budget - $vramPeak) / 1024) 1))
}
if ($compileHitches -gt 0 -and $compileHitches -ge 0.5 * $hitches) {
    Tip ("Most hitches ({0} of {1}) came while shaders compiled: normal on a first run or after a driver update. Play the same area again; keep clear_cache_on_change=1 so the cache is reset only on driver change." -f $compileHitches, $hitches)
} elseif ($hitches / $minutes -gt 2) {
    Tip ("Frequent hitches ({0}/min) not from shader compiles: keep Even frame pacing on, close overlays/recorders, and check heavy scenes (CPU preparing time)." -f (F ($hitches / $minutes)))
}
if ($low1 -gt 0 -and $fpsAvg -gt 0 -and $low1 -lt 0.5 * $fpsAvg) {
    Tip ("Uneven frames: 1% low {0} vs avg {1}. A lower real cap that holds gives smoother pacing than a higher one that is missed." -f (F $low1), (F $fpsAvg))
}
if ($tips -eq 0) { Tip 'Nothing stands out. Current settings are a good balance.' }
Say ''
Say ("Files: {0}" -f $Session)

# One-line verdict for the launcher (status bar and CPU tab).
$shares = [ordered]@{ cap = (100 * $capped / $n); gpu = (100 * $gpuBound / $n); cpu = (100 * $cpuBound / $n) }
$top = ($shares.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1)
$verdict = if ($top.Value -lt 50) { 'mixed' } else { $top.Key }
$verdictText = switch ($verdict) {
    'cpu' { 'CPU / draw-call bound' } 'gpu' { 'GPU bound' } 'cap' { 'Holding the FPS cap' } default { 'Mixed CPU / GPU limits' }
}
for ($i = 0; $i -lt $out.Count; $i++) { if ($out[$i].StartsWith('Limited by')) { $out.Insert($i + 1, ("VERDICT   : {0}" -f $verdictText).ToUpperInvariant()); break } }
$json = [ordered]@{
    schema = 'lnwzath-analysis-1'; session = $name; verdict = $verdict; verdict_text = $verdictText
    cap_pct = [math]::Round($shares.cap); gpu_pct = [math]::Round($shares.gpu); cpu_pct = [math]::Round($shares.cpu)
    real_fps = [math]::Round($fpsAvg, 1); shown_fps = [math]::Round($shownAvg, 1); low_1pct_fps = [math]::Round($low1, 1)
    cap = $cap; draws_avg = [math]::Round($draws); cpu_ms = [math]::Round($cpu, 2); gpu_busy_pct = $(if ([double]::IsNaN($busy)) { $null } else { [math]::Round($busy) })
    tips = $tips
    vram_peak_mb = $(if ($vramPeak -gt 0) { [math]::Round($vramPeak) } else { $null }); vram_budget_mb = $(if ($budget -gt 0) { [math]::Round($budget) } else { $null })
    vram_creep_mb = $(if ([double]::IsNaN($vramCreep)) { $null } else { [math]::Round($vramCreep) }); vram_rising = $vramRising; vram_near_full = [bool]$vramNearFull
    vram_advice = $vramAdvice
}
try { [IO.File]::WriteAllText((Join-Path $Session 'analysis.json'), ($json | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false))) } catch { }
try { [IO.File]::WriteAllText((Join-Path $Session 'analysis.txt'), (($out -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false))) } catch { }
return $out.ToArray()
