<#
  LnwZaTH: hardware detection, PC check, NVIDIA shader heap and crash advice.
  Dot-sourced by LnwZaTH.ps1 after lang\LnwZaTH-Lang.ps1 (uses T and $Root).
  Everything here only READS the PC, except Set-NvShaderHeap, which runs the
  engine's own "nv-profile --mb" as Administrator when the user clicks for it.
  Nothing here downloads anything.
#>

# ---------------------------------------------------------------- GPU
# PCI vendor ids in PNPDeviceID: NVIDIA 10DE, AMD 1002, Intel 8086.
function Get-GpuVendor($vc) {
    $id = [string]$vc.PNPDeviceID; $name = [string]$vc.Name; $comp = [string]$vc.AdapterCompatibility
    if ($id -match 'VEN_10DE' -or $name -match 'NVIDIA|GeForce|RTX|Quadro' -or $comp -match 'NVIDIA') { return 'nvidia' }
    if ($id -match 'VEN_1002' -or $name -match 'Radeon|AMD' -or $comp -match 'Advanced Micro Devices|AMD') { return 'amd' }
    if ($id -match 'VEN_8086' -or $name -match 'Intel' -or $comp -match 'Intel') { return 'intel' }
    return 'other'
}

# Architecture from the marketing name (enough for the rules the launcher applies).
function Get-GpuArch([string]$vendor, [string]$name) {
    switch ($vendor) {
        'nvidia' {
            if ($name -match 'RTX\s*50\d\d') { return 'blackwell' }
            if ($name -match 'RTX\s*40\d\d|RTX\s*\d{4}\s*Ada') { return 'ada' }
            if ($name -match 'RTX\s*30\d\d|RTX\s*A\d{4}') { return 'ampere' }
            if ($name -match 'RTX\s*20\d\d|GTX\s*16\d\d|TITAN RTX') { return 'turing' }
            if ($name -match 'GTX|GT\s|Quadro|MX\d') { return 'old' }
            return 'nvidia'
        }
        'amd' {
            if ($name -match 'RX\s*9\d\d\d') { return 'rdna4' }
            if ($name -match 'RX\s*7\d\d\d') { return 'rdna3' }
            if ($name -match 'RX\s*6\d\d\d') { return 'rdna2' }
            if ($name -match 'RX\s*5\d\d\d') { return 'rdna1' }
            if ($name -match 'RX\s*\d{3}\b|Vega|R[579]\s|FirePro') { return 'gcn' }
            if ($name -match '\d{3}M\b|Radeon\(TM\)\s*Graphics|Radeon Graphics|Vega \d') { return 'igpu' }
            return 'amd'
        }
        'intel' { if ($name -match 'Arc\(TM\)\s*[AB]\d|Arc\s*[AB]\d') { return 'arc' }; return 'igpu' }
    }
    return 'other'
}

