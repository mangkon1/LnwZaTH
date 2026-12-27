<#
  LnwZaTH performance settings (optimization plan P0/P1): the [perf] keys,
  their safe defaults, validation, the perf_profile layer, A/B overrides from
  the command line, frame pacing owner and the SHA-256 cache.
  Dot-sourced by LnwZaTH.ps1 after LnwZaTH-Safety.ps1.

  The launcher ini has no sections: Read-Ini keeps "key=value" lines and skips
  "[perf]", so the [perf] keys live in the same flat map. Every key has a safe
  default that keeps the launcher's behaviour as it was before P1, except the
  SHA-256 cache, which only reuses a hash while path, size and write time match.
#>

# Defaults. Keys marked P2+ are stored and validated now so later phases can use
# them, but nothing in P0/P1 reads them to change the game.
$script:LnwPerfDefaults = [ordered]@{
    perf_profile         = 'auto'       # auto | low | balanced | high
    perf_ab              = 'on'         # on | off : off = ignore every other [perf] key (A/B baseline "A")
    affinity_mode        = 'off'        # off | auto | pcore_main | x3d_ccd
    power_throttling     = 'unchanged'  # unchanged | off (keep the game off EcoQoS while it runs)
    dgpu_preference      = 'unchanged'  # unchanged | force
    swap_effect_upgrade  = 'off'        # off | on (only together with dgpu_preference=force)
    resizable_bar_check  = 'on'         # on | off (read-only report)
    nvidia_profile       = 'checklist'  # checklist | off (never changes the driver)
    power_plan_mode      = 'unchanged'  # unchanged | high_performance
    game_dvr             = 'unchanged'  # unchanged | off
    hags_preference      = 'unchanged'  # unchanged | on | off (checklist only; admin + reboot)
    sha_cache_enabled    = 'on'         # on | off
    launch_log           = 'normal'     # normal | quiet
    frame_pacing_owner   = 'auto'       # auto | vsync | reflex | cap
    fps_cap              = '0'          # 0 = no launcher cap
    crash_guard          = 'on'         # on | off
    perf_safe_mode       = 'auto'       # auto | off (off = leave safe mode)
    last_safe_hash       = ''
    last_benchmark_id    = ''
    # P2+ (kept for later phases; no effect in P0/P1)
    budget_model_version = '1'
    timer_resolution     = 'off'
    io_priority          = 'normal'
    resolution_scale     = 'auto'
    upscaler             = 'auto'
    texture_tier         = 'auto'
    shadow_tier          = 'auto'
    ray_tracing          = 'auto'
    crowd_density        = 'auto'
    streaming_budget_mb  = 'auto'
    shader_warm          = 'auto'
    pause_fps_cap        = '0'
}

$script:LnwPerfAllowed = @{
    perf_profile = @('auto', 'low', 'balanced', 'high'); perf_ab = @('on', 'off')
    affinity_mode = @('off', 'auto', 'pcore_main', 'x3d_ccd'); power_throttling = @('unchanged', 'off')
    dgpu_preference = @('unchanged', 'force'); swap_effect_upgrade = @('off', 'on')
    resizable_bar_check = @('on', 'off'); nvidia_profile = @('checklist', 'off')
    power_plan_mode = @('unchanged', 'high_performance'); game_dvr = @('unchanged', 'off')
    hags_preference = @('unchanged', 'on', 'off'); sha_cache_enabled = @('on', 'off')
    launch_log = @('normal', 'quiet'); frame_pacing_owner = @('auto', 'vsync', 'reflex', 'cap')
    crash_guard = @('on', 'off'); perf_safe_mode = @('auto', 'off')
    timer_resolution = @('off', '1ms'); io_priority = @('normal', 'high')
    upscaler = @('auto', 'off', 'fsr_performance', 'fsr_quality', 'dlss_quality', 'dlss_balanced')
    texture_tier = @('auto', 'low', 'medium', 'high'); shadow_tier = @('auto', 'low', 'medium', 'high')
    ray_tracing = @('auto', 'off', 'on'); crowd_density = @('auto', 'low', 'medium', 'high')
    shader_warm = @('auto', 'off', 'on')
}
$script:LnwPerfNumbers = @('fps_cap', 'budget_model_version', 'pause_fps_cap')
$script:LnwPerfAutoNumbers = @('resolution_scale', 'streaming_budget_mb')
$script:LnwPerfFreeText = @('last_safe_hash', 'last_benchmark_id')

# Keys a profile may suggest. A suggestion is used only while the key still has
# its default value, so a value the user chose is never replaced.
$script:LnwPerfProfiles = @{
    auto     = @{}
    balanced = @{}
    low      = @{ launch_log = 'quiet' }
    high     = @{}
}

