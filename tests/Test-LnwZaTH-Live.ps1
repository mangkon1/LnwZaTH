<#
  Tests for live machine status (LnwZaTH-Live.ps1): parsing of mocked tool output, fallback readers,
  the background runspace script used by the dashboard, logging, and formatting with Get-LnwBudgetTexts.
    powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-LnwZaTH-Live.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-live-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp | Out-Null
$script:LnwPerfRoot = $tmp
. (Join-Path $repo 'LnwZaTH-Safety.ps1')
. (Join-Path $repo 'LnwZaTH-Perf.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Apply.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Detect.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Budget.ps1')
. (Join-Path $repo 'LnwZaTH-Live.ps1')
. (Join-Path $repo 'LnwZaTH-Ui-Dash.ps1')
$script:LnwPerfRoot = $tmp

$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}

# ---- mock parsing
$smi = ConvertFrom-LnwSmiMemoryCsv "981, 12282`r`n"
Assert-True ($smi -and [math]::Abs($smi.UsedMB - 981) -lt 0.1 -and [math]::Abs($smi.UsedGB - (981 / 1024.0)) -lt 0.001) 'nvidia-smi csv: used MB/GB parsed'
Assert-True ($smi -and [math]::Abs($smi.TotalGB - (12282 / 1024.0)) -lt 0.001) 'nvidia-smi csv: total GB parsed'
$smi2 = ConvertFrom-LnwSmiMemoryCsv "error header`n500, 8000`n900, 8000"
Assert-True ($smi2 -and $smi2.UsedMB -eq 500 -and $smi2.TotalGB -gt 7.8 -and $smi2.TotalGB -lt 7.9) 'nvidia-smi csv: skips bad line and takes the first valid row'
$smi3 = ConvertFrom-LnwSmiMemoryCsv ''
Assert-True ($null -eq $smi3) 'nvidia-smi csv: empty text gives null'
$smi4 = ConvertFrom-LnwSmiMemoryCsv 'n/a' $null
Assert-True ($null -eq $smi4) 'nvidia-smi csv: garbage gives null'
$smi5 = ConvertFrom-LnwSmiMemoryCsv '100, [N/A]' 12
Assert-True ($smi5 -and $smi5.TotalGB -eq 12 -and [math]::Abs($smi5.UsedGB - (100 / 1024.0)) -lt 0.001) 'nvidia-smi csv: total falls back to the card VRAM'

$samples = @([pscustomobject]@{ CookedValue = 1073741824 }, [pscustomobject]@{ CookedValue = 268435456 })
$g = ConvertFrom-LnwGpuCounterSamples $samples
Assert-True ($null -ne $g -and [math]::Abs($g - 1.25) -lt 0.001) ('GPU counter samples summed to GB (' + $g + ')')
Assert-True ($null -eq (ConvertFrom-LnwGpuCounterSamples $null)) 'GPU counter samples: null gives null'

$rows = @([pscustomobject]@{ Name = '0'; PercentProcessorTime = 12 }, [pscustomobject]@{ Name = '_Total'; PercentProcessorTime = 37 })
$cpu = ConvertFrom-LnwPerfFormattedCpu $rows
Assert-True ($cpu -eq 37) 'PerfFormattedData: _Total percent is used'
Assert-True ($null -eq (ConvertFrom-LnwPerfFormattedCpu @([pscustomobject]@{ Name = '0'; PercentProcessorTime = 5 }))) 'PerfFormattedData: missing _Total gives null'
Assert-True ((ConvertFrom-LnwPerfFormattedCpu @([pscustomobject]@{ Name = '_Total'; PercentProcessorTime = 140 })) -eq 100) 'PerfFormattedData: value is clamped to 100'

$osRow = [pscustomobject]@{ TotalVisibleMemorySize = 33478900; FreePhysicalMemory = 22944868 }
$mem = ConvertFrom-LnwOsMemoryRow $osRow
Assert-True ($mem -and [math]::Abs($mem.TotalGB - (33478900 / 1MB)) -lt 0.01) 'OS memory row: total GB from KB'
Assert-True ($mem -and [math]::Abs($mem.UsedGB - ((33478900 - 22944868) / 1MB)) -lt 0.01) 'OS memory row: used GB from total-free'
Assert-True ($mem -and $mem.Pct -eq 31) ('OS memory row: percent used (' + $mem.Pct + ')')
Assert-True ($null -eq (ConvertFrom-LnwOsMemoryRow ([pscustomobject]@{ TotalVisibleMemorySize = 0; FreePhysicalMemory = 1 }))) 'OS memory row: zero total gives null'

$cimGpu = ConvertFrom-LnwCimGpuMemory @([pscustomobject]@{ DedicatedUsage = 1073741824 }, [pscustomobject]@{ DedicatedUsage = 536870912 })
Assert-True ($null -ne $cimGpu -and [math]::Abs($cimGpu - 1.5) -lt 0.001) 'CIM GPU memory summed to GB'