# The card the game will use (discrete first, then the most memory), with vendor
# rules. Never throws: a PC where WMI fails gets an "unknown" card and a warning.
function Get-GpuInfo {
    $info = @{ Name = 'Unknown GPU'; Driver = '?'; VramGB = 0; Vendor = 'other'; Arch = 'other'; IsAmd = $false; IsNvidia = $false; IsIntel = $false
        Integrated = $false; RefreshHz = 0; ScreenH = 0; Count = 0; Others = @(); Tier = 'unknown'; DriverNv = '' }
    try {
        $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -notmatch 'Basic Display|Remote|Virtual|Parsec|Meta Virtual|Citrix|DisplayLink' })
        $info.Count = $gpus.Count
        $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        $regs = @(Get-ChildItem -LiteralPath $class -ErrorAction SilentlyContinue | ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue })
        $cands = foreach ($g in $gpus) {
            $vendor = Get-GpuVendor $g; $arch = Get-GpuArch $vendor ([string]$g.Name)
            # Win32_VideoController.AdapterRAM is 32-bit (caps at 4 GB): the 64-bit value is in the driver key.
            $vram = 0
            foreach ($p in $regs) { if ($p -and $p.DriverDesc -eq $g.Name -and $p.'HardwareInformation.qwMemorySize') { $vram = [math]::Round([double]$p.'HardwareInformation.qwMemorySize' / 1GB); break } }
            if (-not $vram -and $g.AdapterRAM) { $vram = [math]::Round([double][uint32]$g.AdapterRAM / 1GB) }
            $integrated = ($arch -eq 'igpu')
            $score = $(if (-not $integrated -and $vendor -in 'nvidia', 'amd') { 3 } elseif (-not $integrated) { 2 } else { 1 }) * 1000 + $vram
            [pscustomobject]@{ G = $g; Vendor = $vendor; Arch = $arch; Vram = $vram; Integrated = $integrated; Score = $score }
        }
        $pick = @($cands | Sort-Object Score -Descending) | Select-Object -First 1
        if ($pick) {
            $info.Name = [string]$pick.G.Name; $info.Driver = [string]$pick.G.DriverVersion; $info.VramGB = $pick.Vram
            $info.Vendor = $pick.Vendor; $info.Arch = $pick.Arch; $info.Integrated = $pick.Integrated
            $info.IsAmd = ($pick.Vendor -eq 'amd'); $info.IsNvidia = ($pick.Vendor -eq 'nvidia'); $info.IsIntel = ($pick.Vendor -eq 'intel')
            $info.RefreshHz = [int]$pick.G.CurrentRefreshRate
            # Screen height for the output size (the laptop's iGPU drives the panel when the dGPU reports none).
            $info.ScreenH = [int]$pick.G.CurrentVerticalResolution
            if (-not $info.ScreenH) { $info.ScreenH = [int](@($cands | ForEach-Object { [int]$_.G.CurrentVerticalResolution }) | Measure-Object -Maximum).Maximum }
            $info.Others = @($cands | Where-Object { $_ -ne $pick } | ForEach-Object { [string]$_.G.Name })
            # NVIDIA's own version: the last five digits of the Windows driver version (32.0.15.6094 -> 560.94).
            if ($info.IsNvidia -and $info.Driver -match '^\d+\.\d+\.(\d+)\.(\d+)$') {
                $digits = $Matches[1] + $Matches[2].PadLeft(4, '0')
                if ($digits.Length -ge 5) { $last5 = $digits.Substring($digits.Length - 5); $info.DriverNv = '{0}.{1}' -f $last5.Substring(0, 3), $last5.Substring(3) }
            }
        }
    } catch { }
    $info.Tier = Get-GpuTier $info
    return $info
}

# supported : what the engine targets (RTX 20+ / RDNA 2+ with 6 GB or more)
# weak      : may start, expect low FPS / crashes (under 6 GB, Intel Arc, unknown)
# unsupported: integrated graphics or a card without D3D12 mesh shaders / SM 6.6
#             (GTX 10 and older, RX 5000 and older): the launcher still lets you try.
function Get-GpuTier($gpu) {
    if ($gpu.Integrated -or $gpu.Arch -in 'old', 'gcn', 'rdna1', 'igpu') { return 'unsupported' }
    if ($gpu.Vendor -eq 'other' -or $gpu.Name -eq 'Unknown GPU') { return 'unknown' }
    if ($gpu.IsIntel -or ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 6)) { return 'weak' }
    return 'supported'
}

# ---------------------------------------------------------------- CPU / RAM extras
$LnwCpuFeatures = @'
using System.Runtime.InteropServices;
public static class LnwCpuFeat {
    [DllImport("kernel32.dll")] static extern bool IsProcessorFeaturePresent(uint f);
    // PF_AVX2_INSTRUCTIONS_AVAILABLE = 40
    public static bool Avx2() { try { return IsProcessorFeaturePresent(40); } catch { return true; } }
}
'@
function Test-Avx2 {
    try { if (-not ('LnwCpuFeat' -as [type])) { Add-Type -TypeDefinition $LnwCpuFeatures }; return [LnwCpuFeat]::Avx2() } catch { return $true }
}

