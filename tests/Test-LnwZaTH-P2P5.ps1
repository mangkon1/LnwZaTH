<#
  Logic tests for P1 follow-ups and P2/P5/P3 tooling:
  budget model, hardware detect, export/import settings, community presets, diagnostics redaction,
  safe mode recovery, game-version guard, read-only game scan, low-spec pack tooling.
  Uses a temporary launcher root; never touches the real LnwZaTH.ini or the game folder.
    powershell -NoProfile -File tests\Test-LnwZaTH-P2P5.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-p2p5-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp | Out-Null
New-Item -ItemType Directory -Path (Join-Path $tmp 'docs\perf') -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $repo 'docs\perf\budget_model.json') -Destination (Join-Path $tmp 'docs\perf\budget_model.json') -Force -ErrorAction SilentlyContinue
Copy-Item -LiteralPath (Join-Path $repo 'docs\perf\community_gpu_presets.json') -Destination (Join-Path $tmp 'docs\perf\community_gpu_presets.json') -Force -ErrorAction SilentlyContinue
$script:LnwPerfRoot = $tmp
. (Join-Path $repo 'LnwZaTH-Safety.ps1')
. (Join-Path $repo 'LnwZaTH-Perf.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Apply.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Detect.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Budget.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Game.ps1')
. (Join-Path $repo 'LnwZaTH-Benchmark.ps1')
$script:LnwPerfRoot = $tmp

$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}
function New-Cfg([hashtable]$extra) {
    $c = [ordered]@{ preset = 'rtx4070-12-balanced'; resolution = '1080p'; max_fps = '60'; frame_generation = 'off'; cpu_assist = 'off'; experience = 'balanced'; perf_profile = 'auto'; perf_ab = 'on'; affinity_mode = 'off'; power_throttling = 'unchanged'; dgpu_preference = 'unchanged'; swap_effect_upgrade = 'off'; resizable_bar_check = 'on'; nvidia_profile = 'checklist'; power_plan_mode = 'unchanged'; game_dvr = 'unchanged'; hags_preference = 'unchanged'; sha_cache_enabled = 'on'; launch_log = 'normal'; frame_pacing_owner = 'auto'; fps_cap = '0'; crash_guard = 'on'; perf_safe_mode = 'auto'; resolution_scale = 'auto'; texture_tier = 'auto'; shadow_tier = 'auto'; ray_tracing = 'auto'; crowd_density = 'auto'; streaming_budget_mb = 'auto'; pause_fps_cap = '0'; game_dir = $tmp; game_build = '' }
    foreach ($k in $extra.Keys) { $c[$k] = $extra[$k] }
    return $c
}
$gpuN = @{ Name = 'NVIDIA GeForce RTX 4070'; Vendor = 'nvidia'; Arch = 'ada'; IsNvidia = $true; IsAmd = $false; VramGB = 12; RefreshHz = 60; Driver = '32.0.15.0000' }
$cpu6 = @{ Name = 'Intel(R) Core(TM) i5-9400F CPU @ 2.90GHz'; Vendor = 'GenuineIntel'; Cores = 6; Threads = 6; PCores = 0; ECores = 0; RamGB = 32 }
$gpuSmall = @{ Name = 'Small GPU'; Vendor = 'amd'; Arch = 'rdna2'; IsNvidia = $false; IsAmd = $true; VramGB = 4; RefreshHz = 60; Driver = '1' }
$cpuWeak = @{ Name = 'Weak CPU'; Vendor = 'GenuineIntel'; Cores = 2; Threads = 2; PCores = 0; ECores = 0; RamGB = 8 }

# ---- hardware fingerprint
$fp1 = Get-LnwHardwareFingerprint $gpuN $cpu6
$fp2 = Get-LnwHardwareFingerprint $gpuN $cpu6
Assert-True ($fp1.fingerprint -and $fp1.fingerprint.Length -eq 16) ('fingerprint is a 16 hex id: ' + $fp1.fingerprint)
Assert-True ($fp1.fingerprint -eq $fp2.fingerprint) 'fingerprint is stable'
$fp3 = Get-LnwHardwareFingerprint $gpuSmall $cpuWeak
Assert-True ($fp1.fingerprint -ne $fp3.fingerprint) 'different hardware gives a different fingerprint'

