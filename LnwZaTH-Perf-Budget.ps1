<#
  LnwZaTH performance budget model (optimization plan P2/P5): predicts VRAM / RAM / CPU load from the
  current settings, compares it with the headroom of this PC, reports a range (+/-), a status
  (ok / low / over), 1-2 recommendations and recalculates instantly when a setting changes.
  The numbers are a guide, not a measurement: they start from conservative constants, the model can be
  replaced by docs/perf/budget_model.json and adjusted per PC with docs/perf/budget_calibration.json.
  Pure functions (no UI, no system writes) so the logic tests can call them directly.
#>

$script:LnwBudgetModelVersion = 1

function Get-LnwBudgetModelDefault {
    return @{
        schema = 'lnwzath-budget-model-1'
        version = 1
        base = @{ vram_mb = 5600; ram_mb = 6200; cpu_points = 55 }
        # deltas from the base setting: resolution_scale=100, texture=high, shadow=high, rt=off, crowd=high, fps_cap=60
        texture_tier  = @{ low = @{ vram = -1500; ram = -900; cpu = 0 }; medium = @{ vram = -750; ram = -420; cpu = 0 }; high = @{ vram = 0; ram = 0; cpu = 0 } }
        shadow_tier   = @{ low = @{ vram = -350; ram = -120; cpu = -6 }; medium = @{ vram = -180; ram = -60; cpu = -3 }; high = @{ vram = 0; ram = 0; cpu = 0 } }
        ray_tracing   = @{ off = @{ vram = 0; ram = 0; cpu = 0 }; on = @{ vram = 900; ram = 250; cpu = 8 } }
        crowd_density = @{ low = @{ vram = -250; ram = -800; cpu = -8 }; medium = @{ vram = -120; ram = -400; cpu = -4 }; high = @{ vram = 0; ram = 0; cpu = 0 } }
        resolution    = @{ vram_factor = 1.1; ram_mb_per_pct = 12; cpu_per_pct = 0.22 }
        fps_cap       = @{ '0' = 0; '30' = -8; '45' = -5; '60' = 0; '90' = 4; '120' = 6; '144' = 8; '240' = 10 }
        uncertainty   = @{ vram_pct = 12; ram_pct = 10; cpu_pct = 20 }
        reserve       = @{ vram_ratio = 0.12; vram_min_mb = 700; ram_mb = 2560; cpu_margin_pct = 20 }
        thresholds    = @{ ok_max_pct = 75; low_max_pct = 90 }
        launcher_vram_mb = 250
        launcher_ram_mb = 350
    }
}

# Loads docs/perf/budget_model.json when present (validated) and merges it over the defaults.
function Get-LnwBudgetModel {
    $model = Get-LnwBudgetModelDefault
    $file = Get-LnwPerfPath 'docs\perf\budget_model.json'
    if (Test-Path -LiteralPath $file) {
        try {
            $ext = [IO.File]::ReadAllText($file) | ConvertFrom-Json
            if ($ext.schema -and [string]$ext.schema -ne 'lnwzath-budget-model-1') { return $model }
            if ($ext.version) { $model.version = [int]$ext.version }
            foreach ($sec in @('base', 'uncertainty', 'reserve', 'thresholds')) {
                if ($ext.$sec) { foreach ($p in $ext.$sec.PSObject.Properties) { $model[$sec][$p.Name] = [double]$p.Value } }
            }
            foreach ($sec in @('texture_tier', 'shadow_tier', 'ray_tracing', 'crowd_density')) {
                if ($ext.$sec) { foreach ($k in $ext.$sec.PSObject.Properties) { foreach ($q in $k.Value.PSObject.Properties) { $model[$sec][$k.Name][$q.Name] = [double]$q.Value } } }
            }
            if ($ext.fps_cap) { foreach ($p in $ext.fps_cap.PSObject.Properties) { $model.fps_cap[$p.Name] = [double]$p.Value } }
            if ($ext.launcher_vram_mb) { $model.launcher_vram_mb = [double]$ext.launcher_vram_mb }
            if ($ext.launcher_ram_mb) { $model.launcher_ram_mb = [double]$ext.launcher_ram_mb }
        } catch { }
    }
    return $model
}

# Calibration for this hardware fingerprint (docs/perf/budget_calibration.json), or $null.
function Get-LnwBudgetCalibration($gpu, $cpu) {
    $file = Get-LnwPerfPath 'docs\perf\budget_calibration.json'
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    try {
        $obj = [IO.File]::ReadAllText($file) | ConvertFrom-Json
        $fp = Get-LnwHardwareFingerprint $gpu $cpu
        $rec = @($obj.records | Where-Object { $_.fingerprint -eq $fp.fingerprint } | Sort-Object { [datetime]$_.time } -Descending | Select-Object -First 1)
        if ($rec.Count -eq 0) { return $null }
        return $rec[0]
    } catch { return $null }
}

function Get-LnwPresetScalePct([string]$presetKey) {
    try {
        if (Get-Command Get-PresetScaleValue -ErrorAction SilentlyContinue) { return [double](Get-PresetScaleValue $presetKey) }
    } catch { }
    return 100.0
}