function Get-MemoryInfo {
    $m = @{ TotalGB = 0; FreeGB = 0; PagefileAuto = $null; PagefileMB = 0; CommitLimitGB = 0 }
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $m.TotalGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1); $m.FreeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
        $m.CommitLimitGB = [math]::Round($os.TotalVirtualMemorySize / 1MB, 1)
    } catch { }
    try { $m.PagefileAuto = [bool](Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).AutomaticManagedPagefile } catch { }
    try { $m.PagefileMB = [int](@(Get-CimInstance Win32_PageFileUsage -ErrorAction Stop) | Measure-Object AllocatedBaseSize -Sum).Sum } catch { }
    return $m
}

# ---------------------------------------------------------------- low-end guard
# What the launcher does on a weak PC: a level (ok / weak / unsupported), the messages
# to show (string-table keys + args) and the preset it suggests. Never blocks: the
# user may always try.
# Intel 1st-3rd gen Core (iX-xxx / iX-2xxx / iX-3xxx), Core 2, Pentium/Celeron of that age, AMD before Ryzen.
function Test-VeryOldCpu($cpu) {
    $n = [string]$cpu.Name
    if ($n -match 'Core\(TM\)2|Core 2 ') { return $true }
    if ($n -match 'i[3579]-([2-3]\d{3}|\d{3})[A-Z]*\b') { return $true }
    if ($n -match '(Pentium|Celeron)' -and $n -match '\b(G[12]\d{3}|[2-4]\d{3}|[A-Z]\d{3}|\d{3})\b') { return $true }
    if ($n -match 'AMD' -and $n -match 'Phenom|Athlon|FX-|A[468]-\d|Opteron|Sempron') { return $true }
    return $false
}
# ---------------------------------------------------------------- CPU tier (round 10)
# How much CPU a game frame gets, beyond the thread count: core generation (IPC), SMT, E-cores
# and a stacked cache (X3D). From the processor name (no benchmark is run). Score = IPC x
# (P-cores + 0.3 x SMT threads + 0.2 x E-cores), P-cores up to 8, the rest up to 8 each.
# IPC by core family, relative to Intel Skylake..Comet Lake (6th-10th gen) = 1.0:
#   Intel 2nd-5th gen 0.75-0.9, 11th gen 1.15, 12th gen 1.35, 13th/14th 1.4, Core Ultra 200 1.45;
#   AMD Zen/Zen+ (Ryzen 1000/2000, 3000G APUs) 0.85-0.9, Zen 2 (3000) 1.0, Zen 3 (5000) 1.25,
#   Zen 4 (7000/8000) 1.4, Zen 5 (9000) 1.5; X3D (large stacked L3, which games use well) x1.15.
# Tiers: entry < 5 (the guard's weak CPUs), low < 8.5 (CPU-bound next to a strong card),
# mid < 12, high above. Reference: i5-9400F 6.0 low, i5-10400F 7.8 low, Ryzen 5 3600 7.8 low,
# Ryzen 5 5600 9.8 mid, i5-12400F 10.5 mid, i5-12600K 11.6 mid, Ryzen 7 7800X3D 16.7 high.
function Get-CpuTier($cpu) {
    $n = [string]$cpu.Name
    $r = @{ Tier = 'mid'; Score = 0.0; Ipc = 1.0; Family = ''; X3D = $false }
    $ipc = 1.0; $fam = ''
    if ($n -match 'Ultra\s*\d\s*2\d\d') { $ipc = 1.45; $fam = 'core-ultra-2' }
    elseif ($n -match 'Ultra\s*\d\s*1\d\d') { $ipc = 1.35; $fam = 'core-ultra-1' }
    elseif ($n -match 'i[3579]-(1[0-4])\d{3}') {
        $g = [int]$Matches[1]
        $ipc = switch ($g) { 10 { 1.0 } 11 { 1.15 } 12 { 1.35 } default { 1.4 } }
        $fam = "intel-$g"
    } elseif ($n -match 'i[3579]-([2-9])\d{3}') {
        $g = [int]$Matches[1]
        $ipc = switch ($g) { 2 { 0.75 } 3 { 0.78 } 4 { 0.85 } 5 { 0.9 } default { 1.0 } }
        $fam = "intel-$g"
    } elseif ($n -match 'Ryzen\s+\d+\s+(PRO\s+)?(\d)(\d)\d\d') {
        $series = [int]$Matches[2]
        $apu = $n -match 'Ryzen\s+\d+\s+(PRO\s+)?\d{4}G'
        $ipc = switch ($series) { 1 { 0.85 } 2 { 0.9 } 3 { if ($apu) { 0.9 } else { 1.0 } } 4 { 1.2 } 5 { 1.25 } 6 { 1.25 } 7 { 1.4 } 8 { 1.4 } 9 { 1.5 } default { 1.0 } }
        $fam = "ryzen-$series"
    }
    if ($n -match 'X3D') { $ipc *= 1.15; $r.X3D = $true }
    $cores = [int]$cpu.Cores; $threads = [int]$cpu.Threads
    if ($cpu.Hybrid -and $cpu.PCores -gt 0) {
        $p = [int]$cpu.PCores; $smt = [math]::Max(0, [int]$cpu.PThreads - $p); $e = [int]$cpu.ECores
    } else {
        $p = $cores; $smt = [math]::Max(0, $threads - $cores); $e = 0
    }
    if ($p -le 0) { $p = [math]::Max(1, $threads) }
    $score = $ipc * ([math]::Min($p, 8) + 0.3 * [math]::Min($smt, 8) + 0.2 * [math]::Min($e, 8))
    $r.Score = [math]::Round($score, 1); $r.Ipc = [math]::Round($ipc, 2); $r.Family = $fam
    $r.Tier = if ($score -lt 5) { 'entry' } elseif ($score -lt 8.5) { 'low' } elseif ($score -lt 12) { 'mid' } else { 'high' }
    return $r
}
function Get-HardwareGuard($gpu, $cpu) {
    $g = @{ Level = 'ok'; Msgs = New-Object System.Collections.ArrayList; Preset = '' }
    $raise = { param($lvl) if ($lvl -eq 'unsupported' -or ($lvl -eq 'weak' -and $g.Level -eq 'ok')) { $g.Level = $lvl } }
    switch ($gpu.Tier) {
        'unsupported' { & $raise 'unsupported'; [void]$g.Msgs.Add(@('guard.gpu_unsupported', $gpu.Name)) }
        'weak' { & $raise 'weak'; [void]$g.Msgs.Add(@('guard.gpu_weak', $gpu.Name, $gpu.VramGB)) }
        'unknown' { & $raise 'weak'; [void]$g.Msgs.Add(@('guard.gpu_unknown')) }
    }
    if ($cpu.RamGB -gt 0 -and $cpu.RamGB -lt 12) { & $raise 'weak'; [void]$g.Msgs.Add(@('guard.ram_low', $cpu.RamGB)) }
    elseif ($cpu.RamGB -gt 0 -and $cpu.RamGB -lt 16) { [void]$g.Msgs.Add(@('guard.ram_16', $cpu.RamGB)) }
    # A CPU with few threads is not a weak PC: with a supported GPU it is "CPU-limited" (CPU assist,
    # frame generation and CPU-side cuts, GPU picture kept). Only a truly low CPU counts as weak:
    # under 4 cores, no AVX2, or a very old generation (before Intel 4th gen Core / AMD Ryzen).
    if ($cpu.Cores -gt 0 -and $cpu.Cores -lt 4) { & $raise 'weak'; [void]$g.Msgs.Add(@('guard.cpu_low', $cpu.Cores, $cpu.Threads)) }
    if (-not (Test-Avx2)) { & $raise 'weak'; [void]$g.Msgs.Add(@('guard.no_avx2')) }
    if (Test-VeryOldCpu $cpu) { & $raise 'weak'; [void]$g.Msgs.Add(@('guard.cpu_old', $cpu.Name)) }
    if ($g.Level -ne 'ok' -or ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 8)) { $g.Preset = 'lowend' }
    $strongGpu = -not $gpu.Integrated -and $gpu.Tier -eq 'supported' -and -not ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 8)
    $g.CpuLimited = [bool]($g.Preset -ne 'lowend' -and $strongGpu -and $cpu.Threads -gt 0 -and $cpu.Threads -lt 8)
    # Round 10: the CPU tier (generation / IPC / cache, not only threads). CpuBound: a strong card
    # next to a low-tier CPU. It turns on the engine's CPU-side helpers and lets spare GPU time go
    # into picture; the settings cuts of CPU assist stay tied to CpuLimited (few threads) as before.
    $g.CpuTier = Get-CpuTier $cpu
    $g.CpuBound = [bool]($g.Preset -ne 'lowend' -and $strongGpu -and ($g.CpuLimited -or $g.CpuTier.Tier -in 'entry', 'low'))
    return $g
}
function Format-GuardText($guard) {
    $lines = foreach ($m in $guard.Msgs) { if ($m.Count -gt 1) { T $m[0] @($m[1..($m.Count - 1)]) } else { T $m[0] } }
    return ($lines -join "`r`n")
}