# ---- minimum requirements
$mrPass = Test-LnwMinRequirements $gpuN $cpu6 (New-Cfg @{})
Assert-True ($mrPass.Overall -eq 'pass') ('strong PC passes minimum requirements (' + $mrPass.Overall + ')')
$mrBelow = Test-LnwMinRequirements $gpuSmall $cpuWeak (New-Cfg @{})
Assert-True ($mrBelow.Overall -eq 'below' -and $mrBelow.Below -ge 3) ('weak PC is below on CPU/RAM/VRAM (' + $mrBelow.Below + ')')
Assert-True (@($mrBelow.Rows | Where-Object { $_.Item -eq 'VRAM' -and $_.State -eq 'below' }).Count -eq 1) 'VRAM 4 GB is reported below'

# ---- game version + guard
$fakeGame = Join-Path $tmp 'fakegame'
New-Item -ItemType Directory -Path (Join-Path $fakeGame 'data') -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $fakeGame 'game_scarlett_master.exe'), 'not a real exe')
[IO.File]::WriteAllBytes((Join-Path $fakeGame 'data\data.rpf'), [byte[]](1..64))
$cfgG = New-Cfg @{ game_dir = $fakeGame }
$gv = Get-LnwGameVersion $cfgG
Assert-True ($gv.Build.Length -gt 0) ('game build is derived from the exe: ' + $gv.Build + ' (' + $gv.Source + ')')
$gd1 = Test-LnwGameVersionGuard $cfgG $gv.Build
Assert-True ($gd1.Ok) 'game-version guard passes for the matching build'
$gd2 = Test-LnwGameVersionGuard $cfgG 'some-other-build'
Assert-True (-not $gd2.Ok -and $gd2.Reason -like 'game build changed*') 'game-version guard blocks a different build'
$gd3 = Test-LnwGameVersionGuard $cfgG ''
Assert-True ($gd3.Ok) 'empty expected build is not enforced'

