<#
  LnwZaTH P0: environment snapshot and Windows performance counters (typeperf).
  Read-only. Does not start the game.

    .\tools\perf\Capture-LnwZaTH-Counters.ps1 -Label A-scene1-run1 -Seconds 120

  Writes docs\perf\raw\<label>-environment.json and <label>-counters.csv:
  CPU per core, available memory, process working set / private bytes of the engine
  and the launcher, GPU engine utilization and GPU adapter memory (dedicated / shared).
#>
[CmdletBinding()]
param([string]$Label = 'baseline', [int]$Seconds = 120, [int]$Interval = 1, [string]$OutDir = '')
$ErrorActionPreference = 'Stop'
$perfRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:LnwPerfRoot = $perfRoot
. (Join-Path $perfRoot 'LnwZaTH-Safety.ps1')
. (Join-Path $perfRoot 'LnwZaTH-Perf-Apply.ps1')
. (Join-Path $perfRoot 'LnwZaTH-Benchmark.ps1')
if (-not $OutDir) { $OutDir = Join-Path $perfRoot 'docs\perf\raw' }
if (-not (Test-Path -LiteralPath $OutDir)) { [void](New-Item -ItemType Directory -Path $OutDir -Force) }

$gpu = $null; $cpu = $null
try { $cpu = [ordered]@{ Name = ((Get-CimInstance Win32_Processor | Select-Object -First 1).Name); Cores = 0; Threads = [Environment]::ProcessorCount; PCores = ''; ECores = ''; RamGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) } } catch { }
try { $vc = Get-CimInstance Win32_VideoController | Sort-Object AdapterRAM -Descending | Select-Object -First 1; $gpu = [ordered]@{ Name = $vc.Name; Driver = $vc.DriverVersion; VramGB = ''; RefreshHz = $vc.CurrentRefreshRate; IsNvidia = ($vc.Name -match 'NVIDIA') } } catch { }
$snap = Get-LnwPerfEnvironment $gpu $cpu
$envFile = Join-Path $OutDir ("{0}-environment.json" -f $Label)
Write-LnwAtomicText $envFile ($snap | ConvertTo-Json)
Write-Host ("environment: " + $envFile)

$counters = @(
    '\Processor Information(*)\% Processor Utility',
    '\Memory\Available MBytes',
    '\Process(LnwZaTH*)\Working Set',
    '\Process(LnwZaTH*)\Private Bytes',
    '\Process(powershell*)\Working Set',
    '\GPU Engine(*)\Utilization Percentage',
    '\GPU Adapter Memory(*)\Dedicated Usage',
    '\GPU Adapter Memory(*)\Shared Usage'
)
$csv = Join-Path $OutDir ("{0}-counters.csv" -f $Label)
$samples = [math]::Max(1, [int][math]::Ceiling($Seconds / [math]::Max(1, $Interval)))
$typeperf = Get-Command typeperf.exe -ErrorAction SilentlyContinue
if (-not $typeperf) { Write-Warning 'typeperf.exe not found (Windows only); environment snapshot written only'; return }
& $typeperf.Source @counters -si $Interval -sc $samples -f CSV -o $csv -y 2>&1 | Out-Host
Write-Host ("counters: " + $csv)
