<#
  LnwZaTH hardware detection, minimum requirements and game-version guard (optimization plan P2/P5).
  Read-only: nothing here writes to the system, the game folder or the registry.
  Dot-sourced by LnwZaTH.ps1 after LnwZaTH-Perf.ps1.
#>

# Hardware fingerprint (stable string + SHA-256) for calibration and community presets.
function Get-LnwHardwareFingerprint($gpu, $cpu) {
    $fp = [ordered]@{
        schema = 'lnwzath-hw-1'
        cpu = $(if ($cpu) { [string]$cpu.Name } else { 'unknown' })
        cpu_cores = $(if ($cpu) { [int]$cpu.Cores } else { 0 })
        cpu_threads = $(if ($cpu) { [int]$cpu.Threads } else { 0 })
        cpu_vendor = $(if ($cpu) { [string]$cpu.Vendor } else { '' })
        p_cores = $(if ($cpu) { [int]$cpu.PCores } else { 0 })
        e_cores = $(if ($cpu) { [int]$cpu.ECores } else { 0 })
        ram_gb = $(if ($cpu) { [int]$cpu.RamGB } else { 0 })
        gpu = $(if ($gpu) { [string]$gpu.Name } else { 'unknown' })
        gpu_vendor = $(if ($gpu) { [string]$gpu.Vendor } else { '' })
        gpu_arch = $(if ($gpu) { [string]$gpu.Arch } else { '' })
        vram_gb = $(if ($gpu) { [int]$gpu.VramGB } else { 0 })
        refresh_hz = $(if ($gpu) { [int]$gpu.RefreshHz } else { 0 })
        gpu_driver = $(if ($gpu) { [string]$gpu.Driver } else { '' })
        os_build = ''
        captured = (Get-Date).ToString('s')
    }
    try { $fp.os_build = [string](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).BuildNumber } catch { }
    $raw = '{0}|{1}|{2}|{3}|{4}|{5}' -f $fp.cpu, $fp.cpu_cores, $fp.ram_gb, $fp.gpu, $fp.vram_gb, $fp.gpu_driver
    $fp.fingerprint = ''
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $fp.fingerprint = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($raw))) -replace '-', '').ToLowerInvariant().Substring(0, 16) }
        finally { $sha.Dispose() }
    } catch { }
    return $fp
}