# ---- budget model
$model = Get-LnwBudgetModel
Assert-True ($model.version -eq 1 -and $model.base.vram_mb -eq 5600) 'budget_model.json is loaded'
$beOk = Get-LnwBudgetEstimate (New-Cfg @{}) $gpuN $cpu6
Assert-True ($beOk.Status -eq 'ok') ('12 GB card is ok (' + $beOk.Status + ' ' + $beOk.WorstPct + '%)')
Assert-True ($beOk.VramLoMB -lt $beOk.VramEstMB -and $beOk.VramEstMB -lt $beOk.VramHiMB) 'VRAM has a +/- range'
Assert-True ($beOk.VramCapMB -gt 0 -and $beOk.RamCapMB -gt 0 -and $beOk.CpuCap -gt 0) 'caps for VRAM/RAM/CPU are positive'
Assert-True ($beOk.VramCapMB -eq 8970 -and $beOk.RamCapMB -eq 30208 -and [double]$beOk.CpuCap -eq 80) ('caps follow this PC capacity (12 GB VRAM / 32 GB RAM / 80 CPU points): ' + $beOk.VramCapMB + ' / ' + $beOk.RamCapMB + ' / ' + $beOk.CpuCap)
Assert-True ($beOk.VramText -match 'GB' -and $beOk.VramText -match '%') ('VRAM text has GB and percent: ' + $beOk.VramText)
Assert-True (@($beOk.Recommendations).Count -ge 1) 'always at least one advice line'
$beOver = Get-LnwBudgetEstimate (New-Cfg @{ texture_tier = 'high'; ray_tracing = 'on'; resolution_scale = '100' }) $gpuSmall $cpu6
Assert-True ($beOver.Status -in @('low', 'over')) ('4 GB card with high settings is low/over (' + $beOver.Status + ' ' + $beOver.WorstPct + '%)')
Assert-True ((@($beOver.Recommendations) -join ' ') -match 'VRAM|ray tracing|texture') 'over-budget advice mentions VRAM, ray tracing or texture'
$beOverride = Get-LnwBudgetEstimate (New-Cfg @{ fps_cap = '60' }) $gpuN $cpu6 @{ fps_cap = '30' }
$beBase = Get-LnwBudgetEstimate (New-Cfg @{ fps_cap = '60' }) $gpuN $cpu6
Assert-True ($beOverride.CpuEst -lt $beBase.CpuEst) 'override of fps_cap changes the estimate instantly (no save)'
$beLow = Get-LnwBudgetEstimate (New-Cfg @{ perf_profile = 'low' }) $gpuN $cpu6
$beHigh = Get-LnwBudgetEstimate (New-Cfg @{ perf_profile = 'high' }) $gpuN $cpu6
Assert-True ($beLow.ProfileText -ne $beHigh.ProfileText) 'perf_profile changes the budget target text'
$rlines = Format-LnwBudgetReport $beOk
Assert-True (@($rlines | Where-Object { $_ -match 'status:' }).Count -eq 1) 'budget report has a status line'
Assert-True ($beOk.FactorsText -match 'preset=' -and $beOk.FactorsText -match 'fps=') 'estimate lists its factors'
Assert-True ($beOk.FactorsText -match 'experience=') 'estimate lists the experience'
$beProtM = Get-LnwBudgetEstimate (New-Cfg @{ protagonist = 'mandy' }) $gpuN $cpu6
Assert-True ($beProtM.FactorsText -match 'protagonist=mandy \(Mandy uses the mandy-love mod; Lucia = default/no mod\)') ('budget factors show the protagonist pick: ' + $beProtM.FactorsText)
$beProtDef = Get-LnwBudgetEstimate (New-Cfg @{ protagonist = 'bogus' }) $gpuN $cpu6
Assert-True ($beProtDef.FactorsText -match 'protagonist=lucia') 'invalid protagonist falls back to lucia in the estimate'
Assert-True (@($beOk.Deltas).Count -ge 1 -and $beOk.DeltasText.Length -gt 0) ('estimate has per-factor deltas: ' + $beOk.DeltasText)
Assert-True ($beOk.DeltasText -match 'scale 67%' -and $beOk.DeltasText -match 'VRAM') 'deltas show the render-scale VRAM effect'
$beTexLowD = Get-LnwBudgetEstimate (New-Cfg @{ texture_tier = 'low' }) $gpuN $cpu6
Assert-True ($beTexLowD.DeltasText -match 'texture low: -[\d.]+ (MB|GB) VRAM') ('texture low delta shows negative VRAM: ' + $beTexLowD.DeltasText)
$beCap30D = Get-LnwBudgetEstimate (New-Cfg @{ fps_cap = '30' }) $gpuN $cpu6
Assert-True ($beCap30D.DeltasText -match 'fps 30: -8 CPU') ('fps 30 delta shows -8 CPU: ' + $beCap30D.DeltasText)
$beAssistD = Get-LnwBudgetEstimate (New-Cfg @{ cpu_assist = 'on' }) $gpuN $cpu6
Assert-True ($beAssistD.DeltasText -match 'cpu_assist on: .*-150 MB VRAM.*-300 MB RAM.*-10 CPU') ('cpu_assist delta shows its savings: ' + $beAssistD.DeltasText)

