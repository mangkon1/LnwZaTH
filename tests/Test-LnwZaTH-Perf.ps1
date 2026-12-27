<#
  Logic tests for optimization plan P0/P1. Runs on Windows PowerShell 5.1 and pwsh.
    pwsh -NoProfile -File tests\Test-LnwZaTH-Perf.ps1
  Uses a temporary launcher root; never touches the real LnwZaTH.ini.
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-perf-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp | Out-Null
$script:LnwPerfRoot = $tmp
. (Join-Path $repo 'LnwZaTH-Safety.ps1')
. (Join-Path $repo 'LnwZaTH-Perf.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Apply.ps1')
. (Join-Path $repo 'LnwZaTH-Benchmark.ps1')
$script:LnwPerfRoot = $tmp

$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}

# ---- [perf] parsing
$r1 = Resolve-LnwPerfConfig ([ordered]@{}) @()
Assert-True ($r1.Perf['affinity_mode'] -eq 'off') 'default affinity_mode=off'
Assert-True ($r1.Perf['perf_ab'] -eq 'on') 'default perf_ab=on'
Assert-True ($r1.Perf['power_plan_mode'] -eq 'unchanged') 'default power_plan_mode=unchanged'
Assert-True ($r1.Warnings.Count -eq 0) 'no warnings on empty config'

$r2 = Resolve-LnwPerfConfig ([ordered]@{ perf_profile = 'turbo'; affinity_mode = 'PCORE_MAIN'; fps_cap = 'abc' }) @()
Assert-True ($r2.Perf['perf_profile'] -eq 'auto') 'unknown perf_profile falls back to auto'
Assert-True ($r2.Perf['affinity_mode'] -eq 'pcore_main') 'values are case-insensitive'
Assert-True ($r2.Perf['fps_cap'] -eq '0') 'bad fps_cap falls back to 0'
Assert-True ($r2.Warnings.Count -eq 2) 'two warnings for two bad values'

$r3 = Resolve-LnwPerfConfig ([ordered]@{ perf_profile = 'low' }) @()
Assert-True ($r3.Perf['launch_log'] -eq 'quiet') 'profile low suggests quiet launch log'
$r4 = Resolve-LnwPerfConfig ([ordered]@{ perf_profile = 'high' }) @()
Assert-True ($r4.Perf['launch_log'] -eq 'normal') 'profile high keeps normal launch log'
$r5b = Resolve-LnwPerfConfig ([ordered]@{}) @('perf_profile=low')
Assert-True ($r5b.Perf['launch_log'] -eq 'quiet') '-PerfSet perf_profile=low applies the profile'
$r5 = Resolve-LnwPerfConfig ([ordered]@{ perf_profile = 'low'; launch_log = 'quiet' }) @()
Assert-True ($r5.Perf['launch_log'] -eq 'quiet') 'explicit quiet kept'

$r6 = Resolve-LnwPerfConfig ([ordered]@{ affinity_mode = 'off' }) @('affinity_mode=x3d_ccd', 'perf.fps_cap=60', 'nope=1', 'bad')
Assert-True ($r6.Perf['affinity_mode'] -eq 'x3d_ccd') '-PerfSet overrides affinity for this run'
Assert-True ($r6.Perf['fps_cap'] -eq '60') '-PerfSet accepts perf. prefix'
Assert-True ($r6.Warnings.Count -eq 2) '-PerfSet warns on unknown key and bad item'

$r7 = Resolve-LnwPerfConfig ([ordered]@{ affinity_mode = 'pcore_main'; power_plan_mode = 'high_performance'; perf_ab = 'off'; crash_guard = 'off' }) @()
Assert-True ($r7.Perf['affinity_mode'] -eq 'off' -and $r7.Perf['power_plan_mode'] -eq 'unchanged') 'perf_ab=off returns tweaks to defaults (A side)'
Assert-True ($r7.Perf['crash_guard'] -eq 'off') 'perf_ab=off keeps crash_guard choice'

