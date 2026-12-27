<#
  LnwZaTH live machine status (optimization plan P2): CPU %, cores, GHz, RAM used/total and VRAM used/total.
  Every source has a fallback and every failure is logged (logs\live-status.log) instead of being silent.
  Pure parsing helpers are separated from the Windows calls so the logic tests can feed mock output.

  Fallback chain:
    CPU %   : .NET PerformanceCounter Processor\% Processor Time (_Total, two samples)
              -> Win32_PerfFormattedData_PerfOS_Processor (_Total.PercentProcessorTime)
              -> Win32_Processor.LoadPercentage
    RAM     : Win32_OperatingSystem (TotalVisibleMemorySize / FreePhysicalMemory in KB)
    VRAM    : nvidia-smi --query-gpu=memory.used,memory.total (NVIDIA, when the tool is found)
              -> Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage'
              -> Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory (DedicatedUsage)
#>

function Get-LnwLiveLogPath {
    if (Get-Command Get-LnwPerfPath -ErrorAction SilentlyContinue) { return (Get-LnwPerfPath 'logs\live-status.log') }
    return (Join-Path $PSScriptRoot 'logs\live-status.log')
}

function Write-LnwLiveLog([string]$Message) {
    try {
        $file = Get-LnwLiveLogPath
        $dir = Split-Path -Parent $file
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
        if ((Test-Path -LiteralPath $file) -and ((Get-Item -LiteralPath $file).Length -gt 262144)) {
            $old = $file + '.1'
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
            Move-Item -LiteralPath $file -Destination $old -Force -ErrorAction SilentlyContinue
        }
        $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), [string]$Message
        if (Get-Command Protect-LnwLogText -ErrorAction SilentlyContinue) { $line = Protect-LnwLogText $line }
        [IO.File]::AppendAllText($file, $line + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

# ---------------------------------------------------------------- pure parsers (unit-testable)
# nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader,nounits
# Each line: "981, 12282" (MiB). Returns @{ UsedMB; TotalMB; UsedGB; TotalGB } or $null.
function ConvertFrom-LnwSmiMemoryCsv([string]$Text, [double]$FallbackTotalGb = 0) {
    if (-not $Text) { return $null }
    foreach ($line in ($Text -split "`r?`n")) {
        $t = $line.Trim()
        if (-not $t) { continue }
        $parts = @($t -split '\s*,\s*')
        if ($parts.Count -lt 2) { continue }
        $used = 0.0; $total = 0.0
        $okU = [double]::TryParse($parts[0].Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$used)
        $okT = [double]::TryParse($parts[1].Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$total)
        if (-not $okU) { continue }
        if ($used -lt 0) { continue }
        $totalGb = 0.0
        if ($okT -and $total -gt 0) { $totalGb = $total / 1024.0 } elseif ($FallbackTotalGb -gt 0) { $totalGb = [double]$FallbackTotalGb }
        return @{ UsedMB = [math]::Round($used, 1); TotalMB = $(if ($okT -and $total -gt 0) { [math]::Round($total, 1) } else { 0 }); UsedGB = [double]$used / 1024.0; TotalGB = $totalGb }
    }
    return $null
}

# Sum of GPU adapter dedicated usage samples (objects with CookedValue in bytes) -> GB, or $null.
function ConvertFrom-LnwGpuCounterSamples($Samples) {
    if ($null -eq $Samples) { return $null }
    $sum = 0.0; $n = 0
    foreach ($s in @($Samples)) {
        if ($null -eq $s) { continue }
        $v = $null
        try { $v = $s.CookedValue } catch { $v = $null }
        if ($null -eq $v) { continue }
        $d = 0.0
        if ([double]::TryParse([string]$v, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $sum += $d; $n++ }
    }
    if ($n -eq 0) { return $null }
    return $sum / 1GB
}

# Win32_PerfFormattedData_PerfOS_Processor rows -> _Total PercentProcessorTime (0-100) or $null.
function ConvertFrom-LnwPerfFormattedCpu($Rows) {
    if ($null -eq $Rows) { return $null }
    $total = $null
    foreach ($r in @($Rows)) {
        if ($null -eq $r) { continue }
        if ([string]$r.Name -eq '_Total') { $total = $r; break }
    }
    if ($null -eq $total) { return $null }
    $v = 0.0
    if (-not [double]::TryParse([string]$total.PercentProcessorTime, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return $null }
    if ($v -lt 0) { return $null }
    if ($v -gt 100) { $v = 100 }
    return [math]::Round($v)
}

# Win32_OperatingSystem row (KB) -> @{ UsedGB; TotalGB; Pct } or $null.
function ConvertFrom-LnwOsMemoryRow($Row) {
    if ($null -eq $Row) { return $null }
    $total = 0.0; $free = 0.0
    $okT = [double]::TryParse([string]$Row.TotalVisibleMemorySize, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$total)
    $okF = [double]::TryParse([string]$Row.FreePhysicalMemory, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$free)
    if (-not $okT -or $total -le 0) { return $null }
    if (-not $okF -or $free -lt 0) { $free = 0 }
    $used = [math]::Max(0, $total - $free)
    return @{ UsedGB = $used / 1MB; TotalGB = $total / 1MB; Pct = [math]::Round(100.0 * $used / $total) }
}

function ConvertFrom-LnwCimGpuMemory($Rows) {
    if ($null -eq $Rows) { return $null }
    $sum = 0.0; $n = 0
    foreach ($r in @($Rows)) {
        if ($null -eq $r) { continue }
        $d = 0.0
        if ([double]::TryParse([string]$r.DedicatedUsage, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $sum += $d; $n++ }
    }
    if ($n -eq 0) { return $null }
    return $sum / 1GB
}

# ---------------------------------------------------------------- live readers
function Get-LnwNvidiaSmiPath {
    try {
        $c = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
        if ($c -and $c.Source) { return [string]$c.Source }
    } catch { }
    foreach ($p in @('C:\Windows\System32\nvidia-smi.exe', 'C:\Program Files\NVIDIA Corporation\NVSMI\nvidia-smi.exe')) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return ''
}

function Get-LnwLiveCpuPercent($Errors) {
    # 1) .NET PerformanceCounter (two samples), English counter names work on localized Windows.
    try {
        $pc = New-Object System.Diagnostics.PerformanceCounter('Processor', '% Processor Time', '_Total')
        try {
            [void]$pc.NextValue()
            Start-Sleep -Milliseconds 150
            $v = [double]$pc.NextValue()
            if ($v -ge 0 -and $v -le 100) { return @{ Value = [math]::Round($v); Source = 'PerformanceCounter' } }
        } finally { try { $pc.Dispose() } catch { } }
    } catch { [void]$Errors.Add('cpu PerformanceCounter: ' + $_.Exception.Message) }
    # 2) CIM formatted performance class
    try {
        $rows = @(Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop)
        $v = ConvertFrom-LnwPerfFormattedCpu $rows
        if ($null -ne $v) { return @{ Value = $v; Source = 'Win32_PerfFormattedData_PerfOS_Processor' } }
    } catch { [void]$Errors.Add('cpu PerfFormattedData: ' + $_.Exception.Message) }
    # 3) WMI Win32_Processor.LoadPercentage
    try {
        $cores = @(Get-CimInstance Win32_Processor -ErrorAction Stop)
        $loads = @($cores | ForEach-Object { $_.LoadPercentage } | Where-Object { $null -ne $_ })
        if ($loads.Count -gt 0) {
            $avg = ($loads | Measure-Object -Average).Average
            return @{ Value = [math]::Round([double]$avg); Source = 'Win32_Processor.LoadPercentage' }
        }
    } catch { [void]$Errors.Add('cpu Win32_Processor: ' + $_.Exception.Message) }
    return $null
}

function Get-LnwLiveVramUsedGB($gpu, [double]$TotalGb, $Errors) {
    $used = $null; $source = ''; $total = $TotalGb
    # 1) nvidia-smi for NVIDIA cards (or whenever the tool exists)
    $wantSmi = ($gpu -and ([bool]$gpu.IsNvidia -or ([string]$gpu.Vendor -eq 'nvidia')))
    if ($wantSmi -or -not $gpu) {
        $smi = Get-LnwNvidiaSmiPath
        if ($smi) {
            try {
                $out = (& $smi --query-gpu=memory.used,memory.total --format=csv,noheader,nounits 2>$null | Out-String)
                $parsed = ConvertFrom-LnwSmiMemoryCsv $out $TotalGb
                if ($parsed) { $used = $parsed.UsedGB; if ($parsed.TotalGB -gt 0) { $total = $parsed.TotalGB }; $source = 'nvidia-smi' }
                else { [void]$Errors.Add('vram nvidia-smi: no usable memory line') }
            } catch { [void]$Errors.Add('vram nvidia-smi: ' + $_.Exception.Message) }
        } else { [void]$Errors.Add('vram nvidia-smi: not found') }
    }
    # 2) GPU performance counters
    if ($null -eq $used) {
        try {
            $samples = (Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage' -ErrorAction Stop).CounterSamples
            $g = ConvertFrom-LnwGpuCounterSamples $samples
            if ($null -ne $g) { $used = $g; $source = 'Get-Counter GPU Adapter Memory' }
        } catch { [void]$Errors.Add('vram Get-Counter: ' + $_.Exception.Message) }
    }
    # 3) CIM formatted GPU memory class
    if ($null -eq $used) {
        try {
            $rows = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory -ErrorAction Stop)
            $g = ConvertFrom-LnwCimGpuMemory $rows
            if ($null -ne $g) { $used = $g; $source = 'Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory' }
        } catch { [void]$Errors.Add('vram CIM GPUAdapterMemory: ' + $_.Exception.Message) }
    }
    return @{ UsedGB = $used; TotalGB = $total; Source = $source }
}

# Full snapshot. Never throws. Returns a hashtable with CpuPct, Cores, CpuGHz, RamUsedGB, RamTotalGB,
# VramUsedGB, VramTotalGB, CpuSource, VramSource, Errors (string[]), Ok, Time.
function Get-LnwLiveMachineSnapshot($gpu, $cpuInfo, [switch]$Log) {
    $errors = New-Object System.Collections.ArrayList
    $snap = @{
        CpuPct = $null; Cores = 0; CpuGHz = $null
        RamUsedGB = $null; RamTotalGB = $null
        VramUsedGB = $null; VramTotalGB = $null
        CpuSource = ''; VramSource = ''; Errors = @(); Ok = $false
        Time = (Get-Date).ToString('s')
    }
    if ($cpuInfo) {
        if ($cpuInfo.Cores) { $snap.Cores = [int]$cpuInfo.Cores }
        if ($cpuInfo.RamGB) { $snap.RamTotalGB = [double]$cpuInfo.RamGB }
    }
    if ($gpu -and $gpu.VramGB) { $snap.VramTotalGB = [double]$gpu.VramGB }

    try {
        $c = @(Get-CimInstance Win32_Processor -ErrorAction Stop)
        if ($c.Count -gt 0) {
            $coreSum = ($c | Measure-Object NumberOfCores -Sum).Sum
            if ($coreSum -and [int]$coreSum -gt 0) { $snap.Cores = [int]$coreSum }
            $mhz = 0.0
            foreach ($one in $c) { if ($one.CurrentClockSpeed -and [double]$one.CurrentClockSpeed -gt $mhz) { $mhz = [double]$one.CurrentClockSpeed } }
            if ($mhz -gt 0) { $snap.CpuGHz = [math]::Round($mhz / 1000.0, 1) }
        }
    } catch { [void]$errors.Add('cpu info: ' + $_.Exception.Message) }

    $cpu = Get-LnwLiveCpuPercent $errors
    if ($cpu) { $snap.CpuPct = [int]$cpu.Value; $snap.CpuSource = [string]$cpu.Source }

    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $mem = ConvertFrom-LnwOsMemoryRow $os
        if ($mem) { $snap.RamUsedGB = $mem.UsedGB; $snap.RamTotalGB = $mem.TotalGB }
    } catch { [void]$errors.Add('ram Win32_OperatingSystem: ' + $_.Exception.Message) }

    $vramTotal = 0.0
    if ($snap.VramTotalGB) { $vramTotal = [double]$snap.VramTotalGB }
    $vram = Get-LnwLiveVramUsedGB $gpu $vramTotal $errors
    if ($null -ne $vram.UsedGB) { $snap.VramUsedGB = [double]$vram.UsedGB }
    if ($vram.TotalGB -gt 0) { $snap.VramTotalGB = [double]$vram.TotalGB }
    $snap.VramSource = [string]$vram.Source

    $snap.Errors = @($errors)
    $snap.Ok = ($null -ne $snap.CpuPct -or $null -ne $snap.RamUsedGB -or $null -ne $snap.VramUsedGB)
    if ($Log) {
        if ($errors.Count -gt 0) { Write-LnwLiveLog ('degraded: ' + ($errors -join ' | ')) }
        elseif ($snap.Ok) { Write-LnwLiveLog ('ok cpu={0}% ({1}) ram={2:0.0}/{3:0.0} GB vram={4:0.00}/{5:0.00} GB ({6})' -f $snap.CpuPct, $snap.CpuSource, $snap.RamUsedGB, $snap.RamTotalGB, $snap.VramUsedGB, $snap.VramTotalGB, $snap.VramSource) }
    }
    return $snap
}