# ---- recalculation on every setting change (toggles, slider, preset, resolution, experience)
$beBase2 = Get-LnwBudgetEstimate (New-Cfg @{}) $gpuN $cpu6
$beAssist = Get-LnwBudgetEstimate (New-Cfg @{ cpu_assist = 'on' }) $gpuN $cpu6
Assert-True ($beAssist.CpuEst -lt $beBase2.CpuEst -and $beAssist.CpuAssistActive) ('cpu_assist on lowers CPU estimate (' + $beBase2.CpuEst + ' -> ' + $beAssist.CpuEst + ')')
Assert-True ($beAssist.FactorsText -match 'cpu_assist=on') 'cpu_assist shows in the factors'
$beCap30 = Get-LnwBudgetEstimate (New-Cfg @{ fps_cap = '30' }) $gpuN $cpu6
$beCap120 = Get-LnwBudgetEstimate (New-Cfg @{ fps_cap = '120' }) $gpuN $cpu6
Assert-True ($beCap30.CpuEst -lt $beCap120.CpuEst -and $beCap30.FpsApplied -eq 30 -and $beCap120.FpsApplied -eq 120) ('fps_cap slider changes CPU estimate (' + $beCap30.CpuEst + ' vs ' + $beCap120.CpuEst + ')')
$bePresetQ = Get-LnwBudgetEstimate (New-Cfg @{ preset = 'rtx4070-12-quality' }) $gpuN $cpu6
$bePresetP = Get-LnwBudgetEstimate (New-Cfg @{ preset = 'rtx4070-12-performance' }) $gpuN $cpu6
Assert-True ($bePresetQ.VramEstMB -gt $bePresetP.VramEstMB) ('preset/experience change moves the VRAM estimate (' + $bePresetQ.VramEstMB + ' vs ' + $bePresetP.VramEstMB + ')')
$be1080 = Get-LnwBudgetEstimate (New-Cfg @{ resolution = '1080p' }) $gpuN $cpu6
$be4k = Get-LnwBudgetEstimate (New-Cfg @{ resolution = '4k' }) $gpuN $cpu6
Assert-True ($be4k.VramEstMB -gt $be1080.VramEstMB) ('4k adds VRAM over 1080p (' + $be1080.VramEstMB + ' -> ' + $be4k.VramEstMB + ')')
$beTexHigh = Get-LnwBudgetEstimate (New-Cfg @{ texture_tier = 'high' }) $gpuN $cpu6
$beTexLow = Get-LnwBudgetEstimate (New-Cfg @{ texture_tier = 'low' }) $gpuN $cpu6
Assert-True ($beTexLow.VramEstMB -lt $beTexHigh.VramEstMB) 'texture_tier low lowers VRAM estimate'
$beRtOn = Get-LnwBudgetEstimate (New-Cfg @{ ray_tracing = 'on' }) $gpuN $cpu6
Assert-True ($beRtOn.VramEstMB -gt $beTexHigh.VramEstMB -and $beRtOn.CpuEst -gt $beTexHigh.CpuEst) 'ray_tracing on raises VRAM and CPU estimates'
$beCrowdLow = Get-LnwBudgetEstimate (New-Cfg @{ crowd_density = 'low' }) $gpuN $cpu6
Assert-True ($beCrowdLow.RamEstMB -lt $beTexHigh.RamEstMB) 'crowd_density low lowers RAM estimate'
$beShadowLow = Get-LnwBudgetEstimate (New-Cfg @{ shadow_tier = 'low' }) $gpuN $cpu6
Assert-True ($beShadowLow.VramEstMB -lt $beTexHigh.VramEstMB) 'shadow_tier low lowers VRAM estimate'
$beFg = Get-LnwBudgetEstimate (New-Cfg @{ frame_generation = '2x' }) $gpuN $cpu6
Assert-True ($beFg.VramEstMB -gt $beTexHigh.VramEstMB) 'frame generation adds VRAM estimate'
# Pro Mode toggles
$beAff = Get-LnwBudgetEstimate (New-Cfg @{ affinity_mode = 'pcore_main' }) $gpuN $cpu6
$beAffOff = Get-LnwBudgetEstimate (New-Cfg @{ affinity_mode = 'pcore_main'; perf_ab = 'off' }) $gpuN $cpu6
Assert-True ($beAff.CpuEst -lt $beTexHigh.CpuEst) 'affinity tweak lowers CPU estimate'
Assert-True ($beAffOff.CpuEst -eq $beTexHigh.CpuEst -and $beAffOff.FactorsText -match 'perf_ab=off') 'perf_ab=off ignores the tweaks in the estimate'
$bePt = Get-LnwBudgetEstimate (New-Cfg @{ power_throttling = 'off' }) $gpuN $cpu6
Assert-True ($bePt.CpuEst -lt $beTexHigh.CpuEst -and $bePt.FactorsText -match 'power_throttling=off') 'power_throttling=off lowers CPU estimate'
$bePp = Get-LnwBudgetEstimate (New-Cfg @{ power_plan_mode = 'high_performance' }) $gpuN $cpu6
Assert-True ($bePp.CpuEst -lt $beTexHigh.CpuEst -and $bePp.FactorsText -match 'power_plan') 'power_plan_mode=high_performance lowers CPU estimate'
$beDvr = Get-LnwBudgetEstimate (New-Cfg @{ game_dvr = 'off' }) $gpuN $cpu6
Assert-True ($beDvr.CpuEst -lt $beTexHigh.CpuEst -and $beDvr.FactorsText -match 'game_dvr=off') 'game_dvr=off lowers CPU estimate'
$beDgpu = Get-LnwBudgetEstimate (New-Cfg @{ dgpu_preference = 'force' }) $gpuN $cpu6
Assert-True ($beDgpu.VramEstMB -lt $beTexHigh.VramEstMB -and $beDgpu.FactorsText -match 'dgpu=force') 'dgpu_preference=force lowers the VRAM estimate'
$beFp = Get-LnwBudgetEstimate (New-Cfg @{ frame_pacing_owner = 'cap'; fps_cap = '60' }) $gpuN $cpu6
Assert-True ($beFp.FactorsText -match 'fps=60') 'frame_pacing_owner + fps_cap reflected in factors'
# status thresholds: 8 GB card with ray tracing -> ใกล้เต็ม or เกิน with matching Thai label
$gpu8 = @{ Name = '8 GB card'; Vendor = 'nvidia'; IsNvidia = $true; IsAmd = $false; VramGB = 8; RefreshHz = 60; Arch = 'ada' }
$be8 = Get-LnwBudgetEstimate (New-Cfg @{ ray_tracing = 'on' }) $gpu8 $cpu6
Assert-True ($be8.Status -in @('low', 'over')) '8 GB card with RT is low/over'
if ($be8.Status -eq 'low') { Assert-True ($be8.StatusText -eq 'ใกล้เต็ม') 'low status is labelled ใกล้เต็ม' }
if ($be8.Status -eq 'over') { Assert-True ($be8.StatusText -eq 'เกิน') 'over status is labelled เกิน' }

