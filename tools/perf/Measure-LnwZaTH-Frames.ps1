<#
  LnwZaTH P0: frame-time statistics from one or more PresentMon / frame-time CSV files.
  Does not start the game and does not capture. Capture with PresentMon yourself, e.g.
    PresentMon.exe --process_name LnwZaTH.exe --output_file docs\perf\raw\A-scene1-run1.csv

    .\tools\perf\Measure-LnwZaTH-Frames.ps1 -Csv docs\perf\raw\A-scene1-run1.csv -Label A-scene1-run1
    .\tools\perf\Measure-LnwZaTH-Frames.ps1 -Csv docs\perf\raw\*.csv -SkipSeconds 20

  Writes a summary CSV next to the first input (or -Out) and prints a table.
  Columns: avg FPS, 1% low, p95 ms, p99 ms, frames, first-frame seconds (when the CSV has a time column).
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string[]]$Csv, [string]$Label = '', [double]$SkipSeconds = 0, [string]$Out = '')
$ErrorActionPreference = 'Stop'
$perfRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. (Join-Path $perfRoot 'LnwZaTH-Safety.ps1')
. (Join-Path $perfRoot 'LnwZaTH-Benchmark.ps1')

$files = @()
foreach ($item in $Csv) { $files += @(Get-ChildItem -Path $item -File | ForEach-Object { $_.FullName }) }
if ($files.Count -eq 0) { throw 'no CSV files found' }
$rows = New-Object System.Collections.ArrayList
foreach ($file in $files) {
    $ms = @(Read-LnwFrameTimesCsv $file)
    if ($SkipSeconds -gt 0 -and $ms.Count -gt 0) {
        $acc = 0.0; $start = 0
        while ($start -lt $ms.Count -and $acc -lt ($SkipSeconds * 1000.0)) { $acc += $ms[$start]; $start++ }
        $ms = @($ms[$start..($ms.Count - 1)])
    }
    $lab = if ($Label -and $files.Count -eq 1) { $Label } else { [IO.Path]::GetFileNameWithoutExtension($file) }
    $stat = Measure-LnwFrameTimes ([double[]]$ms) $lab
    if (-not $stat) { Write-Warning ("{0}: fewer than 10 usable frames" -f $file); continue }
    $first = Get-LnwFirstFrameSeconds $file
    [void]$rows.Add([pscustomobject]@{
        label = $stat.label; frames = $stat.frames; avg_fps = $stat.avg_fps; low_1pct_fps = $stat.low_1pct_fps
        p95_ms = $stat.p95_ms; p99_ms = $stat.p99_ms; first_frame_s = $(if ($null -ne $first) { $first } else { '' }); source = $file
    })
}
$rows | Format-Table -AutoSize | Out-String | Write-Host
if (-not $Out) { $Out = Join-Path (Split-Path -Parent $files[0]) 'frames-summary.csv' }
$rows | Export-Csv -LiteralPath $Out -NoTypeInformation -Encoding UTF8
Write-Host ("summary: " + $Out)