# Keys that change the system or the game process. Safe mode turns them off.
$script:LnwPerfTweakKeys = @('affinity_mode', 'power_throttling', 'dgpu_preference', 'power_plan_mode', 'game_dvr')

function Test-LnwPerfValue([string]$key, [string]$value) {
    $val = ([string]$value).Trim().ToLowerInvariant()
    if ($script:LnwPerfAllowed.ContainsKey($key)) { return ($val -in $script:LnwPerfAllowed[$key]) }
    if ($key -in $script:LnwPerfNumbers) { return ($val -match '^\d{1,5}$') }
    if ($key -in $script:LnwPerfAutoNumbers) { return ($val -match '^(auto|\d{1,6})$') }
    if ($key -in $script:LnwPerfFreeText) { return ($val -match '^[A-Za-z0-9_.:-]{0,80}$') }
    return $false
}

# Reads and validates the [perf] keys in $cfg (fills missing ones with defaults).
# Unknown values fall back to the default and are reported in Warnings.
function Resolve-LnwPerfConfig($cfg, [string[]]$abOverrides = @()) {
    $warnings = New-Object System.Collections.ArrayList
    $perf = [ordered]@{}
    foreach ($key in $script:LnwPerfDefaults.Keys) {
        $def = [string]$script:LnwPerfDefaults[$key]
        $raw = $def
        if ($cfg -and $cfg.Contains($key) -and $null -ne $cfg[$key] -and [string]$cfg[$key] -ne '') { $raw = [string]$cfg[$key] }
        $val = $raw.Trim()
        if ($key -notin $script:LnwPerfFreeText) { $val = $val.ToLowerInvariant() }
        if (-not (Test-LnwPerfValue $key $val)) {
            [void]$warnings.Add(("perf.{0}={1} is not valid; using {2}" -f $key, $raw, $def))
            $val = $def
        }
        $perf[$key] = $val
    }
    # perf_profile layer: base profile + user values on top (applied after -PerfSet below).
    $profileUsed = @{}
    # A/B overrides for this run only (command line -PerfSet key=value).
    $abUsed = @{}
    foreach ($item in @($abOverrides)) {
        if (-not $item) { continue }
        $eq = $item.IndexOf('=')
        if ($eq -lt 1) { [void]$warnings.Add(("-PerfSet {0}: use key=value" -f $item)); continue }
        $key = $item.Substring(0, $eq).Trim().ToLowerInvariant() -replace '^perf\.', ''
        $val = $item.Substring($eq + 1).Trim().ToLowerInvariant()
        if (-not $script:LnwPerfDefaults.Contains($key)) { [void]$warnings.Add(("-PerfSet {0}: unknown perf key" -f $key)); continue }
        if (-not (Test-LnwPerfValue $key $val)) { [void]$warnings.Add(("-PerfSet {0}={1}: not valid" -f $key, $val)); continue }
        $perf[$key] = $val
        $abUsed[$key] = $val
    }
    $layer = $script:LnwPerfProfiles[$perf['perf_profile']]
    if ($layer) {
        foreach ($key in $layer.Keys) {
            if ($perf[$key] -eq [string]$script:LnwPerfDefaults[$key]) { $perf[$key] = [string]$layer[$key]; $profileUsed[$key] = [string]$layer[$key] }
        }
    }
    # perf_ab=off: the A side of an A/B run. Every tweak goes back to its default.
    if ($perf['perf_ab'] -eq 'off') {
        foreach ($key in $script:LnwPerfDefaults.Keys) {
            if ($key -ne 'perf_ab' -and $key -ne 'crash_guard') { $perf[$key] = [string]$script:LnwPerfDefaults[$key] }
        }
    }
    return @{ Perf = $perf; Warnings = @($warnings); ProfileUsed = $profileUsed; AbUsed = $abUsed }
}

# Safe mode: no system or process tweak, quiet log off. Returns a copy.
function Get-LnwPerfSafeConfig($perf) {
    $copy = [ordered]@{}
    foreach ($key in $perf.Keys) { $copy[$key] = $perf[$key] }
    foreach ($key in $script:LnwPerfTweakKeys) { $copy[$key] = [string]$script:LnwPerfDefaults[$key] }
    $copy['swap_effect_upgrade'] = 'off'
    return $copy
}