# ---------------------------------------------------------------- NVIDIA shader heap
# The engine's "nv-profile" (no arguments) only READS the driver profile, no admin needed.
# NVIDIA keeps compiled pipelines in a 512 MiB heap by default; filling it ends in
# 0x887A0005 device-removed crashes (upstream umbrella #3281, #841; the fix every
# RTX 40 report used: 2048 MiB on 12 GB cards, 1024 MiB on 8-10 GB).
function Get-NvHeapWanted($gpu) { if ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 11) { return 1024 } else { return 2048 } }
function Get-NvShaderHeap([string]$exe) {
    $r = @{ Known = $false; MB = 0; Duplicate = $false; Text = '' }
    if (-not $exe -or -not (Test-Path -LiteralPath $exe)) { return $r }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exe; $psi.Arguments = 'nv-profile'; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit(15000)) { try { $p.Kill() } catch { }; return $r }
        $text = $outTask.Result + "`n" + $errTask.Result
        $r.Text = $text.Trim()
        $own = [IO.Path]::GetFileName($exe)
        $line = @($text -split "`r?`n" | Where-Object { $_ -match [regex]::Escape($own) -and $_ -match 'shader heap' }) | Select-Object -First 1
        if (-not $line) { $line = @($text -split "`r?`n" | Where-Object { $_ -match 'shader heap' }) | Select-Object -First 1 }
        if ($line -match 'shader heap (\d+) MiB') { $r.Known = $true; $r.MB = [int]$Matches[1] }
        elseif ($line -match 'not set') { $r.Known = $true; $r.MB = 512 }
        $r.Duplicate = ($text -match 'did not identify the same profile')
    } catch { }
    return $r
}
# Runs "<exe> nv-profile --mb N" elevated (Windows shows its UAC prompt). $true when it ran and exited 0.
function Set-NvShaderHeap([string]$exe, [int]$mb) {
    try {
        $p = Start-Process -FilePath $exe -ArgumentList @('nv-profile', '--mb', [string]$mb) -Verb RunAs -Wait -PassThru -WindowStyle Hidden
        return ($p.ExitCode -eq 0)
    } catch { return $false }
}