$safe = Get-LnwPerfSafeConfig (Resolve-LnwPerfConfig ([ordered]@{ affinity_mode = 'auto'; game_dvr = 'off'; dgpu_preference = 'force'; swap_effect_upgrade = 'on' }) @()).Perf
Assert-True ($safe['affinity_mode'] -eq 'off' -and $safe['game_dvr'] -eq 'unchanged' -and $safe['dgpu_preference'] -eq 'unchanged' -and $safe['swap_effect_upgrade'] -eq 'off') 'safe mode turns P1 tweaks off'

# every default key is in LnwZaTH.ps1 $IniKeys and LnwZaTH.default.ini
$mainText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.ps1'))
$defText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.default.ini'))
$missing = @()
foreach ($key in $script:LnwPerfDefaults.Keys) {
    if ($mainText -notmatch ('(?m)\b' + [regex]::Escape($key) + '\s*=')) { $missing += "ps1:$key" }
    if ($defText -notmatch ('(?m)^' + [regex]::Escape($key) + '=')) { $missing += "ini:$key" }
}
Assert-True ($missing.Count -eq 0) ('every [perf] key is declared in LnwZaTH.ps1 and default ini ' + ($missing -join ','))

# ---- frame pacing owner
$cfgA = [ordered]@{ no_tearing = '0'; reflex = 'off' }
$gpuN = @{ IsNvidia = $true }
$pA = (Resolve-LnwPerfConfig ([ordered]@{}) @()).Perf
Assert-True ((Get-LnwFramePacingOwner $pA $cfgA $gpuN).Owner -eq 'none') 'pacing auto none'
$pB = (Resolve-LnwPerfConfig ([ordered]@{ fps_cap = '60'; frame_pacing_owner = 'cap' }) @()).Perf
$oB = Get-LnwFramePacingOwner $pB $cfgA $gpuN
Assert-True ($oB.Owner -eq 'cap' -and $oB.ApplyLauncherCap -and $oB.Cap -eq 60) 'launcher cap applies when owner=cap'
$cfgR = [ordered]@{ no_tearing = '0'; reflex = 'on' }
$pC = (Resolve-LnwPerfConfig ([ordered]@{ fps_cap = '60' }) @()).Perf
$oC = Get-LnwFramePacingOwner $pC $cfgR $gpuN
Assert-True ($oC.Owner -eq 'reflex' -and -not $oC.ApplyLauncherCap -and $oC.Notes.Count -eq 1) 'reflex owns pacing; cap not stacked; overlap noted'
$pD = (Resolve-LnwPerfConfig ([ordered]@{ fps_cap = '60'; frame_pacing_owner = 'cap' }) @()).Perf
$oD = Get-LnwFramePacingOwner $pD $cfgR $gpuN
Assert-True ($oD.ApplyLauncherCap -and $oD.Notes.Count -ge 1) 'explicit cap owner applies and warns about overlap'

# ---- ini backup / atomic write / restore
$ini = Join-Path $tmp 'LnwZaTH.ini'
Write-LnwAtomicText $ini "a=1`r`n"
Assert-True (([IO.File]::ReadAllText($ini)) -eq "a=1`r`n") 'atomic write creates file'
$b1 = Backup-LnwIni $ini 20 'test'
Assert-True ($b1 -and (Test-Path -LiteralPath $b1) -and (Test-Path -LiteralPath ($b1 + '.sha256'))) 'backup with hash file'
Start-Sleep -Milliseconds 5
Write-LnwAtomicText $ini "a=2`r`n"
Assert-True (([IO.File]::ReadAllText($ini)) -eq "a=2`r`n") 'atomic write replaces file'
Assert-True (@(Get-ChildItem -LiteralPath $tmp -Filter '*.tmp-*').Count -eq 0) 'no temp file left'
$rs = Restore-LnwIni $ini
Assert-True ($rs.Ok -and ([IO.File]::ReadAllText($ini)) -eq "a=1`r`n") 'restore newest backup'
# corrupt a backup -> refuse
$b2 = Backup-LnwIni $ini 20 'test2'
[IO.File]::WriteAllText($b2, 'tampered')
$rs2 = Restore-LnwIni $ini (Split-Path -Leaf $b2)
Assert-True (-not $rs2.Ok -and $rs2.Why -eq 'backup hash mismatch') 'tampered backup refused'
for ($n = 0; $n -lt 25; $n++) { Start-Sleep -Milliseconds 2; [void](Backup-LnwIni $ini 20 'keep') }
Assert-True (@(Get-LnwIniBackups).Count -le 20) 'backup retention keeps 20'