# Resolves the settings the estimate uses. $overrides (e.g. a slider value before it is saved) wins.
function Resolve-LnwBudgetSettings($cfg, $overrides = @{}) {
    $get = {
        param($k)
        if ($overrides -and $overrides.ContainsKey($k)) { return [string]$overrides[$k] }
        if ($cfg -and $cfg.Contains($k) -and $null -ne $cfg[$k]) { return [string]$cfg[$k] }
        return ''
    }
    $preset = & $get 'preset'
    $resScale = & $get 'resolution_scale'
    $resScaleAuto = (-not $resScale -or $resScale -eq 'auto')
    if ($resScaleAuto) {
        $resScale = 'auto'
        $scalePct = 67.0
        $sc = ''
        try { if ($script:Presets -and $script:Presets.Contains($preset)) { $sc = [string]$script:Presets[$preset].Scale } } catch { $sc = '' }
        if (-not $sc) {
            # Same mapping as $Presets in LnwZaTH.ps1, by name (lets tools/tests call the model without loading the launcher).
            if ($preset -ieq 'rtx4070-12-quality' -or $preset -ieq 'rtx4070-12-balanced' -or $preset -ieq 'amd16-quality') { $sc = 'quality' }
            elseif ($preset -ieq 'rtx4070-12-performance' -or $preset -ieq 'amd16-balanced' -or $preset -ieq 'lowvram-8gb') { $sc = 'balanced' }
            elseif ($preset -ieq 'amd16-performance' -or $preset -ieq 'lowend') { $sc = 'performance' }
            else { $sc = 'quality' }
        }
        switch ($sc) { 'quality' { $scalePct = 67.0 } 'balanced' { $scalePct = 58.0 } 'performance' { $scalePct = 50.0 } default { $scalePct = 100.0 } }
    } else {
        $n = 0.0
        if (-not [double]::TryParse($resScale, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { $n = 100.0 }
        $scalePct = [math]::Min(100.0, [math]::Max(30.0, $n))
    }
    $pick = { param($v, $allowed, $def) if ($v -in $allowed) { return $v } else { return $def } }
    $tex = & $pick (& $get 'texture_tier') @('low', 'medium', 'high') 'high'
    $sha = & $pick (& $get 'shadow_tier') @('low', 'medium', 'high') 'high'
    $rt = & $pick (& $get 'ray_tracing') @('off', 'on') 'off'
    $crowd = & $pick (& $get 'crowd_density') @('low', 'medium', 'high') 'high'
    $stream = & $get 'streaming_budget_mb'
    $res = & $get 'resolution'; if ($res -notin @('1080p', '1440p', '4k')) { $res = '1080p' }
    $resFactor = switch ($res) { '1440p' { 1.45 } '4k' { 2.1 } default { 1.0 } }
    $perfAb = & $get 'perf_ab'; if ($perfAb -notin @('on', 'off')) { $perfAb = 'on' }
    $perfOn = ($perfAb -ne 'off')
    $fpsCapRaw = if ($perfOn) { & $get 'fps_cap' } else { '0' }
    if ($fpsCapRaw -notmatch '^\d+$') { $fpsCapRaw = '0' }
    $fpsCap = [int]$fpsCapRaw; if ($fpsCap -gt 240) { $fpsCap = 240 }
    $maxStr = & $get 'max_fps'
    $maxNum = 60
    # unlimited = no cap; the estimate uses the 60 Hz screen target, not 240, so the CPU model stays sane.
    if ($maxStr -eq 'unlimited') { $maxNum = 60 } elseif ($maxStr -match '^\d+$') { $maxNum = [int]$maxStr }
    $fpsTarget = if ($fpsCap -gt 0) { $fpsCap } else { $maxNum }
    $fg = & $get 'frame_generation'; if ($fg -notin @('off', '2x', '3x', '4x', 'auto')) { $fg = 'auto' }
    $caRaw = & $get 'cpu_assist'; if ($caRaw -notin @('on', 'off', 'auto')) { $caRaw = 'auto' }
    $tweak = {
        param($k, $def)
        if (-not $perfOn) { return $def }
        $v = & $get $k
        if ($v) { return $v } else { return $def }
    }
    $affinity = & $tweak 'affinity_mode' 'off'
    $powerThrottle = & $tweak 'power_throttling' 'unchanged'
    $powerPlan = & $tweak 'power_plan_mode' 'unchanged'
    $dvr = & $tweak 'game_dvr' 'unchanged'
    $dgpu = & $tweak 'dgpu_preference' 'unchanged'
    $experience = & $get 'experience'
    $ps5Untested = ((& $get 'ps5_fidelity_untested') -eq 'on')
    $protagonist = & $get 'protagonist'; if ($protagonist -notin @('lucia', 'mandy')) { $protagonist = 'lucia' }
    return @{
        ResolutionScalePct = [double]$scalePct; ResolutionScaleAuto = [bool]$resScaleAuto; Texture = $tex; Shadow = $sha; RayTracing = $rt; Crowd = $crowd
        FpsCap = [string]$fpsCap; FpsApplied = [int]$fpsTarget; MaxFps = [int]$maxNum; FrameGen = $fg
        StreamingBudgetMb = $stream; Preset = $preset; Resolution = $res; ResolutionFactor = [double]$resFactor
        CpuAssistRaw = $caRaw; PerfAb = $perfAb; PerfOn = $perfOn
        Affinity = $affinity; PowerThrottling = $powerThrottle; PowerPlan = $powerPlan; GameDvr = $dvr; Dgpu = $dgpu
        Experience = $experience; Ps5Untested = [bool]$ps5Untested; Protagonist = $protagonist
    }
}

# Main estimate. Returns a hashtable with used / cap / left / range / status / recommendations.
function Get-LnwBudgetEstimate($cfg, $gpu, $cpu, $overrides = @{}) {
    $model = Get-LnwBudgetModel
    $s = Resolve-LnwBudgetSettings $cfg $overrides
    # PS5-class fidelity card (safe redesign): DLSS/FSR Quality (never DLAA/native) + tested picture
    # keys only (texture full, upscaler sharpening 0.2, crowd 50%, traffic 50%), DLSS 4.5 preset K. The engine's untested keys are an opt-in
    # (ps5_fidelity_untested=on) and modelled as extra VRAM/CPU with a warning.
    $expNow = [string]$s.Experience
    $pmNow = ''
    try { if ($cfg -and $cfg.Contains('perf_mode')) { $pmNow = [string]$cfg['perf_mode'] } } catch { }
    $ps5 = ($expNow -eq 'ps5_fidelity30') -or ($pmNow -eq 'ps5-fidelity')
    $ps5Untested = [bool]($ps5 -and $s.Ps5Untested)
    $resFactor = [double]$s.ResolutionFactor; if ($resFactor -le 0) { $resFactor = 1.0 }
    $baseV = [double]$model.base.vram_mb * $resFactor; $baseR = [double]$model.base.ram_mb; $baseC = [double]$model.base.cpu_points
    $dV = 0.0; $dR = 0.0; $dC = 0.0
    $deltaItems = New-Object System.Collections.ArrayList
    $addDelta = {
        param([string]$label, [double]$dv, [double]$dr, [double]$dc)
        if ([math]::Abs($dv) -ge 1.0 -or [math]::Abs($dr) -ge 1.0 -or [math]::Abs($dc) -ge 0.05) {
            [void]$deltaItems.Add(@{ Label = $label; VramMB = [double]$dv; RamMB = [double]$dr; CpuPts = [double]$dc })
        }
    }
    & $addDelta ('resolution ' + [string]$s.Resolution) (($resFactor - 1.0) * [double]$model.base.vram_mb) (($resFactor - 1.0) * 800.0) (($resFactor - 1.0) * 4.0)
    $dR += ($resFactor - 1.0) * 800.0
    $dC += ($resFactor - 1.0) * 4.0
    $tv = [double]$model.texture_tier[$s.Texture].vram; $tr = [double]$model.texture_tier[$s.Texture].ram; $tc = [double]$model.texture_tier[$s.Texture].cpu
    & $addDelta ('texture ' + $s.Texture) $tv $tr $tc
    $dV += $tv; $dR += $tr; $dC += $tc
    $sv = [double]$model.shadow_tier[$s.Shadow].vram; $sr = [double]$model.shadow_tier[$s.Shadow].ram; $sc2 = [double]$model.shadow_tier[$s.Shadow].cpu
    & $addDelta ('shadow ' + $s.Shadow) $sv $sr $sc2
    $dV += $sv; $dR += $sr; $dC += $sc2
    $rv = [double]$model.ray_tracing[$s.RayTracing].vram; $rr = [double]$model.ray_tracing[$s.RayTracing].ram; $rc = [double]$model.ray_tracing[$s.RayTracing].cpu
    & $addDelta ('ray_tracing ' + $s.RayTracing) $rv $rr $rc
    $dV += $rv; $dR += $rr; $dC += $rc
    $cv = [double]$model.crowd_density[$s.Crowd].vram; $cr = [double]$model.crowd_density[$s.Crowd].ram; $cc = [double]$model.crowd_density[$s.Crowd].cpu
    & $addDelta ('crowd ' + $s.Crowd) $cv $cr $cc
    $dV += $cv; $dR += $cr; $dC += $cc
    $scaleFactor = 1.0 - ((100.0 - $s.ResolutionScalePct) / 100.0) * [double]$model.resolution.vram_factor
    if ($scaleFactor -lt 0.35) { $scaleFactor = 0.35 }
    $drop = 100.0 - $s.ResolutionScalePct
    $scaleLabel = 'scale ' + [math]::Round($s.ResolutionScalePct) + '%'
    & $addDelta $scaleLabel ($baseV * ($scaleFactor - 1.0)) (-1.0 * $drop * [double]$model.resolution.ram_mb_per_pct) (-1.0 * $drop * [double]$model.resolution.cpu_per_pct)
    $dV += $baseV * ($scaleFactor - 1.0)
    $dR += -1.0 * $drop * [double]$model.resolution.ram_mb_per_pct
    $dC += -1.0 * $drop * [double]$model.resolution.cpu_per_pct
    $fpsNow = [int]$s.FpsApplied
    $fpsDelta = 0.0
    if ($model.fps_cap.ContainsKey([string]$fpsNow)) { $fpsDelta = [double]$model.fps_cap[[string]$fpsNow] }
    elseif ($fpsNow -le 30) { $fpsDelta = -8.0 }
    elseif ($fpsNow -le 45) { $fpsDelta = -5.0 }
    elseif ($fpsNow -le 60) { $fpsDelta = 0.0 }
    elseif ($fpsNow -le 90) { $fpsDelta = 4.0 }
    elseif ($fpsNow -le 120) { $fpsDelta = 6.0 }
    elseif ($fpsNow -le 144) { $fpsDelta = 8.0 }
    else { $fpsDelta = 10.0 }
    & $addDelta ('fps ' + $fpsNow) 0 0 $fpsDelta
    $dC += $fpsDelta
    # frame generation cost (GPU + a little CPU)
    $fgV = 0.0; $fgC = 0.0
    switch ([string]$s.FrameGen) {
        '2x' { $fgV = 250.0; $fgC = 2.0 }
        '3x' { $fgV = 380.0; $fgC = 3.0 }
        '4x' { $fgV = 500.0; $fgC = 4.0 }
        '5x' { $fgV = 600.0; $fgC = 4.0 }
        '6x' { $fgV = 700.0; $fgC = 4.5 }
        'auto' { $fgV = 200.0; $fgC = 1.0 }
    }
    if ($fgV -gt 0) { & $addDelta ('frame_gen ' + [string]$s.FrameGen) $fgV 0 $fgC }
    $dV += $fgV; $dC += $fgC
    # CPU assist (launcher setting; auto follows Get-CpuAssist when the launcher is loaded)
    $cpuAssistActive = $false
    if ([string]$s.CpuAssistRaw -eq 'on') { $cpuAssistActive = $true }
    elseif ([string]$s.CpuAssistRaw -eq 'auto') {
        try { if (Get-Command Get-CpuAssist -ErrorAction SilentlyContinue) { $cpuAssistActive = [bool](Get-CpuAssist $cfg $cpu $gpu).Active } } catch { $cpuAssistActive = $false }
    }
    if ($cpuAssistActive) { $dV -= 150.0; $dR -= 300.0; $dC -= 10.0; & $addDelta 'cpu_assist on' -150.0 -300.0 -10.0 }
    # PS5-class fidelity picture cost (RT directional/local shadows high, ultra volumetrics, high/ultra
    # texture streaming and shadows, model's RT off baseline is lifted here).
    if ($ps5) {
        if ($ps5Untested) { $dV += 500.0; $dR += 100.0; $dC += 2.0; & $addDelta 'ps5 untested keys ON (high texture distances/shadows: GPU + VRAM risk)' 500.0 100.0 2.0 }
        $dV -= 100.0; $dR -= 400.0; $dC -= 4.0
        & $addDelta 'ps5-fidelity (tested keys: texture full, sharpening 0.2, crowd 50%, traffic 50%)' -100.0 -400.0 -4.0
    }
    # Pro Mode tweaks with a measurable resource effect (only when perf_ab is on)
    $tweakNotes = New-Object System.Collections.ArrayList
    if ([string]$s.PerfAb -eq 'off') { [void]$tweakNotes.Add('perf_ab=off: tweaks ignored') }
    elseif ($s.PerfOn) {
        if ([string]$s.Affinity -ne 'off') { $dC -= 2.0; [void]$tweakNotes.Add('affinity=' + [string]$s.Affinity + ' (CPU -2)'); & $addDelta ('affinity=' + [string]$s.Affinity) 0 0 -2.0 }
        if ([string]$s.PowerThrottling -eq 'off') { $dC -= 1.5; [void]$tweakNotes.Add('power_throttling=off (CPU -1.5)'); & $addDelta 'power_throttling=off' 0 0 -1.5 }
        if ([string]$s.PowerPlan -eq 'high_performance') { $dC -= 2.0; [void]$tweakNotes.Add('power_plan=high_performance (CPU -2)'); & $addDelta 'power_plan=high_performance' 0 0 -2.0 }
        if ([string]$s.GameDvr -eq 'off') { $dC -= 1.0; [void]$tweakNotes.Add('game_dvr=off (CPU -1)'); & $addDelta 'game_dvr=off' 0 0 -1.0 }
        if ([string]$s.Dgpu -eq 'force') { $dV -= 100.0; [void]$tweakNotes.Add('dgpu=force (VRAM -100MB)'); & $addDelta 'dgpu=force' -100.0 0 0 }
    }
    $vramEst = $baseV + $dV + [double]$model.launcher_vram_mb
    $ramEst = $baseR + $dR + [double]$model.launcher_ram_mb
    $cpuEst = $baseC + $dC
    if ($s.StreamingBudgetMb -match '^\d+$') {
        $sb = [double]$s.StreamingBudgetMb
        if ($vramEst -lt ($sb + 1200.0)) { $vramEst = $sb + 1200.0 }
    }
    if ($cpuEst -lt 5.0) { $cpuEst = 5.0 }
    if ($ramEst -lt 1500.0) { $ramEst = 1500.0 }
    if ($vramEst -lt 800.0) { $vramEst = 800.0 }
    # calibration for this hardware fingerprint
    $cal = Get-LnwBudgetCalibration $gpu $cpu
    if ($cal) {
        if ($cal.vram_scale) { $vramEst = $vramEst * [double]$cal.vram_scale }
        if ($cal.ram_scale) { $ramEst = $ramEst * [double]$cal.ram_scale }
        if ($cal.cpu_scale) { $cpuEst = $cpuEst * [double]$cal.cpu_scale }
    }
    # caps
    $vramGb = $(if ($gpu) { [double]$gpu.VramGB } else { 0.0 })
    $ramGb = $(if ($cpu) { [double]$cpu.RamGB } else { 0.0 })
    $vramCap = 0.0; $ramCap = 0.0; $cpuCap = 100.0 - [double]$model.reserve.cpu_margin_pct
    if ($vramGb -gt 0) {
        $reserve = [math]::Max([double]$model.reserve.vram_min_mb, $vramGb * 1024.0 * [double]$model.reserve.vram_ratio)
        $vramCap = [math]::Max(512.0, ($vramGb * 1024.0 * 0.85) - $reserve + 0.0)
        if ($vramCap -lt 512.0) { $vramCap = 512.0 }
    }
    if ($ramGb -gt 0) { $ramCap = [math]::Max(1024.0, ($ramGb * 1024.0) - [double]$model.reserve.ram_mb) }
    $uV = $(if ($vramCap -gt 0) { 100.0 * $vramEst / $vramCap } else { 0.0 })
    $uR = $(if ($ramCap -gt 0) { 100.0 * $ramEst / $ramCap } else { 0.0 })
    $uC = 100.0 * $cpuEst / $cpuCap
    $worst = [math]::Max($uV, [math]::Max($uR, $uC))
    $okMax = [double]$model.thresholds.ok_max_pct; $lowMax = [double]$model.thresholds.low_max_pct
    $status = if ($worst -le $okMax) { 'ok' } elseif ($worst -le $lowMax) { 'low' } else { 'over' }
    $uncV = [double]$model.uncertainty.vram_pct / 100.0; $uncR = [double]$model.uncertainty.ram_pct / 100.0; $uncC = [double]$model.uncertainty.cpu_pct / 100.0
    # recommendations (at most 2) when not ok
    $recs = New-Object System.Collections.ArrayList
    if ($status -ne 'ok') {
        if ($uV -ge $uR -and $uV -ge $uC) {
            if ($s.RayTracing -eq 'on' -and $recs.Count -lt 2) { [void]$recs.Add('ปิด ray tracing (ลด VRAM ประมาณ 0.9 GB และภาระ CPU)') }
            if ($s.Texture -eq 'high' -and $recs.Count -lt 2) { [void]$recs.Add('ลด texture 1 ขั้น (high -> medium ลด VRAM ประมาณ 0.75 GB)') }
            if ($s.ResolutionScalePct -gt 60 -and $recs.Count -lt 2) { [void]$recs.Add('ลด resolution scale ลง 10% (ลด VRAM ประมาณ 10-20% และ CPU เล็กน้อย)') }
            if ($s.Crowd -eq 'high' -and $recs.Count -lt 2) { [void]$recs.Add('ลด crowd density เป็น medium (ลด RAM/CPU ในฉากคนเยอะ)') }
        } elseif ($uR -ge $uC) {
            if ($s.Crowd -eq 'high' -and $recs.Count -lt 2) { [void]$recs.Add('ลด crowd density (RAM ลดประมาณ 0.4 GB)') }
            if ($recs.Count -lt 2) { [void]$recs.Add('ปิดแอปพื้นหลังที่ไม่ใช้เพื่อคืน RAM ให้ระบบ') }
        } else {
            if ([int]$s.FpsApplied -gt 45 -and $recs.Count -lt 2) { [void]$recs.Add('ลด FPS cap (เช่น 60 -> 45) หรือใช้ CPU assist') }
            if ($s.Shadow -eq 'high' -and $recs.Count -lt 2) { [void]$recs.Add('ลด shadow 1 ขั้น (ลดภาระ CPU เล็กน้อย)') }
            if ($recs.Count -eq 0) { [void]$recs.Add('ใช้ CPU assist หรือลดรายละเอียดฉาก') }
        }
    }
    if ($recs.Count -eq 0) { [void]$recs.Add('ยังมีที่ว่างสำหรับแคชและฉากคนเยอะ') }
    $profile = if ($cfg -and $cfg.Contains('perf_profile')) { [string]$cfg['perf_profile'] } else { 'auto' }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $fmtV = { param($mb) [string]::Format($inv, '{0:0.0} GB', $mb / 1024.0) }
    $vLo = $vramEst * (1.0 - $uncV); $vHi = $vramEst * (1.0 + $uncV)
    $rLo = $ramEst * (1.0 - $uncR); $rHi = $ramEst * (1.0 + $uncR)
    $cLo = $cpuEst * (1.0 - $uncC); $cHi = $cpuEst * (1.0 + $uncC)
    $statusText = switch ($status) { 'ok' { 'พอดี' } 'low' { 'ใกล้เต็ม' } default { 'เกิน' } }
    $target = Get-LnwPerfProfileTarget $profile
    $recText = @($recs)
    $factors = New-Object System.Collections.ArrayList
    [void]$factors.Add(('experience=' + $(if ([string]$s.Experience) { [string]$s.Experience } else { 'custom' })))
    [void]$factors.Add(('protagonist=' + [string]$s.Protagonist + ' (Mandy uses the mandy-love mod; Lucia = default/no mod)'))
    [void]$factors.Add(('preset=' + [string]$s.Preset + ' (scale ' + [math]::Round([double]$s.ResolutionScalePct) + '%)'))
    [void]$factors.Add('resolution=' + [string]$s.Resolution)
    [void]$factors.Add('cpu_assist=' + $(if ($cpuAssistActive) { 'on' } else { 'off' }))
    [void]$factors.Add('fps=' + [string]$s.FpsApplied)
    [void]$factors.Add('frame_gen=' + [string]$s.FrameGen)
    if ($ps5) {
        [void]$factors.Add('ps5-fidelity: DLSS 4.5 Quality (preset K, sharpening 0.2), FPS unlocked (unlimited), Frame Gen 2x + Reflex Boost, tested picture keys only (texture full, crowd 50%, traffic 50%)')
        if ($ps5Untested) { [void]$factors.Add('ps5 untested keys ON (WARNING: may starve texture streaming / missing textures)') }
    }
    if ($s.Texture -ne 'high') { [void]$factors.Add('texture=' + [string]$s.Texture) }
    if ($s.Shadow -ne 'high') { [void]$factors.Add('shadow=' + [string]$s.Shadow) }
    if ($s.RayTracing -ne 'off') { [void]$factors.Add('ray_tracing=' + [string]$s.RayTracing) }
    if ($s.Crowd -ne 'high') { [void]$factors.Add('crowd=' + [string]$s.Crowd) }
    foreach ($tn in $tweakNotes) { [void]$factors.Add([string]$tn) }
    $factorsText = ($factors -join ' • ')
    # Human-readable deltas of every factor versus the model's base setting.
    $deltaTexts = New-Object System.Collections.ArrayList
    foreach ($it in $deltaItems) {
        $parts = @()
        $vv = [double]$it.VramMB
        if ([math]::Abs($vv) -ge 1.0) {
            $sg = if ($vv -gt 0) { '+' } else { '-' }; $av = [math]::Abs($vv)
            if ($av -ge 1000.0) { $parts += ('{0}{1} GB VRAM' -f $sg, [string]::Format($inv, '{0:0.00}', $av / 1024.0)) }
            else { $parts += ('{0}{1} MB VRAM' -f $sg, [string]::Format($inv, '{0:0}', $av)) }
        }
        $rrv = [double]$it.RamMB
        if ([math]::Abs($rrv) -ge 1.0) {
            $sg = if ($rrv -gt 0) { '+' } else { '-' }; $av = [math]::Abs($rrv)
            if ($av -ge 1000.0) { $parts += ('{0}{1} GB RAM' -f $sg, [string]::Format($inv, '{0:0.00}', $av / 1024.0)) }
            else { $parts += ('{0}{1} MB RAM' -f $sg, [string]::Format($inv, '{0:0}', $av)) }
        }
        $ccv = [double]$it.CpuPts
        if ([math]::Abs($ccv) -ge 0.05) {
            $sg = if ($ccv -gt 0) { '+' } else { '-' }
            $parts += ('{0}{1} CPU' -f $sg, [string]::Format($inv, '{0:0.#}', [math]::Abs($ccv)))
        }
        if ($parts.Count -gt 0) { [void]$deltaTexts.Add(('{0}: {1}' -f [string]$it.Label, ($parts -join ' '))) }
    }
    $deltasText = ($deltaTexts -join ' • ')
    return @{
        ModelVersion = $model.version; Profile = $profile; ProfileText = $target.Text
        Settings = $s; FpsApplied = [int]$s.FpsApplied; Factors = @($factors); FactorsText = $factorsText; CpuAssistActive = $cpuAssistActive
        Deltas = @($deltaItems); DeltasText = $deltasText
        VramEstMB = [math]::Round($vramEst); VramLoMB = [math]::Round($vLo); VramHiMB = [math]::Round($vHi); VramCapMB = [math]::Round($vramCap); VramPct = [math]::Round($uV); VramLeftMB = [math]::Round($vramCap - $vramEst)
        RamEstMB = [math]::Round($ramEst); RamLoMB = [math]::Round($rLo); RamHiMB = [math]::Round($rHi); RamCapMB = [math]::Round($ramCap); RamPct = [math]::Round($uR); RamLeftMB = [math]::Round($ramCap - $ramEst)
        CpuEst = [math]::Round($cpuEst, 1); CpuLo = [math]::Round($cLo, 1); CpuHi = [math]::Round($cHi, 1); CpuCap = [math]::Round($cpuCap, 1); CpuPct = [math]::Round($uC); CpuLeft = [math]::Round($cpuCap - $cpuEst, 1)
        Status = $status; StatusText = $statusText; WorstPct = [math]::Round($worst); Recommendations = $recText
        Calibrated = [bool]($null -ne $cal)
        VramText = ('{0}-{1} / {2} ({3}%)' -f (& $fmtV $vLo), (& $fmtV $vHi), $(if ($vramCap -gt 0) { & $fmtV $vramCap } else { '-' }), [math]::Round($uV))
        RamText = ('{0}-{1} / {2} ({3}%)' -f (& $fmtV $rLo), (& $fmtV $rHi), $(if ($ramCap -gt 0) { & $fmtV $ramCap } else { '-' }), [math]::Round($uR))
        CpuText = ('{0}-{1} / {2} ({3}%)' -f [math]::Round($cLo), [math]::Round($cHi), [math]::Round($cpuCap), [math]::Round($uC))
    }
}

function Format-LnwBudgetReport($be) {
    $out = New-Object System.Collections.ArrayList
    [void]$out.Add('LnwZaTH budget estimate (model v' + $be.ModelVersion + ', profile ' + $be.Profile + ')')
    [void]$out.Add('  ' + $be.ProfileText)
    [void]$out.Add('  VRAM: ' + $be.VramText + '  [est ' + $be.VramEstMB + ' MB, cap ' + $be.VramCapMB + ' MB, left ' + $be.VramLeftMB + ' MB]')
    [void]$out.Add('  RAM:  ' + $be.RamText + '  [est ' + $be.RamEstMB + ' MB, cap ' + $be.RamCapMB + ' MB, left ' + $be.RamLeftMB + ' MB]')
    [void]$out.Add('  CPU:  ' + $be.CpuText + '  [est ' + $be.CpuEst + ' points, cap ' + $be.CpuCap + ' points]')
    [void]$out.Add('  status: ' + $be.StatusText + ' (' + $be.Status + ', worst ' + $be.WorstPct + '%' + ')' + $(if ($be.Calibrated) { ' [calibrated for this PC]' } else { ' [model not calibrated]' }))
    if ($be.FactorsText) { [void]$out.Add('  factors: ' + $be.FactorsText) }
    if ($be.DeltasText) { [void]$out.Add('  deltas vs base: ' + $be.DeltasText) }
    foreach ($r in $be.Recommendations) { [void]$out.Add('  advice: ' + $r) }
    return @($out)
}

# ---------------------------------------------------------------- calibration
# Reads a frames summary CSV (columns avg_fps, low_1pct_fps, p99_ms from Measure-LnwZaTH-Frames.ps1)
# or a plain number, records it for this hardware fingerprint and scales the model accordingly.
function Set-LnwBudgetCalibration([string]$Source, $cfg, $gpu, $cpu) {
    $avg = 0.0
    try {
        if (Test-Path -LiteralPath $Source) {
            $rows = @(Import-Csv -LiteralPath $Source)
            if ($rows.Count -gt 0) {
                $col = $rows[0].PSObject.Properties.Name | Where-Object { $_ -in @('avg_fps', 'avgFPS', 'AvgFps') } | Select-Object -First 1
                if ($col) { [void][double]::TryParse([string]$rows[0].$col, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$avg) }
            }
        } else {
            [void][double]::TryParse($Source, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$avg)
        }
    } catch { }
    if ($avg -le 0) { return @{ Ok = $false; Why = 'no usable avg_fps in ' + $Source } }
    $fp = Get-LnwHardwareFingerprint $gpu $cpu
    $file = Get-LnwPerfPath 'docs\perf\budget_calibration.json'
    $store = @{ schema = 'lnwzath-budget-calibration-1'; records = @() }
    if (Test-Path -LiteralPath $file) { try { $store = [IO.File]::ReadAllText($file) | ConvertFrom-Json } catch { } }
    $recs = New-Object System.Collections.ArrayList
    foreach ($r in @($store.records)) { if ($r) { [void]$recs.Add($r) } }
    foreach ($r in $recs) { if ($r.fingerprint -eq $fp.fingerprint) { $r.active = $false } }
    # Simple calibration: a measured average below 30 FPS on this PC raises the estimated CPU load 15%,
    # 30-50 keeps the model, above 50 lowers CPU points 10%. The VRAM/RAM estimates keep the model.
    $cpuScale = 1.0
    if ($avg -lt 30) { $cpuScale = 1.15 } elseif ($avg -gt 50) { $cpuScale = 0.90 }
    [void]$recs.Add(@{ time = (Get-Date).ToString('s'); fingerprint = $fp.fingerprint; hardware = ($fp.cpu + ' / ' + $fp.gpu); avg_fps = [math]::Round($avg, 2); vram_scale = 1.0; ram_scale = 1.0; cpu_scale = $cpuScale; active = $true; model_version = $script:LnwBudgetModelVersion })
    $out = @{ schema = 'lnwzath-budget-calibration-1'; records = @($recs) }
    $dir = Split-Path -Parent $file
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    if (Get-Command Write-LnwAtomicText -ErrorAction SilentlyContinue) { Write-LnwAtomicText $file ($out | ConvertTo-Json -Depth 6) }
    else { [IO.File]::WriteAllText($file, ($out | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false))) }
    return @{ Ok = $true; Path = $file; Summary = ('avg_fps=' + [math]::Round($avg, 2) + ' cpu_scale=' + $cpuScale + ' fingerprint=' + $fp.fingerprint) }
}

# ---------------------------------------------------------------- community presets (P2.5)
function Get-LnwCommunityPresetList($gpu) {
    $file = Get-LnwPerfPath 'docs\perf\community_gpu_presets.json'
    if (-not (Test-Path -LiteralPath $file)) { return @() }
    try {
        $doc = [IO.File]::ReadAllText($file) | ConvertFrom-Json
        if ([string]$doc.schema_version -ne '1') { return @() }
        $vendor = $(if ($gpu) { [string]$gpu.Vendor } else { '' })
        $vram = $(if ($gpu) { [double]$gpu.VramGB } else { 0.0 })
        $out = New-Object System.Collections.ArrayList
        foreach ($p in @($doc.presets)) {
            $matchVendor = [string]$p.gpu_match.vendor
            $minV = [double]$p.gpu_match.vram_min_gb
            if ($matchVendor -and $vendor -and $matchVendor -ne $vendor -and $matchVendor -ne 'any') { continue }
            if ($vram -gt 0 -and $vram -lt $minV) { continue }
            [void]$out.Add([pscustomobject]@{ id = [string]$p.id; vendor = $matchVendor; vram_min_gb = $minV; preset = [string]$p.preset; confidence = [string]$p.confidence; note = [string]$p.submitter_note; sha256 = [string]$p.sha256 })
        }
        return @($out)
    } catch { return @() }
}

function Get-LnwCommunityPresetHash([string]$Id, [string]$Vendor, [double]$VramMin, [string]$Preset, [string]$Confidence) {
    $canon = 'v1|{0}|{1}|{2}|{3}|{4}' -f $Id.ToLowerInvariant(), $Vendor.ToLowerInvariant(), [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', $VramMin), $Preset.ToLowerInvariant(), $Confidence.ToLowerInvariant()
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($canon))) -replace '-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

# Applies a community preset (allowlist: preset key only). Backs up the ini first, returns diff.
function Apply-LnwCommunityPreset($cfg, [string]$Id, $gpu, [string]$iniPath) {
    $file = Get-LnwPerfPath 'docs\perf\community_gpu_presets.json'
    if (-not (Test-Path -LiteralPath $file)) { return @{ Ok = $false; Why = 'community_gpu_presets.json not found' } }
    try {
        $doc = [IO.File]::ReadAllText($file) | ConvertFrom-Json
        $entry = @($doc.presets | Where-Object { [string]$_.id -eq $Id }) | Select-Object -First 1
        if (-not $entry) { return @{ Ok = $false; Why = 'preset id not found: ' + $Id } }
        $hash = Get-LnwCommunityPresetHash ([string]$entry.id) ([string]$entry.gpu_match.vendor) ([double]$entry.gpu_match.vram_min_gb) ([string]$entry.preset) ([string]$entry.confidence)
        if ($hash -ne ([string]$entry.sha256).ToLowerInvariant()) { return @{ Ok = $false; Why = 'preset sha256 mismatch' } }
        $allowed = @('auto', 'rtx4070-12-quality', 'rtx4070-12-balanced', 'rtx4070-12-performance', 'amd16-quality', 'amd16-balanced', 'amd16-performance', 'lowvram-8gb', 'lowend')
        if ([string]$entry.preset -notin $allowed) { return @{ Ok = $false; Why = 'preset not in allowlist' } }
        $backup = ''
        if ($iniPath -and (Test-Path -LiteralPath $iniPath)) { $backup = [string](Backup-LnwIni $iniPath 20 'community-preset') }
        $old = [string]$cfg['preset']
        $cfg['preset'] = [string]$entry.preset
        return @{ Ok = $true; Preset = [string]$entry.preset; Backup = $backup; Old = $old }
    } catch { return @{ Ok = $false; Why = $_.Exception.Message } }
}

# ---------------------------------------------------------------- export / import settings (P2.6)
$script:LnwSettingsExportKeys = @('preset', 'resolution', 'max_fps', 'fps_mode', 'frame_generation', 'fg_engine', 'cpu_assist', 'antilag2', 'reflex', 'no_tearing', 'audio_mmcss', 'even_pacing', 'skip_intro', 'lift_30fps', 'controls', 'display_mode', 'perf_mode', 'compile_workers', 'cpu_priority', 'cpu_cores', 'dstorage_workers', 'fast_first_compile', 'play_workers', 'card_times', 'present_queue', 'kept_mips_mb', 'ownerless_views', 'dsp_reverb', 'precise_pacing', 'list_lock', 'view_cache', 'thread_qos', 'gpu_headroom', 'headroom_max', 'experience', 'gpu_vendor', 'perf_profile', 'perf_ab', 'affinity_mode', 'power_throttling', 'dgpu_preference', 'swap_effect_upgrade', 'resizable_bar_check', 'nvidia_profile', 'power_plan_mode', 'game_dvr', 'hags_preference', 'sha_cache_enabled', 'launch_log', 'frame_pacing_owner', 'fps_cap', 'crash_guard', 'resolution_scale', 'upscaler', 'texture_tier', 'shadow_tier', 'ray_tracing', 'crowd_density', 'streaming_budget_mb', 'pause_fps_cap', 'budget_model_version', 'ps5_fidelity_untested', 'dlss_preset', 'mfg_unlocker', 'protagonist')

function Get-LnwSettingsCanonicalHash($settings) {
    $keys = @($settings.Keys | Sort-Object)
    $sb = New-Object System.Text.StringBuilder
    foreach ($k in $keys) { [void]$sb.Append($k + '=' + [string]$settings[$k] + "`n") }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sb.ToString()))) -replace '-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Export-LnwSettings($cfg, [string]$Path) {
    $settings = [ordered]@{}
    foreach ($k in $script:LnwSettingsExportKeys) { if ($cfg.Contains($k)) { $settings[$k] = [string]$cfg[$k] } }
    $ver = ''
    try { $ver = ([IO.File]::ReadAllText((Get-LnwPerfPath 'VERSION'))).Trim() } catch { }
    $doc = [ordered]@{
        schema_version = 1
        launcher_version = $ver
        created_at = (Get-Date).ToString('s')
        profile = $(if ($cfg.Contains('perf_profile')) { [string]$cfg['perf_profile'] } else { 'auto' })
        settings = $settings
        notes = 'LnwZaTH settings export: no paths, no tokens, no machine-specific values'
    }
    $doc['sha256'] = Get-LnwSettingsCanonicalHash $settings
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    $json = $doc | ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText($Path, $json, (New-Object System.Text.UTF8Encoding($false)))
    return @{ Path = $Path; Sha256 = $doc['sha256']; Keys = $settings.Count }
}