# Minimum requirements check (plan P2.7). Returns overall = pass | below | unknown and one row per item.
# Never blocks the game: the caller only shows the result and suggests a safer preset.
function Test-LnwMinRequirements($gpu, $cpu, $cfg) {
    $rows = New-Object System.Collections.ArrayList
    $below = 0; $unknown = 0
    $cores = $(if ($cpu) { [int]$cpu.Cores } else { 0 })
    if ($cores -le 0) { [void]$rows.Add(@{ Item = 'CPU cores'; State = 'unknown'; Detail = 'อ่านจำนวนคอร์ไม่ได้'; Advice = 'ตรวจใน Task Manager' }); $unknown++ }
    elseif ($cores -lt 4) { [void]$rows.Add(@{ Item = 'CPU cores'; State = 'below'; Detail = ('{0} คอร์ (ขั้นต่ำแนะนำ 4)' -f $cores); Advice = 'ใช้ preset lowend / ปิด CPU assist และลดรายละเอียด' }); $below++ }
    else { [void]$rows.Add(@{ Item = 'CPU cores'; State = 'pass'; Detail = ('{0} คอร์ / {1} เธรด' -f $cores, $(if ($cpu) { [int]$cpu.Threads } else { 0 })); Advice = '' }) }
    $ram = $(if ($cpu) { [int]$cpu.RamGB } else { 0 })
    if ($ram -le 0) { [void]$rows.Add(@{ Item = 'RAM'; State = 'unknown'; Detail = 'อ่าน RAM ไม่ได้'; Advice = '' }); $unknown++ }
    elseif ($ram -lt 12) { [void]$rows.Add(@{ Item = 'RAM'; State = 'below'; Detail = ('{0} GB (ขั้นต่ำแนะนำ 12 GB)' -f $ram); Advice = 'ใช้ preset lowvram-8gb/lowend และปิดแอปพื้นหลัง' }); $below++ }
    else { [void]$rows.Add(@{ Item = 'RAM'; State = 'pass'; Detail = ('{0} GB' -f $ram); Advice = '' }) }
    $vram = $(if ($gpu) { [int]$gpu.VramGB } else { 0 })
    if ($vram -le 0) { [void]$rows.Add(@{ Item = 'VRAM'; State = 'unknown'; Detail = 'อ่าน VRAM ไม่ได้'; Advice = '' }); $unknown++ }
    elseif ($vram -lt 8) { [void]$rows.Add(@{ Item = 'VRAM'; State = 'below'; Detail = ('{0} GB (ขั้นต่ำแนะนำ 8 GB)' -f $vram); Advice = 'ใช้ preset lowend และ resolution scale ต่ำ' }); $below++ }
    else { [void]$rows.Add(@{ Item = 'VRAM'; State = 'pass'; Detail = ('{0} GB' -f $vram); Advice = '' }) }
    $free = $null
    try {
        $gd = [string]$cfg['game_dir']
        if ($gd -and (Test-Path -LiteralPath $gd)) {
            $drive = (Get-Item -LiteralPath $gd).PSDrive
            if ($drive -and $null -ne $drive.Free) { $free = [double]$drive.Free / 1GB }
        }
    } catch { }
    if ($null -eq $free) { [void]$rows.Add(@{ Item = 'Disk (เกม)'; State = 'unknown'; Detail = 'อ่านพื้นที่ดิสก์ไม่ได้'; Advice = '' }); $unknown++ }
    elseif ($free -lt 10) { [void]$rows.Add(@{ Item = 'Disk (เกม)'; State = 'below'; Detail = ('เหลือ {0:0.0} GB (แนะนำ ≥ 10 GB)' -f $free); Advice = 'ล้าง cache/로그เก่าหรือย้ายเกมไปดิสก์ที่มีที่ว่าง' }); $below++ }
    else { [void]$rows.Add(@{ Item = 'Disk (เกม)'; State = 'pass'; Detail = ('เหลือ {0:0.0} GB' -f $free); Advice = '' }) }
    $overall = if ($below -gt 0) { 'below' } elseif ($unknown -gt 0) { 'unknown' } else { 'pass' }
    return @{ Overall = $overall; Rows = @($rows); Below = $below; Unknown = $unknown }
}

# Game build (P5 game-version guard). Uses the game exe's file version and size/time when present.
# Returns @{ Build; Source; ExePath }. Build is '' when the game folder cannot be read.
function Get-LnwGameVersion($cfg) {
    $out = @{ Build = ''; Source = ''; ExePath = '' }
    try {
        $gd = [string]$cfg['game_dir']
        if (-not $gd -or -not (Test-Path -LiteralPath $gd)) { $out.Source = 'no game folder'; return $out }
        $gameExe = Join-Path $gd 'game_scarlett_master.exe'
        if (Test-Path -LiteralPath $gameExe) {
            $out.ExePath = $gameExe
            try {
                $vi = [Diagnostics.FileVersionInfo]::GetVersionInfo($gameExe)
                $ver = ([string]$vi.FileVersion).Trim()
                if ($ver) { $out.Build = $ver; $out.Source = 'file version' }
            } catch { }
            if (-not $out.Build) {
                $fi = Get-Item -LiteralPath $gameExe
                $out.Build = ('size-{0}-mtime-{1}' -f $fi.Length, $fi.LastWriteTimeUtc.ToString('yyyyMMddHHmmss'))
                $out.Source = 'exe size and time'
            }
        } else { $out.Source = 'game exe not found' }
    } catch { $out.Source = 'error' }
    return $out
}

