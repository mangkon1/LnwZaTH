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
param([string]$Session, [int]$SkipSeconds = 30, [ValidateSet('', 'th', 'en')] [string]$Language = '')
. (Join-Path $PSScriptRoot 'lang\LnwZaTH-Lang.ps1')
# Language: -Language, else language= in LnwZaTH.ini, else Thai on a Thai Windows.
$langWanted = $Language
if (-not $langWanted) {
    $iniFile = Join-Path $PSScriptRoot 'LnwZaTH.ini'
    if (Test-Path -LiteralPath $iniFile) {
        foreach ($line in (Get-Content -LiteralPath $iniFile -ErrorAction SilentlyContinue)) { if ($line -match '^\s*language\s*=\s*(th|en)\s*$') { $langWanted = $Matches[1] } }
    }
}
[void](Set-LnwLanguage $langWanted)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
if (-not $Session) {
    $perf = Join-Path $Root 'logs\perf'
    if (Test-Path -LiteralPath $perf) {
        $d = Get-ChildItem -LiteralPath $perf -Directory | Sort-Object Name -Descending | Select-Object -First 1
        if ($d) { $Session = $d.FullName }
    }
}
if (-not $Session -or -not (Test-Path -LiteralPath $Session)) { return (T 'an.no_session') }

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
    return @((T 'an.session' $Session), (T 'an.no_csv'))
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
if ($play.Count -eq 0) { return @((T 'an.session' $Session), (T 'an.no_frames')) }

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
Say (T 'an.title' $name)
Say ('=' * 64)
if ($launch) {
    Say (T 'an.setup' $launch.preset, $launch.resolution, $launch.upscaler_mode, $launch.max_fps, $launch.fps_mode)
    Say (T 'an.plan' $launch.plan)
    Say (T 'an.gpu' $launch.gpu, $launch.driver, $launch.vram_gb, $launch.monitor_hz)
    if ($null -ne $launch.exit_code -and [int]$launch.exit_code -ne 0) { Say (T 'an.exit' $launch.exit_code) }
}
Say (T 'an.played' $play.Count, $all)
Say (T 'an.real' (F $fpsAvg), (F $fpsMed), (F $fpsLow), (F $low1), $cap)
Say (T 'an.shown' (F $shownAvg), $(if ($fgSeen -gt 0) { "${fgSeen}x" } else { T 'an.no' }))
Say (T 'an.frame' (F $avgMs 2), (F $p99 2), (F $cpu 2), (F $gpu 2), (F $busy 0))
Say (T 'an.draws' (F $draws 0), (F $drawsPeak 0))
Say (T 'an.vram' (F $vramPeak 0), (F $budget 0), $overSec, (F $vramCreep 0), $(if ($vramRising) { T 'an.climbing' } else { '' }))
Say (T 'an.hitches' $hitches, (F ($hitches / $minutes)), $compileHitches, $compSec)
Say (T 'an.limited' (F (100 * $capped / $n) 0), (F (100 * $gpuBound / $n) 0), (F (100 * $cpuBound / $n) 0))
if ($heavy.Count -gt 0) {
    Say (T 'an.heavy' $heavy.Count, (F (Avg ($heavy | ForEach-Object { $_.fps }))), (F (Avg ($heavy | ForEach-Object { $_.cpu })) 2))
}
Say ''
Say (T 'an.suggestions')
Say ('-' * 64)
$tips = 0
function Tip([string]$t) { $script:tips++; Say ("{0}. {1}" -f $script:tips, $t) }

$preset = if ($launch) { [string]$launch.preset } else { '' }
# The ladder of the preset's own vendor (NVIDIA presets rtx4070-12-*, AMD rx9060xt16-*).
$ladder = if ($preset -like 'rtx4070-12-*' -or ([string]$launch.gpu_vendor -eq 'nvidia' -and $preset -notlike 'rx9060xt16-*')) { @('rtx4070-12-performance', 'rtx4070-12-balanced', 'rtx4070-12-quality') } else { @('rx9060xt16-performance', 'rx9060xt16-balanced', 'rx9060xt16-quality') }
$pi = [array]::IndexOf($ladder, $preset)
$reached = $fpsMed / $cap