# ---------------------------------------------------------------- frame pacing owner
# One owner only. Inputs: the chosen owner, fps_cap, the launcher's vsync-like
# option (no_tearing=1) and Reflex (NVIDIA, reflex=on|boost).
function Get-LnwFramePacingOwner($perf, $cfg, $gpu) {
    $want = [string]$perf['frame_pacing_owner']
    $cap = 0; [void][int]::TryParse([string]$perf['fps_cap'], [ref]$cap)
    $vsync = ($cfg -and [string]$cfg['no_tearing'] -eq '1')
    $reflex = ($gpu -and $gpu.IsNvidia -and [string]$cfg['reflex'] -in @('on', 'boost'))
    $active = New-Object System.Collections.ArrayList
    if ($reflex) { [void]$active.Add('reflex') }
    if ($vsync) { [void]$active.Add('vsync') }
    if ($cap -gt 0) { [void]$active.Add('cap') }
    $owner = $want
    if ($want -eq 'auto') {
        if ($reflex) { $owner = 'reflex' } elseif ($vsync) { $owner = 'vsync' } elseif ($cap -gt 0) { $owner = 'cap' } else { $owner = 'none' }
    }
    $notes = New-Object System.Collections.ArrayList
    if ($active.Count -gt 1) { [void]$notes.Add(('overlap: ' + ($active -join ' + '))) }
    if ($want -eq 'cap' -and $cap -le 0) { [void]$notes.Add('frame_pacing_owner=cap but fps_cap=0') }
    if ($want -eq 'reflex' -and -not $reflex) { [void]$notes.Add('frame_pacing_owner=reflex but Reflex is off or the card is not NVIDIA') }
    if ($want -eq 'vsync' -and -not $vsync) { [void]$notes.Add('frame_pacing_owner=vsync but no_tearing=0') }
    # The launcher cap is applied only when the launcher owns pacing.
    $applyCap = ($owner -eq 'cap' -and $cap -gt 0)
    return @{ Owner = $owner; Wanted = $want; Cap = $cap; ApplyLauncherCap = $applyCap; Active = @($active); Notes = @($notes) }
}

# ---------------------------------------------------------------- SHA-256 cache
# cache\sha256.json : { "<path>|<size>|<mtime utc ticks>": { hash, algorithm, computed_at } }
$script:LnwShaDiskCache = $null
$script:LnwShaDiskDirty = $false
$script:LnwShaDiskEnabled = $true
$script:LnwShaStats = @{ hit = 0; miss = 0 }

function Get-LnwShaCacheFile { return (Get-LnwPerfPath 'cache\sha256.json') }

function Import-LnwShaCache {
    if ($null -ne $script:LnwShaDiskCache) { return }
    $script:LnwShaDiskCache = @{}
    $file = Get-LnwShaCacheFile
    if (-not (Test-Path -LiteralPath $file)) { return }
    try {
        $json = [IO.File]::ReadAllText($file) | ConvertFrom-Json
        foreach ($prop in $json.PSObject.Properties) {
            if ($prop.Value -and $prop.Value.hash) { $script:LnwShaDiskCache[$prop.Name] = [string]$prop.Value.hash }
        }
    } catch { $script:LnwShaDiskCache = @{} }
}