# ---- calibration
$calCsv = Join-Path $tmp 'frames-summary.csv'
[IO.File]::WriteAllLines($calCsv, @('label,frames,avg_fps,low_1pct_fps,p95_ms,p99_ms,first_frame_s,source', 'run1,1000,28.5,18.2,40,55,0.5,x'))
$cal = Set-LnwBudgetCalibration $calCsv (New-Cfg @{}) $gpuN $cpu6
Assert-True ($cal.Ok) ('calibration saved: ' + $cal.Summary)
$calRec = Get-LnwBudgetCalibration $gpuN $cpu6
Assert-True ($calRec -and [double]$calRec.cpu_scale -eq 1.15) 'calibration record is matched by hardware fingerprint'
$beCal = Get-LnwBudgetEstimate (New-Cfg @{}) $gpuN $cpu6
Assert-True ($beCal.Calibrated) 'estimate reports calibrated'
$calBad = Set-LnwBudgetCalibration (Join-Path $tmp 'missing.csv') (New-Cfg @{}) $gpuN $cpu6
Assert-True (-not $calBad.Ok) 'calibration rejects a missing or unreadable source'

# ---- export / import settings
$settingsFile = Join-Path $tmp 'export.json'
$xp = Export-LnwSettings (New-Cfg @{ resolution = '1440p'; fps_cap = '90'; protagonist = 'mandy' }) $settingsFile
Assert-True ((Test-Path -LiteralPath $settingsFile) -and $xp.Sha256.Length -eq 64) 'settings export written with sha256'
$raw = [IO.File]::ReadAllText($settingsFile)
Assert-True (($raw -notmatch 'game_dir') -and ($raw -notmatch [regex]::Escape($tmp))) 'export has no game path or user path'
Assert-True ($raw -match '"protagonist"\s*:\s*"mandy"') 'export includes protagonist'
$cfgImp = New-Cfg @{ resolution = '1080p'; fps_cap = '0'; protagonist = 'lucia' }
$iniTmp = Join-Path $tmp 'LnwZaTH.ini'
[IO.File]::WriteAllText($iniTmp, "resolution=1080p`r`n")
$imp = Import-LnwSettings $cfgImp $settingsFile $iniTmp
Assert-True ($imp.Ok -and $imp.Changed -ge 2 -and $cfgImp['resolution'] -eq '1440p' -and $cfgImp['fps_cap'] -eq '90' -and $cfgImp['protagonist'] -eq 'mandy') 'import applies the exported settings (including protagonist) and reports the diff'
Assert-True (@($imp.Diff).Count -ge 2 -and $imp.Backup) 'import returns diff lines and a backup'
# tampered value -> sha mismatch
$doc = [IO.File]::ReadAllText($settingsFile) | ConvertFrom-Json
$doc.settings.resolution = '4k'
[IO.File]::WriteAllText($settingsFile, ($doc | ConvertTo-Json -Depth 5))
$impBad = Import-LnwSettings $cfgImp $settingsFile $iniTmp
Assert-True (-not $impBad.Ok -and $impBad.Why -eq 'sha256 mismatch') 'tampered export is rejected'
# disallowed key
$doc2 = [ordered]@{ schema_version = 1; settings = [ordered]@{ game_dir = 'C:\evil' }; sha256 = '' }
[IO.File]::WriteAllText($settingsFile, ($doc2 | ConvertTo-Json -Depth 5))
$impBad2 = Import-LnwSettings $cfgImp $settingsFile $iniTmp
Assert-True (-not $impBad2.Ok -and $impBad2.Why -like 'key not allowed*') 'disallowed key is rejected'
# bad protagonist value
$docP = [ordered]@{ schema_version = 1; settings = [ordered]@{ protagonist = 'zelda' }; sha256 = '' }
$docP.sha256 = Get-LnwSettingsCanonicalHash $docP.settings
[IO.File]::WriteAllText($settingsFile, ($docP | ConvertTo-Json -Depth 5))
$impBadP = Import-LnwSettings $cfgImp $settingsFile $iniTmp
Assert-True (-not $impBadP.Ok -and $impBadP.Why -match 'invalid protagonist') ('invalid protagonist import is rejected (' + $impBadP.Why + ')')