# ---- audit redaction
$red = Protect-LnwLogText 'token=abc123 password: xyz'
Assert-True ($red -notmatch 'abc123' -and $red -notmatch 'xyz') 'audit log redacts secrets'
Write-LnwPerfAudit 'test' 'write' 'token=abc123'
Assert-True (([IO.File]::ReadAllText((Join-Path $tmp 'logs\perf-audit.log'))) -notmatch 'abc123') 'audit file has no secret'

# ---- crash guard
[void](Reset-LnwCrashGuard)
$g1 = Start-LnwCrashGuardLaunch $true
Assert-True (-not $g1.SafeMode) 'first launch not safe mode'
[void](Complete-LnwCrashGuardLaunch $true $true 30)
$g2 = Start-LnwCrashGuardLaunch $true
Assert-True (-not $g2.SafeMode) 'one early crash does not enter safe mode'
[void](Complete-LnwCrashGuardLaunch $true $true 40)
$g3 = Start-LnwCrashGuardLaunch $true
Assert-True ($g3.SafeMode -and $g3.Entered) 'two early crashes in a row enter safe mode'
[void](Complete-LnwCrashGuardLaunch $true $false 900)
$g4 = Start-LnwCrashGuardLaunch $true
Assert-True ($g4.SafeMode) 'safe mode stays until reset'
[void](Reset-LnwCrashGuard)
# pending launch (launcher stopped) counts as crash
[void](Start-LnwCrashGuardLaunch $true)
[void](Start-LnwCrashGuardLaunch $true)
$g5 = Start-LnwCrashGuardLaunch $true
Assert-True ($g5.SafeMode) 'two unfinished launches enter safe mode'
[void](Reset-LnwCrashGuard)
[void](Start-LnwCrashGuardLaunch $true)
[void](Complete-LnwCrashGuardLaunch $true $true 1000)
$g6 = Read-LnwCrashGuard
Assert-True ([int]$g6['consecutive'] -eq 0) 'late crash (after 5 min) does not count'
$g7 = Start-LnwCrashGuardLaunch $false
Assert-True (-not $g7.SafeMode) 'crash_guard=off never enters safe mode'

# ---- SHA-256 cache
$blob = Join-Path $tmp 'blob.bin'
[IO.File]::WriteAllBytes($blob, [byte[]](1..200))
$script:LnwShaDiskEnabled = $true
$h1 = Get-LnwSha256Cached $blob
[void](Save-LnwShaCache)
$script:LnwShaDiskCache = $null
$before = $script:LnwShaStats.hit
$h2 = Get-LnwSha256Cached $blob
Assert-True ($h1 -eq $h2 -and $script:LnwShaStats.hit -eq ($before + 1)) 'sha cache hit after reload from disk'
Assert-True ($h1 -eq (Get-FileHash -LiteralPath $blob -Algorithm SHA256).Hash.ToLowerInvariant()) 'sha cache value equals Get-FileHash'
[IO.File]::WriteAllBytes($blob, [byte[]](1..201))
$h3 = Get-LnwSha256Cached $blob
Assert-True ($h3 -ne $h1 -and $h3 -eq (Get-FileHash -LiteralPath $blob -Algorithm SHA256).Hash.ToLowerInvariant()) 'changed size recomputes hash'
$script:LnwShaDiskEnabled = $false
$m0 = $script:LnwShaStats.hit
[void](Get-LnwSha256Cached $blob)
Assert-True ($script:LnwShaStats.hit -eq $m0) 'sha_cache_enabled=off does not use cache'
$script:LnwShaDiskEnabled = $true