function Get-LnwSha256Cached([string]$path, [bool]$fresh = $false) {
    $fi = New-Object System.IO.FileInfo($path)
    if (-not $fi.Exists) { return '' }
    $useCache = ($script:LnwShaDiskEnabled -and -not $fresh)
    $key = '{0}|{1}|{2}' -f $fi.FullName.ToLowerInvariant(), $fi.Length, $fi.LastWriteTimeUtc.Ticks
    if ($useCache) {
        Import-LnwShaCache
        if ($script:LnwShaDiskCache.ContainsKey($key)) { $script:LnwShaStats.hit++; return [string]$script:LnwShaDiskCache[$key] }
    }
    $hash = (Get-FileHash -LiteralPath $fi.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $script:LnwShaStats.miss++
    if ($useCache) {
        # Drop older entries of the same path (other size / time).
        $prefix = $fi.FullName.ToLowerInvariant() + '|'
        foreach ($old in @($script:LnwShaDiskCache.Keys)) { if ($old.StartsWith($prefix) -and $old -ne $key) { $script:LnwShaDiskCache.Remove($old) } }
        $script:LnwShaDiskCache[$key] = $hash
        $script:LnwShaDiskDirty = $true
    }
    return $hash
}

# Saves the cache once (atomic, with a short lock against a second launcher).
function Save-LnwShaCache {
    if (-not $script:LnwShaDiskDirty -or $null -eq $script:LnwShaDiskCache) { return $false }
    $lock = $null
    try {
        [void](New-LnwPerfDir 'cache')
        $file = Get-LnwShaCacheFile
        try { $lock = [IO.File]::Open($file + '.lock', 'OpenOrCreate', 'ReadWrite', 'None') } catch { return $false }
        $out = [ordered]@{}
        $keys = @($script:LnwShaDiskCache.Keys | Sort-Object)
        if ($keys.Count -gt 5000) { $keys = $keys[($keys.Count - 5000)..($keys.Count - 1)] }
        $now = (Get-Date).ToUniversalTime().ToString('s') + 'Z'
        foreach ($key in $keys) { $out[$key] = [ordered]@{ hash = $script:LnwShaDiskCache[$key]; algorithm = 'SHA-256'; computed_at = $now } }
        Write-LnwAtomicText $file ($out | ConvertTo-Json -Depth 4)
        $script:LnwShaDiskDirty = $false
        return $true
    } catch { return $false }
    finally { if ($lock) { $lock.Dispose() } }
}

function Clear-LnwShaCache {
    $file = Get-LnwShaCacheFile
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    $script:LnwShaDiskCache = $null
    $script:LnwShaDiskDirty = $false
}

# ---------------------------------------------------------------- profile targets (P1/P2)
# perf_profile is the "base profile + override" layer: the keys in $LnwPerfProfiles are applied
# only while the user has not changed that key (Resolve-LnwPerfConfig), and the budget model and
# recommendations use these targets. System/process tweaks are never switched on by a profile.
function Get-LnwPerfProfileTarget([string]$profile) {
    switch ([string]$profile) {
        'low'      { return @{ Name = 'low'; TargetUtilPct = 70; VramHeadroomGB = 1.0; Text = 'low: เน้นลื่น ใช้ทรัพยากรน้อย (เป้าใช้ไม่เกิน 70% ของเพดาน)' } }
        'high'     { return @{ Name = 'high'; TargetUtilPct = 85; VramHeadroomGB = 0.5; Text = 'high: เน้นภาพสวย ใช้ได้ถึง 85% ของเพดาน' } }
        'balanced' { return @{ Name = 'balanced'; TargetUtilPct = 80; VramHeadroomGB = 0.75; Text = 'balanced: สมดุล (เป้าใช้ไม่เกิน 80% ของเพดาน)' } }
        default    { return @{ Name = 'auto'; TargetUtilPct = 80; VramHeadroomGB = 0.75; Text = 'auto: สมดุลตามค่าที่ตรวจจากเครื่อง (เป้าใช้ไม่เกิน 80% ของเพดาน)' } }
    }
}

# Checklist lines for the UI/status (read-only checks: HAGS, Resizable BAR, NVIDIA profile, swap effect).
function Get-LnwPerfChecklistLines($perf, $gpu) {
    $out = New-Object System.Collections.ArrayList
    try {
        if ([string]$perf['hags_preference'] -eq 'unchanged') {
            $hagsNow = if (Get-Command Get-LnwHagsState -ErrorAction SilentlyContinue) { Get-LnwHagsState } else { 'unknown' }
            [void]$out.Add(@{ Key = 'hags'; Text = ('HAGS: ' + $hagsNow + ' (ต้อง admin + reboot; ตั้งเองใน Settings > System > Display > Graphics)'); Done = ($hagsNow -ne 'unknown') })
        } else {
            [void]$out.Add(@{ Key = 'hags'; Text = ('HAGS A/B: ตั้ง Hardware-accelerated GPU scheduling = ' + [string]$perf['hags_preference'] + ' ใน Windows Settings แล้ว reboot, รันชุดทดสอบเดิม, บันทึกผล, แล้วตั้งกลับ'); Done = $false })
        }
        if ([string]$perf['resizable_bar_check'] -eq 'on' -and (Get-Command Get-LnwResizableBar -ErrorAction SilentlyContinue)) {
            $rb = Get-LnwResizableBar $gpu
            $txt = switch ($rb.State) { 'on' { 'เปิดอยู่ (ตามเครื่องมือที่รายงาน)' } 'off' { 'ปิดอยู่ (ตามเครื่องมือที่รายงาน)' } default { 'ตรวจไม่พบข้อมูล ตรวจใน BIOS / GPU-Z / หน้าไดรเวอร์แล้วยืนยันเอง' } }
            [void]$out.Add(@{ Key = 'rebar'; Text = ('Resizable BAR: ' + $txt); Done = ($rb.State -ne 'unknown') })
        }
        if ([string]$perf['nvidia_profile'] -eq 'checklist' -and $gpu -and $gpu.IsNvidia) {
            [void]$out.Add(@{ Key = 'nvidia'; Text = 'NVIDIA profile (ตั้งเองใน NVIDIA Control Panel / เครื่องมือที่ติดตั้งเอง): Power management = Prefer maximum performance; Low Latency Mode = On (ไม่ซ้อน Reflex); Shader Cache Size = 10 GB (ต้องมีพื้นที่ดิสก์); Threaded Optimization = On'; Done = $false })
        }
        if ([string]$perf['swap_effect_upgrade'] -eq 'on') {
            [void]$out.Add(@{ Key = 'swap'; Text = 'SwapEffectUpgradeEnable=1 จะถูกเพิ่มใน UserGpuPreferences เฉพาะเมื่อ dgpu_preference=force (คืนค่าได้ด้วย -PerfRollback)'; Done = $false })
        }
    } catch { }
    return @($out)
}