# ---- community presets
$cl = @(Get-LnwCommunityPresetList $gpuN)
Assert-True ($cl.Count -ge 2 -and (@($cl | Where-Object { $_.id -eq 'nvidia12-balanced' }).Count -eq 1)) ('community list matches the GPU (' + $cl.Count + ' entries)')
$clAmd = @(Get-LnwCommunityPresetList $gpuSmall)
Assert-True (@($clAmd | Where-Object { $_.id -eq 'amd16-balanced' }).Count -eq 0) 'community list does not offer 16 GB AMD presets to a 4 GB card'
$cfgC = New-Cfg @{ preset = 'auto' }
$ap = Apply-LnwCommunityPreset $cfgC 'nvidia12-performance' $gpuN $iniTmp
Assert-True ($ap.Ok -and $cfgC['preset'] -eq 'rtx4070-12-performance' -and $ap.Old -eq 'auto') 'community preset applies after hash check'
$apBad = Apply-LnwCommunityPreset $cfgC 'missing-id' $gpuN $iniTmp
Assert-True (-not $apBad.Ok) 'unknown community preset is rejected'
# tamper the hash in the temp copy
$cj = [IO.File]::ReadAllText((Join-Path $tmp 'docs\perf\community_gpu_presets.json')) | ConvertFrom-Json
foreach ($p in $cj.presets) { if ($p.id -eq 'nvidia12-balanced') { $p.sha256 = ('0' * 64) } }
[IO.File]::WriteAllText((Join-Path $tmp 'docs\perf\community_gpu_presets.json'), ($cj | ConvertTo-Json -Depth 6))
$apTamper = Apply-LnwCommunityPreset $cfgC 'nvidia12-balanced' $gpuN $iniTmp
Assert-True (-not $apTamper.Ok -and $apTamper.Why -eq 'preset sha256 mismatch') 'tampered community preset is rejected'

# ---- diagnostics export (redaction)
[IO.File]::WriteAllText((Join-Path $tmp 'logs\perf-audit.log'), 'token=SECRET123 password=hunter2 ok-line', (New-Object System.Text.UTF8Encoding($false)))
$diagPath = Join-Path $tmp 'diag.txt'
$dg = Export-LnwDiagnostics $diagPath (New-Cfg @{ affinity_mode = 'pcore_main' }) $gpuN $cpu6
$dtext = [IO.File]::ReadAllText($diagPath)
Assert-True ($dg.Path -eq $diagPath -and (Test-Path -LiteralPath $diagPath)) 'diagnostics file written'
Assert-True (($dtext -notmatch 'SECRET123') -and ($dtext -notmatch 'hunter2')) 'diagnostics redacts secrets'
Assert-True ($dtext -match 'hardware fingerprint' -and $dtext -match 'affinity_mode=pcore_main') 'diagnostics contains fingerprint and perf settings'