# ---------------------------------------------------------------- PC check
# Rows: @{ State = ok|warn|fail|info; Text }. Read-only; the dialog offers the one fix
# the launcher can make itself (the NVIDIA shader heap) and says how to fix the rest.
function Get-PcChecks($gpu, $cpu, [string]$exe, [string]$gameDir) {
    $rows = New-Object System.Collections.ArrayList
    $add = { param($state, $key) $a = @($args); [void]$rows.Add(@{ State = $state; Text = $(if ($a.Count) { T $key $a } else { T $key }) }) }
    # GPU
    $vram = if ($gpu.VramGB) { "$($gpu.VramGB) GB" } else { '?' }
    switch ($gpu.Tier) {
        'supported' { & $add 'ok' 'chk.gpu_ok' $gpu.Name $vram (T ('arch.' + $gpu.Arch)) }
        'weak' { & $add 'warn' 'chk.gpu_weak' $gpu.Name $vram }
        'unsupported' { & $add 'fail' 'chk.gpu_unsupported' $gpu.Name }
        default { & $add 'warn' 'chk.gpu_unknown' }
    }
    if ($gpu.Others.Count) { & $add 'info' 'chk.gpu_others' ($gpu.Others -join ', ') $gpu.Name }
    if ($gpu.IsNvidia) { & $add 'info' 'chk.driver_nv' $(if ($gpu.DriverNv) { $gpu.DriverNv } else { $gpu.Driver }) }
    else { & $add 'info' 'chk.driver' $gpu.Driver }
    # Hardware-accelerated GPU scheduling (DLSS frame generation needs it; FSR FG works without).
    $hags = $null
    try { $hags = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction Stop).HwSchMode } catch { }
    if ($hags -eq 2) { & $add 'ok' 'chk.hags_on' }
    elseif ($gpu.IsNvidia) { & $add 'warn' 'chk.hags_off_nv' }
    else { & $add 'info' 'chk.hags_off' }
    # NVIDIA shader heap
    if ($gpu.IsNvidia) {
        $want = Get-NvHeapWanted $gpu
        if (-not $exe) { & $add 'info' 'chk.heap_no_exe' $want }
        else {
            $h = Get-NvShaderHeap $exe
            if (-not $h.Known) { & $add 'warn' 'chk.heap_unknown' $want }
            elseif ($h.MB -ge $want) { & $add 'ok' 'chk.heap_ok' $h.MB }
            else { & $add 'fail' 'chk.heap_low' $h.MB $want }
            if ($h.Duplicate) { & $add 'warn' 'chk.heap_duplicate' }
        }
    }
    # Upscaler / frame-generation / SDL runtimes in bin\. Round 14: checked against the pinned hashes in
    # LnwZaTH-Runtimes.ps1. Missing files are fetched by the pre-flight (auto_runtimes=1) or the
    # "Download runtime files" button; a file with a different hash is reported and never replaced.
    $rtPc = $null
    try { $rtPc = @(Get-RuntimeStatus -Ids @('dlss', 'dlss-fg', 'fsr', 'sdl')) } catch { $rtPc = $null }
    if ($rtPc) {
        $autoRtPc = $true
        try { $cvPc = Get-Variable -Name cfg -Scope Script -ValueOnly -ErrorAction Stop; if ($cvPc -and [string]$cvPc['auto_runtimes'] -eq '0') { $autoRtPc = $false } } catch { }
        $rtMap = @{}; foreach ($st in $rtPc) { $rtMap[[string]$st.Id] = $st }
        $emitRt = {
            param($st, $okKey, $badKey, $missAutoKey, $missKey, $missState)
            if (-not $st) { return }
            $s = [string]$st.State
            if ($s -eq 'ok') { & $add 'ok' $okKey }
            elseif ($s -eq 'mismatch') { & $add 'warn' $badKey }
            elseif ($autoRtPc) { & $add $missState $missAutoKey }
            else { & $add $missState $missKey }
        }
        if ($gpu.IsNvidia) {
            & $emitRt $rtMap['dlss'] 'chk.dlss_ok' 'chk.dlss_mismatch' 'chk.dlss_missing_auto' 'chk.dlss_missing' 'warn'
            if ($gpu.Arch -in 'ada', 'blackwell') { & $emitRt $rtMap['dlss-fg'] 'chk.dlssg_ok' 'chk.dlssg_mismatch' 'chk.dlssg_missing_auto' 'chk.dlssg_missing' 'info' }
        }
        $fst = $rtMap['fsr']
        if ($fst) {
            $fs = [string]$fst.State
            if ($fs -eq 'ok') { & $add 'ok' 'chk.fsr_ok' }
            elseif ($fs -eq 'mismatch') { & $add 'warn' 'chk.fsr_mismatch' }
            elseif ($gpu.IsAmd) { if ($autoRtPc) { & $add 'warn' 'chk.fsr_missing_auto' } else { & $add 'warn' 'chk.fsr_missing' } }
            else { & $add 'info' 'chk.fsr_missing_nv' }
        }
        $sst = $rtMap['sdl']
        if ($sst -and [string]$sst.State -ne 'ok') {
            if ([string]$sst.State -eq 'mismatch') { & $add 'warn' 'chk.sdl_mismatch' }
            elseif ($autoRtPc) { & $add 'warn' 'chk.sdl_missing_auto' } else { & $add 'warn' 'chk.sdl_missing' }
        }
    } else {
        # Fallback (runtime module missing): plain presence checks.
        $dlss = Test-Path -LiteralPath (Join-Path $Root 'bin\dlss\nvngx_dlss.dll')
        $dlssg = Test-Path -LiteralPath (Join-Path $Root 'bin\dlss\nvngx_dlssg.dll')
        $fsr = Test-Path -LiteralPath (Join-Path $Root 'bin\fsr\amd_fidelityfx_loader_dx12.dll')
        if ($gpu.IsNvidia) {
            if ($dlss) { & $add 'ok' 'chk.dlss_ok' } else { & $add 'warn' 'chk.dlss_missing' }
            if ($gpu.Arch -in 'ada', 'blackwell') { if ($dlssg) { & $add 'ok' 'chk.dlssg_ok' } else { & $add 'info' 'chk.dlssg_missing' } }
        }
        if ($fsr) { & $add 'ok' 'chk.fsr_ok' } elseif ($gpu.IsAmd) { & $add 'warn' 'chk.fsr_missing' } else { & $add 'info' 'chk.fsr_missing_nv' }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'bin\shader-replace'))) { & $add 'warn' 'chk.shader_replace_missing' }
    # Memory and page file
    $mem = Get-MemoryInfo
    if ($mem.TotalGB -gt 0) {
        $state = if ($mem.TotalGB -lt 12) { 'fail' } elseif ($mem.TotalGB -lt 15) { 'warn' } else { 'ok' }
        & $add $state 'chk.ram' $mem.TotalGB $mem.FreeGB
    }
    if ($mem.PagefileAuto -eq $true) { & $add 'ok' 'chk.pagefile_auto' }
    elseif ($mem.PagefileMB -le 0) { & $add $(if ($mem.TotalGB -le 32) { 'fail' } else { 'warn' }) 'chk.pagefile_none' }
    elseif ($mem.PagefileMB -lt 16384 -and $mem.TotalGB -le 16) { & $add 'warn' 'chk.pagefile_small' ([math]::Round($mem.PagefileMB / 1024)) }
    else { & $add 'ok' 'chk.pagefile_set' ([math]::Round($mem.PagefileMB / 1024)) }
    # CPU
    if (-not (Test-Avx2)) { & $add 'warn' 'chk.no_avx2' }
    if ($cpu.Threads -gt 0) { & $add $(if ($cpu.Threads -lt 8) { 'warn' } else { 'ok' }) 'chk.cpu' $cpu.Name $cpu.Cores $cpu.Threads }
    # Windows
    $build = 0; try { $build = [int](Get-CimInstance Win32_OperatingSystem).BuildNumber } catch { }
    if ($build -ge 22000) { & $add 'ok' 'chk.windows' $build } elseif ($build -ge 19041) { & $add 'warn' 'chk.windows_old' $build } elseif ($build -gt 0) { & $add 'fail' 'chk.windows_too_old' $build }
    # Disk space: the shader cache grows to several GB.
    try {
        $drive = New-Object System.IO.DriveInfo((Split-Path -Qualifier $Root))
        $free = [math]::Round($drive.AvailableFreeSpace / 1GB)
        & $add $(if ($free -lt 10) { 'fail' } elseif ($free -lt 25) { 'warn' } else { 'ok' }) 'chk.disk_free' $drive.Name $free
    } catch { }
    if ($gameDir -and (Test-Path -LiteralPath $gameDir)) {
        $dw = Get-GameDiskWarning $gameDir
        if ($dw) { [void]$rows.Add(@{ State = 'warn'; Text = $dw }) } else { & $add 'ok' 'chk.game_disk' }
    } else { & $add 'warn' 'chk.no_game' }
    if (-not $exe) { & $add 'fail' 'chk.no_exe' }
    # Overlays and controller remappers that are known to break or slow down the layer.
    $known = @{ 'RTSS' = 'RivaTuner'; 'MSIAfterburner' = 'MSI Afterburner'; 'DS4Windows' = 'DS4Windows'; 'reWASD' = 'reWASD'; 'Overwolf' = 'Overwolf'; 'x360ce' = 'x360ce' }
    $running = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $known.ContainsKey($_.ProcessName) } | ForEach-Object { $known[$_.ProcessName] } | Select-Object -Unique)
    if ($running.Count) { & $add 'warn' 'chk.overlays' ($running -join ', ') } else { & $add 'ok' 'chk.no_overlays' }
    return $rows
}