function Import-LnwSettings($cfg, [string]$Path, [string]$iniPath) {
    if (-not (Test-Path -LiteralPath $Path)) { return @{ Ok = $false; Why = 'file not found' } }
    try { $doc = [IO.File]::ReadAllText($Path) | ConvertFrom-Json } catch { return @{ Ok = $false; Why = 'not valid JSON' } }
    if ([int]$doc.schema_version -ne 1) { return @{ Ok = $false; Why = 'unsupported schema_version' } }
    if (-not $doc.settings) { return @{ Ok = $false; Why = 'no settings object' } }
    $incoming = [ordered]@{}
    foreach ($p in $doc.settings.PSObject.Properties) {
        if ($p.Name -notin $script:LnwSettingsExportKeys) { return @{ Ok = $false; Why = 'key not allowed: ' + $p.Name } }
        $incoming[[string]$p.Name] = [string]$p.Value
    }
    $want = ([string]$doc.sha256).ToLowerInvariant()
    if ($want -and (Get-LnwSettingsCanonicalHash $incoming) -ne $want) { return @{ Ok = $false; Why = 'sha256 mismatch' } }
    $diff = New-Object System.Collections.ArrayList
    $apply = [ordered]@{}
    foreach ($k in $incoming.Keys) {
        $v = [string]$incoming[$k]
        if ($v -match "[`r`n]") { return @{ Ok = $false; Why = 'invalid value for ' + $k } }
        if ($k -in $script:LnwPerfDefaults.Keys -and (Get-Command Test-LnwPerfValue -ErrorAction SilentlyContinue)) {
            if (-not (Test-LnwPerfValue $k $v)) { return @{ Ok = $false; Why = ('invalid perf value: {0}={1}' -f $k, $v) } }
        }
        if ($k -eq 'preset') {
            $allowed = @('auto', 'rtx4070-12-quality', 'rtx4070-12-balanced', 'rtx4070-12-performance', 'amd16-quality', 'amd16-balanced', 'amd16-performance', 'lowvram-8gb', 'lowend')
            if ($v -notin $allowed) { return @{ Ok = $false; Why = 'invalid preset: ' + $v } }
        }
        if ($k -eq 'resolution' -and $v -notin @('1080p', '1440p', '4k')) { return @{ Ok = $false; Why = 'invalid resolution' } }
        if ($k -eq 'max_fps' -and $v -notin @('30', '60', '90', '120', '144', 'unlimited')) { return @{ Ok = $false; Why = 'invalid max_fps' } }
        if ($k -eq 'ps5_fidelity_untested' -and $v -notin @('off', 'on')) { return @{ Ok = $false; Why = 'invalid ps5_fidelity_untested' } }
        if ($k -eq 'dlss_preset' -and $v -notin @('auto', 'J', 'K', 'L', 'M')) { return @{ Ok = $false; Why = 'invalid dlss_preset' } }
        if ($k -eq 'mfg_unlocker' -and $v -notin @('auto', 'off', 'on')) { return @{ Ok = $false; Why = 'invalid mfg_unlocker' } }
        if ($k -eq 'protagonist' -and $v -notin @('lucia', 'mandy')) { return @{ Ok = $false; Why = ('invalid protagonist: ' + $v) } }
        $old = if ($cfg.Contains($k)) { [string]$cfg[$k] } else { '' }
        if ($old -ne $v) { [void]$diff.Add(('{0}: {1} -> {2}' -f $k, $(if ($old -eq '') { '(unset)' } else { $old }), $v)); $apply[$k] = $v }
    }
    $backup = ''
    if ($iniPath -and (Test-Path -LiteralPath $iniPath)) { $backup = [string](Backup-LnwIni $iniPath 20 'settings-import') }
    foreach ($k in $apply.Keys) { $cfg[$k] = $apply[$k] }
    return @{ Ok = $true; Changed = $apply.Count; Diff = @($diff); Backup = $backup }
}