# ---- logging (redacts secrets, never throws)
Write-LnwLiveLog 'token=SECRETLIVE123 sample failed'
$logFile = Join-Path $tmp 'logs\live-status.log'
Assert-True (Test-Path -LiteralPath $logFile) 'live log file is written'
$logText = [IO.File]::ReadAllText($logFile)
Assert-True ($logText -notmatch 'SECRETLIVE123' -and $logText -match 'live-status|sample failed') 'live log redacts secrets and keeps the message'

# ---- real snapshot on this Windows machine (fallbacks + at least one source must work)
$gpu = @{ Name = 'NVIDIA GeForce RTX 4070'; Vendor = 'nvidia'; IsNvidia = $true; IsAmd = $false; VramGB = 12; RefreshHz = 60 }
$cpuInfo = @{ Name = 'Intel(R) Core(TM) i5-9400F'; Vendor = 'GenuineIntel'; Cores = 6; Threads = 6; RamGB = 32; PCores = 0; ECores = 0 }
$snap = Get-LnwLiveMachineSnapshot $gpu $cpuInfo
Assert-True ($snap -and $snap.Ok) 'live snapshot reports Ok'
Assert-True ($null -ne $snap.CpuPct -and $snap.CpuPct -ge 0 -and $snap.CpuPct -le 100) ('live CPU percent is numeric (' + $snap.CpuPct + '% via ' + $snap.CpuSource + ')')
Assert-True ($snap.CpuSource.Length -gt 0) 'live CPU source is recorded'
Assert-True ($snap.Cores -eq 6 -and $snap.CpuGHz -gt 0) ('live cores/GHz (' + $snap.Cores + ' / ' + $snap.CpuGHz + ' GHz)')
Assert-True ($null -ne $snap.RamUsedGB -and $snap.RamTotalGB -gt 0) ('live RAM used/total (' + [math]::Round($snap.RamUsedGB, 1) + '/' + [math]::Round($snap.RamTotalGB, 1) + ' GB)')
Assert-True ($null -ne $snap.VramUsedGB -and $snap.VramTotalGB -gt 0) ('live VRAM used/total (' + [math]::Round($snap.VramUsedGB, 2) + '/' + [math]::Round($snap.VramTotalGB, 2) + ' GB via ' + $snap.VramSource + ')')
Start-Sleep -Milliseconds 450
$snap2 = Get-LnwLiveMachineSnapshot $gpu $cpuInfo
Assert-True ($null -ne $snap2.CpuPct -and $snap2.CpuPct -ne $snap.CpuPct) ('live CPU percent changes between polls (' + $snap.CpuPct + ' -> ' + $snap2.CpuPct + ')')

# ---- formatting for the UI (no '-' when values exist)
$txt = Get-LnwBudgetTexts $snap $false
Assert-True ($txt.Cpu -match '^\d+%.*\d+ cores' -and $txt.Cpu -match 'GHz') ('budget text CPU shows % + cores + GHz: ' + $txt.Cpu)
Assert-True ($txt.Ram -match '/ .* GB' -and $txt.RamSub -match 'used: \d+%') ('budget text RAM shows used/total + %: ' + $txt.Ram + ' / ' + $txt.RamSub)
Assert-True ($txt.Vram -match '/ .* GB' -and $txt.VramSub -match 'used: \d+%') ('budget text VRAM shows used/total + %: ' + $txt.Vram + ' / ' + $txt.VramSub)
Assert-True ($txt.Cpu -ne '-' -and $txt.Vram -ne '-' -and $txt.VramSub -notmatch 'not readable') 'no stuck "-" when the counters are readable'

# ---- the exact background script used by the dashboard runs in a fresh runspace and returns a snapshot
$safetyPath = (Join-Path $repo 'LnwZaTH-Safety.ps1').Replace("'", "''")
$livePath = (Join-Path $repo 'LnwZaTH-Live.ps1').Replace("'", "''")
$scriptText = "param(`$g, `$c); . '$safetyPath'; . '$livePath'; Get-LnwLiveMachineSnapshot `$g `$c -Log"
$ps = [powershell]::Create()
[void]$ps.AddScript($scriptText).AddArgument($gpu).AddArgument($cpuInfo)
try {
    $h = $ps.BeginInvoke()
    $deadline = (Get-Date).AddSeconds(15)
    while (-not $h.IsCompleted -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 100 }
    Assert-True ($h.IsCompleted) 'background sampler script completes'
    if ($h.IsCompleted) {
        $res = $ps.EndInvoke($h)
        $bg = $res[0]
        Assert-True (($bg -is [hashtable]) -and $bg.ContainsKey('CpuPct') -and $null -ne $bg.CpuPct) 'background sampler returns CPU percent'
        Assert-True ($null -ne $bg.RamUsedGB -and $null -ne $bg.VramUsedGB) 'background sampler returns RAM and VRAM usage'
    }
} finally { try { $ps.Dispose() } catch { } }

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