# ---- perf checklist lines
$pr = (Resolve-LnwPerfConfig (New-Cfg @{}) @()).Perf
$ck = @(Get-LnwPerfChecklistLines $pr $gpuN)
Assert-True ($ck.Count -ge 2 -and (@($ck | Where-Object { $_.Key -eq 'hags' }).Count -eq 1) -and (@($ck | Where-Object { $_.Key -eq 'nvidia' }).Count -eq 1)) ('checklist lines include HAGS and NVIDIA (' + $ck.Count + ')')
Assert-True ((@($ck | Where-Object { $_.Key -eq 'rebar' }).Count -eq 1)) 'checklist lines include Resizable BAR'

# ---- reset perf keys
$cfgR = New-Cfg @{ affinity_mode = 'pcore_main'; fps_cap = '90'; perf_profile = 'low' }
$changed = @(Reset-LnwPerfKeys $cfgR)
Assert-True ($cfgR['affinity_mode'] -eq 'off' -and $cfgR['fps_cap'] -eq '0' -and $cfgR['perf_profile'] -eq 'auto' -and $changed.Count -eq 3) ('Reset-LnwPerfKeys returns every changed key to its default (' + $changed.Count + ')')

# ---- safe mode recovery
$iniS = Join-Path $tmp 'LnwZaTH.ini'
[IO.File]::WriteAllText($iniS, "affinity_mode=off`r`n")
$bkS = Backup-LnwIni $iniS 20 'test'
Start-Sleep -Milliseconds 30
[IO.File]::WriteAllText($iniS, "affinity_mode=pcore_main`r`n")
Write-LnwCrashGuard @{ consecutive = 2; pending = $false; pending_started = ''; safe_mode = $true; reason = '2 crashes in a row'; last = 'crash after 10 s' }
$smr = Invoke-LnwSafeModeRecovery $iniS (Read-LnwCrashGuard)
Assert-True ($smr.IniRestored -and (([IO.File]::ReadAllText($iniS)) -match 'affinity_mode=off')) 'safe mode restores the newest ini backup'
Assert-True ($smr.LogFile -and (Test-Path -LiteralPath $smr.LogFile)) 'safe mode writes a readable log'
$smLog = [IO.File]::ReadAllText($smr.LogFile)
Assert-True ($smLog -match '2 crashes in a row' -and $smLog -match 'Saves and game files are never touched') 'safe mode log holds the reason and the safety note'

# ---- read-only game archive scan
New-Item -ItemType Directory -Path (Join-Path $fakeGame 'data') -Force | Out-Null
[IO.File]::WriteAllBytes((Join-Path $fakeGame 'data\data.rpf'), [byte[]](1..64))
$beforeHash = (Get-FileHash -LiteralPath (Join-Path $fakeGame 'data\data.rpf') -Algorithm SHA256).Hash
$scan = Invoke-LnwGameArchiveScan $fakeGame $gpuN
Assert-True ($scan.Ok -and $scan.Archives -ge 1) ('game scan finds archives: ' + $scan.Archives)
Assert-True (Test-Path -LiteralPath $scan.Path) 'scan report written'
$sr = [IO.File]::ReadAllText($scan.Path) | ConvertFrom-Json
Assert-True ($sr.read_only -eq $true -and $sr.game_build -and (@($sr.archives).Count -ge 1)) 'scan report is read-only and carries the game build'
Assert-True ((Get-FileHash -LiteralPath (Join-Path $fakeGame 'data\data.rpf') -Algorithm SHA256).Hash -eq $beforeHash) 'scan did not change the game file'
$scanBad = Invoke-LnwGameArchiveScan (Join-Path $tmp 'no-such-game') $gpuN
Assert-True (-not $scanBad.Ok) 'scan of a missing folder fails cleanly'