# ---------------------------------------------------------------- benchmark report (P0/P2.3)
# Analyses a PresentMon / frame-time CSV, writes docs/perf/raw/benchmark-report.json and returns
# stats + advice on the preset. Does not start the game.
function Get-LnwBenchmarkReport([string]$CsvPath, $cfg, $gpu, $cpu) {
    if (-not (Test-Path -LiteralPath $CsvPath)) { return @{ Ok = $false; Why = 'csv not found: ' + $CsvPath } }
    $ms = @(Read-LnwFrameTimesCsv $CsvPath)
    $stat = Measure-LnwFrameTimes ([double[]]$ms) (Split-Path -Leaf $CsvPath)
    if (-not $stat) { return @{ Ok = $false; Why = 'fewer than 10 usable frames' } }
    $advice = New-Object System.Collections.ArrayList
    if ($stat.avg_fps -lt 30) { [void]$advice.Add('avg ต่ำกว่า 30 FPS: ลด preset หนึ่งขั้น (เช่น balanced -> performance/lowend) และลด resolution scale') }
    elseif ($stat.low_1pct_fps -lt 20) { [void]$advice.Add('1% low ต่ำกว่า 20 FPS: เปิด CPU assist / ลด crowd density และ texture') }
    elseif ($stat.avg_fps -gt 55 -and $stat.low_1pct_fps -gt 40) { [void]$advice.Add('ผลลื่นพอ: อาจขยับ preset ขึ้นหนึ่งขั้น (performance -> balanced) แล้วทดสอบซ้ำ') }
    else { [void]$advice.Add('ผลอยู่ในช่วงสมดุล: คง preset นี้และลอง A/B กับ tweak ที่สนใจ') }
    $report = [ordered]@{
        schema = 'lnwzath-benchmark-report-1'; time = (Get-Date).ToString('s'); csv = (Split-Path -Leaf $CsvPath)
        frames = $stat.frames; avg_fps = $stat.avg_fps; low_1pct_fps = $stat.low_1pct_fps; p95_ms = $stat.p95_ms; p99_ms = $stat.p99_ms
        gpu = $(if ($gpu) { [string]$gpu.Name } else { '' }); cpu = $(if ($cpu) { [string]$cpu.Name } else { '' })
        advice = @($advice)
    }
    try {
        $dir = New-LnwPerfDir 'docs\perf\raw'
        Write-LnwAtomicText (Join-Path $dir 'benchmark-report.json') ($report | ConvertTo-Json -Depth 4)
    } catch { }
    return @{ Ok = $true; Stats = $stat; Advice = @($advice); Report = $report }
}

function Format-LnwBenchmarkReport($ba) {
    $out = New-Object System.Collections.ArrayList
    if (-not $ba.Ok) { [void]$out.Add('benchmark report failed: ' + [string]$ba.Why); return @($out) }
    $s = $ba.Stats
    [void]$out.Add(('Benchmark: frames={0} avg_fps={1} 1%low={2} p95={3} ms p99={4} ms' -f $s.frames, $s.avg_fps, $s.low_1pct_fps, $s.p95_ms, $s.p99_ms))
    foreach ($a in $ba.Advice) { [void]$out.Add('  advice: ' + $a) }
    return @($out)
}

# Reset helper for the UI: perf keys back to their safe defaults (returns the keys that changed).
function Reset-LnwPerfKeys($cfg) {
    $changed = New-Object System.Collections.ArrayList
    foreach ($k in $script:LnwPerfDefaults.Keys) {
        $def = [string]$script:LnwPerfDefaults[$k]
        $cur = if ($cfg.Contains($k)) { [string]$cfg[$k] } else { $def }
        if ($cur -ne $def) { $cfg[$k] = $def; [void]$changed.Add($k) }
    }
    return @($changed)
}