# ---- frame statistics
$ms = [double[]](@(1..1000) | ForEach-Object { 10.0 })
$st = Measure-LnwFrameTimes $ms 'flat'
Assert-True ([math]::Abs($st.avg_fps - 100) -lt 0.01 -and [math]::Abs($st.low_1pct_fps - 100) -lt 0.01 -and [math]::Abs($st.p99_ms - 10) -lt 0.001) 'flat 10 ms frames = 100 FPS'
$ms2 = [double[]](@(1..980 | ForEach-Object { 10.0 }) + @(1..20 | ForEach-Object { 50.0 }))
$st2 = Measure-LnwFrameTimes $ms2 'spike'
Assert-True ([math]::Abs($st2.low_1pct_fps - 20) -lt 0.01) '1% low = 1000 / mean of slowest 1% (50 ms)'
Assert-True ([math]::Abs($st2.p95_ms - 10) -lt 0.001 -and [math]::Abs($st2.p99_ms - 50) -lt 0.001) 'p95 / p99 nearest-rank'
$csv = Join-Path $tmp 'pm.csv'
$lines = @('Application,MsBetweenPresents,TimeInSeconds')
for ($n = 0; $n -lt 120; $n++) { $lines += ('game.exe,16.6667,{0}' -f ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:F4}', 0.5 + $n * 0.0166667))) }
[IO.File]::WriteAllLines($csv, $lines)
$read = @(Read-LnwFrameTimesCsv $csv)
Assert-True ($read.Count -eq 120) 'PresentMon CSV read'
$st3 = Measure-LnwFrameTimes ([double[]]$read) 'pm'
Assert-True ([math]::Abs($st3.avg_fps - 60) -lt 0.1) 'PresentMon CSV avg ~60 FPS'
Assert-True ([math]::Abs((Get-LnwFirstFrameSeconds $csv) - 0.5) -lt 0.0001) 'first frame seconds from TimeInSeconds'
Write-LnwLaunchTiming @{ time = 'x'; label = 'A'; perf_ab = 'off' }
Assert-True (Test-Path -LiteralPath (Join-Path $tmp 'logs\perf-baseline\launch-timing.csv')) 'launch timing csv written'

# ---- pending state + rollback bookkeeping (no registry on this OS: state only)
Save-LnwPendingChanges @(@{ kind_of_change = 'power'; path = 'powercfg'; name = 'active'; existed = $true; old = 'x'; new = 'y'; restore_when = 'game-exit' })
Assert-True (@(Get-LnwPendingChanges).Count -eq 1) 'pending state saved'
Clear-LnwPerfState
Assert-True (@(Get-LnwPendingChanges).Count -eq 0) 'pending state cleared'

# ---- native topology compiles (Linux: type compiles; calls only on Windows)
$compiled = $true
try { Initialize-LnwPerfNative } catch { $compiled = $false; Write-Host $_.Exception.Message }
Assert-True $compiled 'native helper compiles'
if ($compiled -and $IsWindows) {
    $pm = [LnwPerfNative]::PerformanceCoreMask()
    $l3 = [LnwPerfNative]::LargestL3Mask()
    Write-Host ("INFO P-core mask 0x{0:X}, largest L3 mask 0x{1:X}" -f $pm, $l3)
}
Assert-True ((Get-LnwAffinityMask 'off' $null) -eq 0) 'affinity off = no mask'

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