if ($deviceRemoved -gt 0) {
    Tip (T 'tip.device_removed')
}
if ($mult -gt 1 -and $fgSeen -eq 0) {
    if ($launch.frame_generator -eq 'fsr') { Tip (T 'tip.fg_fsr') }
    else { Tip (T 'tip.fg_other') }
}
if ($reached -ge 0.95 -and $low1 -ge 0.75 * $cap -and ([double]::IsNaN($busy) -or $busy -lt 80)) {
    $more = @()
    if ($pi -ge 0 -and $pi -lt 2) { $more += (T 'tip.preset' $ladder[$pi + 1]) }
    elseif ($launch -and $launch.resolution -eq '1080p') { $more += (T 'tip.res' '1440p') }
    if ($mult -gt 1 -and $cap -lt 60) { $more += (T 'tip.higher_cap') }
    if ($more.Count -gt 0) { Tip (T 'tip.headroom_more' (F $busy 0), ($more -join (T 'list.or'))) }
    else { Tip (T 'tip.headroom') }
} elseif ($reached -lt 0.9) {
    $holds = 30; foreach ($b in @(30, 40, 60)) { if ($fpsLow -ge 0.95 * $b) { $holds = $b } }
    if ($cpuBound -ge $gpuBound) {
        Tip (T 'tip.cpu_bound' (F (100 * $cpuBound / $n) 0), (F $draws 0), (F $cpu 1), (F $avgMs 1))
        if ($launch -and $launch.fps_mode -eq 'native') { Tip (T 'tip.use_framegen') }
        Tip (T 'tip.real_cap' $holds, (F $fpsLow), (($holds * [math]::Max(2, $mult))), ([math]::Max(2, $mult)))
        Tip (T 'tip.f10_lod')
        if ($pi -ge 0 -and $pi -lt 2 -and $busy -lt 70) { Tip (T 'tip.gpu_spare' (F $busy 0), $ladder[$pi + 1]) }
    } else {
        $down = if ($pi -gt 0) { T 'tip.preset' $ladder[$pi - 1] } elseif ($launch -and $launch.resolution -ne '1080p') { T 'tip.res' '1080p' } else { T 'tip.lower_max' }
        Tip (T 'tip.gpu_bound' (F (100 * $gpuBound / $n) 0), (F $busy 0), $down, $holds)
    }
}
if ($mult -gt 1 -and $fpsAvg -lt 40) {
    Tip (T 'tip.fg_low' (F $fpsAvg 0))
}
$vramAdvice = ''
$lowerRes = if ($launch -and $launch.resolution -eq '4k') { T 'tip.res' '1440p' } elseif ($launch -and $launch.resolution -eq '1440p') { T 'tip.res' '1080p' } else { T 'tip.lower_preset' }
if ($vramRising) {
    $vramAdvice = T 'tip.vram_rising' (F ($vramCreep / 1024) 1) $lowerRes
    Tip $vramAdvice
} elseif ($vramNearFull) {
    $vramAdvice = T 'tip.vram_near_full' (F ($vramPeak / 1024) 1) $lowerRes
}
if ($budget -gt 0 -and ($overSec -gt 0.05 * $n -or $vramPeak -ge 0.95 * $budget)) {
    Tip (T 'tip.vram_pressure' (F $vramPeak 0), (F $budget 0), $overSec)
} elseif ($budget -gt 0 -and $vramPeak -lt 0.7 * $budget -and $overSec -eq 0) {
    Tip (T 'tip.vram_headroom' (F (($budget - $vramPeak) / 1024) 1))
}
if ($compileHitches -gt 0 -and $compileHitches -ge 0.5 * $hitches) {
    Tip (T 'tip.compile_hitches' $compileHitches, $hitches)
} elseif ($hitches / $minutes -gt 2) {
    Tip (T 'tip.hitches' (F ($hitches / $minutes)))
}
if ($low1 -gt 0 -and $fpsAvg -gt 0 -and $low1 -lt 0.5 * $fpsAvg) {
    Tip (T 'tip.uneven' (F $low1), (F $fpsAvg))
}
if ($tips -eq 0) { Tip (T 'tip.ok') }
Say ''
Say (T 'an.files' $Session)

# One-line verdict for the launcher (status bar and CPU tab).
$shares = [ordered]@{ cap = (100 * $capped / $n); gpu = (100 * $gpuBound / $n); cpu = (100 * $cpuBound / $n) }
$top = ($shares.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1)
$verdict = if ($top.Value -lt 50) { 'mixed' } else { $top.Key }
$verdictText = T ('verdict.' + $verdict)
$limitedPrefix = ((T 'an.limited' '0', '0', '0') -split '0')[0]
for ($i = 0; $i -lt $out.Count; $i++) { if ($limitedPrefix -and $out[$i].StartsWith($limitedPrefix)) { $out.Insert($i + 1, (T 'verdict.prefix' $verdictText).ToUpperInvariant()); break } }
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