# ---------------------------------------------------------------- crash advice
# Exit code -> what to try, in the current language. Codes: DXGI device removed /
# hung / reset, access violation, fail-fast (often out of memory), out of commit.
function Get-CrashAdvice([int]$rc, $gpu, $cpu) {
    # PowerShell 5.1 cannot cast a negative exit code (for example -1073741819) to UInt32.
    # Mask with a 64-bit literal first, then format the low 32 bits.
    $hex = '0x{0:X8}' -f ([int64]$rc -band 0xFFFFFFFFL)
    $out = New-Object System.Collections.ArrayList
    [void]$out.Add((T 'crash.code' $rc $hex))
    switch ($hex) {
        { $_ -in '0x887A0005', '0x887A0006', '0x887A0007', '0x887A0020' } {
            [void]$out.Add((T 'crash.device_removed'))
            if ($gpu.IsNvidia) {
                [void]$out.Add((T 'crash.nv_heap' (Get-NvHeapWanted $gpu)))
                [void]$out.Add((T 'crash.nv_profiles'))
                [void]$out.Add((T 'crash.nv_fg'))
            } elseif ($gpu.IsAmd) { [void]$out.Add((T 'crash.amd_driver')) }
            [void]$out.Add((T 'crash.lower_preset'))
            [void]$out.Add((T 'crash.temps'))
        }
        '0xC0000005' { [void]$out.Add((T 'crash.access')); [void]$out.Add((T 'crash.cache')) }
        { $_ -in '0xC0000409', '0xC0000017', '0xC00000FD', '0x000005AF' } {
            [void]$out.Add((T 'crash.memory'))
            if ($cpu.RamGB -gt 0 -and $cpu.RamGB -le 16) { [void]$out.Add((T 'crash.memory_16')) }
        }
        default { [void]$out.Add((T 'crash.generic')) }
    }
    [void]$out.Add((T 'crash.pc_check'))
    return @($out)
}