# ---- low-spec pack tooling
$packSrc = Join-Path $tmp 'packsrc'
New-Item -ItemType Directory -Path $packSrc -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $packSrc 'a.cfg'), 'value=1')
$packOut = Join-Path $tmp 'packout'
& (Join-Path $repo 'tools\perf\New-LnwLowSpecPack.ps1') -Id testpack -Kind config -Version 1.0.0 -GameBuild 'b1' -SourceDir $packSrc -OutDir $packOut -Description 'unit test pack' | Out-Null
$packMan = [IO.File]::ReadAllText((Join-Path $packOut 'manifest.json')) | ConvertFrom-Json
Assert-True ($packMan.schema -eq 'lnwzath-lowspec-pack-1' -and @($packMan.files).Count -eq 1 -and $packMan.files[0].sha256.Length -eq 64) 'pack manifest has schema, file list and sha256'
$packGame = Join-Path $tmp 'packgame'
New-Item -ItemType Directory -Path $packGame -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $packGame 'a.cfg'), 'original')
$packBackup = Join-Path $tmp 'packbackups'
& (Join-Path $repo 'tools\perf\Install-LnwLowSpecPack.ps1') -PackDir $packOut -GameDir $packGame -BackupRoot $packBackup -WhatIf | Out-Null
Assert-True (([IO.File]::ReadAllText((Join-Path $packGame 'a.cfg'))) -eq 'original') '-WhatIf does not write the pack'
& (Join-Path $repo 'tools\perf\Install-LnwLowSpecPack.ps1') -PackDir $packOut -GameDir $packGame -BackupRoot $packBackup | Out-Null
Assert-True (([IO.File]::ReadAllText((Join-Path $packGame 'a.cfg'))) -eq 'value=1') 'pack install copies the file'
& (Join-Path $repo 'tools\perf\Install-LnwLowSpecPack.ps1') -PackDir $packOut -GameDir $packGame -BackupRoot $packBackup -Uninstall | Out-Null
Assert-True (([IO.File]::ReadAllText((Join-Path $packGame 'a.cfg'))) -eq 'original') 'pack uninstall restores the backup'
[IO.File]::WriteAllText((Join-Path $packOut 'a.cfg'), 'tampered')
$threw = $false
try { & (Join-Path $repo 'tools\perf\Install-LnwLowSpecPack.ps1') -PackDir $packOut -GameDir $packGame -BackupRoot $packBackup | Out-Null } catch { $threw = $true }
Assert-True $threw 'tampered pack file is rejected by hash check'

# ---- game-version guard + overlay manifest tool
$ovSrc = Join-Path $tmp 'ovsrc'
New-Item -ItemType Directory -Path $ovSrc -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $ovSrc 'overlay.cfg'), 'x=1')
$ovOut = Join-Path $tmp 'ovout'
& (Join-Path $repo 'tools\perf\New-LnwOverlay.ps1') -OverlayId test-overlay -SourceDir $ovSrc -GameDir $fakeGame -OutDir $ovOut -Description 'unit test' | Out-Null
$ovMan = [IO.File]::ReadAllText((Join-Path $ovOut 'overlay-manifest.json')) | ConvertFrom-Json
Assert-True ($ovMan.schema -eq 'lnwzath-overlay-1' -and $ovMan.enabled_by_default -eq $false -and @($ovMan.files).Count -eq 1) 'overlay manifest is off by default and has files'
Assert-True ($ovMan.game_build.Length -gt 0 -and $ovMan.dry_run_required -eq $true -and $ovMan.backup_required -eq $true) 'overlay manifest requires build match, dry-run and backup'

# ---- offline update package tool
$updSrc = Join-Path $tmp 'updsrc'
New-Item -ItemType Directory -Path $updSrc -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $updSrc 'LnwZaTH.ps1'), 'echo hi')
[IO.File]::WriteAllText((Join-Path $updSrc 'VERSION'), '1.2.0')
$updZip = Join-Path $tmp 'pkg.zip'
& (Join-Path $repo 'tools\perf\New-LnwUpdatePackage.ps1') -SourceDir $updSrc -OutFile $updZip | Out-Null
Assert-True ((Test-Path -LiteralPath $updZip) -and (Test-Path -LiteralPath ($updZip + '.sha256'))) 'update package + sha256 file written'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [System.IO.Compression.ZipFile]::OpenRead($updZip)
try { Assert-True (@($z.Entries | Where-Object { $_.FullName -like '*lnwzath-update-manifest.json' }).Count -eq 1) 'package contains the update manifest' } finally { $z.Dispose() }

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