# Game-version guard: when an expected build is recorded and the current build differs, features that
# depend on that build (overlay/presets/packs) must stay off. Empty expected build = not enforced.
function Test-LnwGameVersionGuard($cfg, [string]$ExpectedBuild) {
    if (-not $ExpectedBuild) { return @{ Ok = $true; Reason = 'no expected build recorded'; Current = '' } }
    $gv = Get-LnwGameVersion $cfg
    if (-not $gv.Build) { return @{ Ok = $false; Reason = 'game build unknown (' + $gv.Source + ')'; Current = '' } }
    if ($gv.Build -ne $ExpectedBuild) { return @{ Ok = $false; Reason = ('game build changed: expected ' + $ExpectedBuild + ', found ' + $gv.Build); Current = $gv.Build } }
    return @{ Ok = $true; Reason = 'game build matches'; Current = $gv.Build }
}

# In-launcher guide "ตั้งค่า Windows + NVIDIA ให้ FPS ขึ้น" (P5 8.5 / P4 guidance). Each item has an ini
# key (guide_<key>) that stores whether the user says it is done; nothing here changes the system.
function Get-LnwGuideItems() {
    return @(
        @{ Key = 'guide_power_plan'; Title = 'Power plan: High performance'; Detail = 'Settings > System > Power > Power mode = Best performance (หรือเลือก High performance ใน Control Panel) — ลดการลดคล็อกขณะเล่น'; Risk = 'กินไฟ/ร้อนขึ้นเล็กน้อยบนโน้ตบุ๊ก'; Admin = $false },
        @{ Key = 'guide_game_dvr'; Title = 'ปิด Game Bar / Game DVR'; Detail = 'Settings > Gaming > Game Bar และ Captures ปิดตามต้องการ (หรือให้ launcher ปิดระหว่างเล่นใน Pro Mode)'; Risk = 'อัดคลิปด้วย Game Bar ไม่ได้'; Admin = $false },
        @{ Key = 'guide_graphics'; Title = 'Graphics settings: เลือกการ์ดแรงให้เกม'; Detail = 'Settings > System > Display > Graphics > LnwZaTH.exe = High performance'; Risk = 'ต่ำ'; Admin = $false },
        @{ Key = 'guide_nvidia'; Title = 'NVIDIA Control Panel'; Detail = 'Power management = Prefer maximum performance; Low Latency On; Shader Cache 10 GB; Threaded Optimization On (ถ้าใช้ Reflex ไม่ควรซ้อน Low Latency)'; Risk = 'Shader cache 10 GB ต้องมีพื้นที่ดิสก์'; Admin = $false },
        @{ Key = 'guide_vrr'; Title = 'VRR / G-Sync / FreeSync'; Detail = 'เปิด VRR ในไดรเวอร์และจอ; ถ้าตั้ง FPS cap ให้เริ่มที่ refresh/2 หรือ refresh-1 แล้วทดสอบ'; Risk = 'ภาพอาจไม่ต่อเนื่องถ้า cap ผิด'; Admin = $false },
        @{ Key = 'guide_hags'; Title = 'HAGS (A/B)'; Detail = 'Settings > System > Display > Graphics > Hardware-accelerated GPU scheduling เปิด/ปิดแล้ว reboot เพื่อเทียบผล'; Risk = 'ต้อง reboot; VRAM counter อาจเปลี่ยน'; Admin = $true },
        @{ Key = 'guide_pagefile'; Title = 'Pagefile บน SSD'; Detail = 'System Properties > Advanced > Performance > Advanced > Virtual memory = System managed หรือขนาดเหมาะกับ RAM; อย่าปิด pagefile'; Risk = 'ต้อง reboot; อย่าตั้งเล็กเกินจนเกมหลุด'; Admin = $true },
        @{ Key = 'guide_defender'; Title = 'Defender exclusion (ทางเลือก)'; Detail = 'เพิ่มโฟลเดอร์เกม/launcher เป็น exclusion เฉพาะเมื่อเข้าใจความเสี่ยง (ต้อง admin)'; Risk = 'ความปลอดภัยลดลง'; Admin = $true },
        @{ Key = 'guide_overlays'; Title = 'ปิด overlay อื่น ๆ'; Detail = 'Discord overlay, GeForce Experience overlay, OBS preview ฯลฯ ปิดเมื่อไม่ใช้'; Risk = 'ต่ำ'; Admin = $false }
    )
}

# Read-only system checklist for P4 (returns text lines, changes nothing).
function Get-LnwSystemChecklist($cfg, $gpu) {
    $out = New-Object System.Collections.ArrayList
    [void]$out.Add('LnwZaTH system checklist (read-only; ทุกอย่างต้องทำเองโดยผู้ใช้)')
    if (Get-Command Get-LnwActivePowerScheme -ErrorAction SilentlyContinue) {
        $pw = Get-LnwActivePowerScheme
        $isHigh = ($pw -eq '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c')
        [void]$out.Add(('  Power plan: {0} {1}' -f $(if ($pw) { $pw } else { 'unknown' }), $(if ($isHigh) { '(High performance)' } else { '(ไม่ใช่ High performance - ดูคู่มือในแท็บสำรอง/ย้อนกลับ)' })))
    }
    if (Get-Command Get-LnwHagsState -ErrorAction SilentlyContinue) { [void]$out.Add(('  HAGS: ' + (Get-LnwHagsState) + ' (ต้อง admin + reboot)')) }
    if (Get-Command Get-LnwResizableBar -ErrorAction SilentlyContinue) {
        $rb = Get-LnwResizableBar $gpu
        [void]$out.Add(('  Resizable BAR: ' + $rb.State + ' ' + $rb.Detail))
    }
    try {
        $dvr = (Get-ItemProperty -LiteralPath 'HKCU:\System\GameConfigStore' -Name GameDVR_Enabled -ErrorAction SilentlyContinue).GameDVR_Enabled
        $cap = (Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name AppCaptureEnabled -ErrorAction SilentlyContinue).AppCaptureEnabled
        [void]$out.Add(('  Game DVR: GameDVR_Enabled={0} AppCaptureEnabled={1}' -f $(if ($null -ne $dvr) { $dvr } else { 'absent' }), $(if ($null -ne $cap) { $cap } else { 'absent' })))
    } catch { [void]$out.Add('  Game DVR: อ่าน registry ไม่ได้') }
    if ($gpu) { [void]$out.Add(('  จอ/Refresh: {0} Hz (VRR ตรวจในไดรเวอร์/OSD จอ) | GPU: {1} {2} GB' -f $gpu.RefreshHz, $gpu.Name, $gpu.VramGB)) }
    try {
        $pf = @(Get-CimInstance Win32_PageFileUsage -ErrorAction Stop)
        if ($pf.Count -gt 0) { foreach ($p in $pf) { [void]$out.Add(('  Pagefile: {0} allocated {1} MB peak {2} MB (system-managed? ดูใน System Properties)' -f $p.Name, $p.AllocatedBaseSize, $p.PeakUsage)) } }
        else { [void]$out.Add('  Pagefile: system managed (ไม่มีไฟล์แยกที่อ่านได้)') }
    } catch { [void]$out.Add('  Pagefile: อ่านไม่ได้') }
    try {
        $mp = Get-MpPreference -ErrorAction Stop
        $paths = @($mp.ExclusionPath)
        [void]$out.Add(('  Defender exclusions: {0} path(s); real-time protection ไม่ถูกแตะ (ตรวจเพิ่มเองด้วย Get-MpComputerStatus)' -f $paths.Count))
    } catch { [void]$out.Add('  Defender exclusions: อ่านไม่ได้ (ไม่ใช่ admin หรือไม่มี Defender)') }
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        [void]$out.Add(('  RAM: free {0:0.0} GB / total {1:0.0} GB' -f ([double]$os.FreePhysicalMemory / 1MB), ([double]$os.TotalVisibleMemorySize / 1MB)))
    } catch { }
    [void]$out.Add('  รายการที่ต้อง admin (HAGS, pagefile, Defender exclusion, core parking): ทำตามคู่มือในแท็บสำรอง/ย้อนกลับ ระบบไม่แก้ให้อัตโนมัติ')
    [void]$out.Add('  timeBeginPeriod / I/O priority / late-frame rebase: อยู่ใน engine/launcher เฉพาะที่ทำได้โดยไม่ต้อง admin และยังไม่เปิดเป็นค่าเริ่มต้น')
    return @($out)
}
