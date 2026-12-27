<#
  Tests for the "PS5-class fidelity at 30 FPS" experience (ps5_fidelity30):
  experience mapping, frame plan/pacing, effective upscaler step, per-machine variance, summary/cards,
  game settings written by the ps5-fidelity mode (checked against LnwZaTH.settings-catalog.txt),
  budget model recalc and UI/lang wiring. Runs the real function definitions extracted from
  LnwZaTH.ps1 (AST) with stubs for the launcher-only globals, so no launcher main runs.
    powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-LnwZaTH-Ps5Preset.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-ps5-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp | Out-Null
$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}

# ---- language module (T / exp.* strings) in Thai
. (Join-Path $repo 'lang\LnwZaTH-Lang.ps1')
[void](Set-LnwLanguage 'th')

# ---- extract the real top-level variables and functions from LnwZaTH.ps1
$src = Join-Path $repo 'LnwZaTH.ps1'
$errs = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$errs)
if ($errs.Count -gt 0) { throw ('LnwZaTH.ps1 parse errors: ' + $errs.Count) }
$wantVars = @('Presets', 'Experiences', 'ModeNames', 'ModeSettings', 'ManagedKeys', 'ScaleLadder', 'FrameRateSteps', 'BaseSteps', 'FrameGens', 'Resolutions')
foreach ($st in $ast.EndBlock.Statements) {
    if ($st -is [System.Management.Automation.Language.AssignmentStatementAst] -and $st.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
        $nm = $st.Left.VariablePath.UserPath
        if ($wantVars -contains $nm) { Invoke-Expression $st.Extent.Text }
    }
}
$wantFuncs = @('Get-Base', 'Get-SteadyBase', 'Get-FpsPlan', 'Resolve-Preset', 'Get-Upscaler', 'Get-ScaleCeiling', 'Get-EffectiveScale',
    'Test-WeakCpu', 'Get-CpuAssist', 'Get-AssistPlan', 'Get-AssistEnv', 'Resolve-PerfMode', 'Get-VramAdvice',
    'Get-RecommendedExperience', 'Get-ExperienceValues', 'Set-Experience', 'Get-ExperienceSummary', 'Get-ExperienceGroups', 'Get-ModeWrites')
$have = @{}
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
    if ($wantFuncs -contains $f.Name -and -not $have.ContainsKey($f.Name)) { $have[$f.Name] = $true; Invoke-Expression $f.Extent.Text }
}
foreach ($fn in $wantFuncs) { if (-not $have.ContainsKey($fn)) { throw ('function not found in LnwZaTH.ps1: ' + $fn) } }
# stubs for launcher-only globals
$Root = $repo
function Get-LastVerdict { return $null }
function Test-DlssDll { return $true }
function Test-DlssFgDll { return $true }

# fake hardware: the user's Mangkon PC (RTX 4070 12 GB, i5-9400F 6c/6t, 32 GB, 1080p 60 Hz)
$gpu = @{ Name = 'NVIDIA GeForce RTX 4070'; Vendor = 'nvidia'; Arch = 'ada'; IsNvidia = $true; IsAmd = $false; Integrated = $false; Tier = 'supported'; VramGB = 12; RefreshHz = 60; ScreenH = 1080; Driver = '32' }
$cpu = @{ Name = 'Intel(R) Core(TM) i5-9400F CPU @ 2.90GHz'; Vendor = 'GenuineIntel'; Cores = 6; Threads = 6; PCores = 0; ECores = 0; Hybrid = $false; RamGB = 32 }
$guard = @{ Level = 'ok'; Preset = 'rtx4070-12'; CpuBound = $true; CpuLimited = $true; CpuTier = @{ Tier = 'six-core'; Score = 50 } }
$script:gpu = $gpu
$baseCfg = [ordered]@{}
foreach ($k in @('game_dir', 'preset', 'resolution', 'max_fps', 'fps_mode', 'frame_generation', 'cpu_assist', 'perf_mode', 'fps_cap', 'frame_pacing_owner', 'experience', 'reflex', 'no_tearing', 'antilag2', 'even_pacing', 'display_mode', 'lift_30fps', 'perf_log')) { $baseCfg[$k] = '' }
$baseCfg['game_dir'] = $tmp; $baseCfg['perf_log'] = 'light'; $baseCfg['experience'] = 'balanced'; $baseCfg['preset'] = 'rtx4070-12-balanced'; $baseCfg['max_fps'] = '60'; $baseCfg['fps_mode'] = 'framegen'; $baseCfg['frame_generation'] = 'auto'; $baseCfg['cpu_assist'] = 'auto'; $baseCfg['perf_mode'] = 'auto'; $baseCfg['fps_cap'] = '0'; $baseCfg['frame_pacing_owner'] = 'auto'; $baseCfg['reflex'] = 'boost'; $baseCfg['no_tearing'] = '1'; $baseCfg['antilag2'] = '0'; $baseCfg['even_pacing'] = '1'

# ---- registration
Assert-True ($Experiences -contains 'ps5_fidelity30') 'Experiences includes ps5_fidelity30'
Assert-True ($ModeNames -contains 'ps5-fidelity') 'ModeNames includes ps5-fidelity'
Assert-True ($ModeSettings.ContainsKey('ps5-fidelity')) 'ModeSettings has ps5-fidelity'
$srcText = [IO.File]::ReadAllText($src)
Assert-True ($srcText -match "ValidateSet\('auto', 'cpu-saver', 'balanced', 'gpu-max', 'ps5-fidelity'\)") 'CLI -PerfMode accepts ps5-fidelity'
Assert-True ($srcText -match "pm\.ps5_fidelity") 'Advanced perf mode bar has the ps5_fidelity segment'
Assert-True ($srcText -match "pmBtns = New-Segments[^\r\n]*pm\.ps5_fidelity") 'perf mode segments include the 5th label'
Assert-True ($srcText -match "if \(\`$assist\.Active -and \`$pm\.Mode -ne 'ps5-fidelity'\)") 'cpu assist does not replace the ps5-fidelity picture mode'

# ---- experience values on this PC
$vals = Get-ExperienceValues 'ps5_fidelity30' $gpu $guard $baseCfg
Assert-True ($vals.preset -eq 'rtx4070-12-quality') ('preset is the Series X quality preset (' + $vals.preset + ')')
Assert-True ($vals.resolution -eq '1080p') ('resolution stays the screen native 1080p (' + $vals.resolution + ')')
Assert-True ([string]$vals.max_fps -eq '30') 'max_fps is 30'
Assert-True ($vals.fps_mode -eq 'framegen') 'fps_mode stays framegen with frame_generation=off'
Assert-True ($vals.frame_generation -eq 'off') 'frame_generation is off'
Assert-True ($vals.perf_mode -eq 'ps5-fidelity') 'perf_mode is ps5-fidelity'
Assert-True ($vals.cpu_assist -eq 'on') 'cpu_assist is on'
Assert-True ($vals.reflex -eq 'off' -and [string]$vals.no_tearing -eq '0' -and [string]$vals.antilag2 -eq '0') 'Reflex / no_tearing / Anti-Lag are off (one pacing owner)'
Assert-True ([string]$vals.fps_cap -eq '30' -and $vals.frame_pacing_owner -eq 'cap') 'fps_cap=30 and frame_pacing_owner=cap'
Assert-True ([string]$vals.even_pacing -eq '1') 'even pacing is on'
Assert-True ($vals.experience -eq 'ps5_fidelity30') 'values carry experience id'

# ---- frame plan and CPU assist plan
$plan = Get-FpsPlan ([string]$vals.max_fps) $vals.fps_mode $vals.frame_generation $vals.fg_engine 'rtx4070-12-quality'
Assert-True ([string]$plan.FrameRate -eq '30' -and $plan.FrameGen -eq 'off' -and $plan.Multiplier -eq 1) ('frame plan: real cap 30, no frame generation (' + $plan.FrameRate + ' / ' + $plan.FrameGen + ')')
$cfgP = @{}; foreach ($k in $vals.Keys) { $cfgP[$k] = $vals[$k] }
$assist = Get-CpuAssist $cfgP $cpu $gpu
Assert-True ($assist.Active) 'CPU assist resolves to on for the preset'
$ap = Get-AssistPlan $assist '30' 'framegen' 'off' 'auto' 'rtx4070-12-quality'
Assert-True (($null -eq $ap) -or ([string]$ap.FrameRate -eq '30' -and $ap.FrameGen -eq 'off')) 'assist plan keeps 30 FPS and no frame generation (null = base plan already 30/off)'
$pacing = @{ frame_pacing_owner = $vals.frame_pacing_owner; fps_cap = [string]$vals.fps_cap }
. (Join-Path $repo 'LnwZaTH-Perf.ps1') 2>$null
$script:LnwPerfRoot = $tmp
$owner = Get-LnwFramePacingOwner $pacing @{ reflex = $vals.reflex; no_tearing = [string]$vals.no_tearing } $gpu
Assert-True ($owner.Owner -eq 'cap' -and $owner.ApplyLauncherCap -and $owner.Cap -eq 30 -and @($owner.Notes).Count -eq 0) ('frame pacing owner is cap at 30 FPS without overlap (' + $owner.Owner + ' notes=' + @($owner.Notes).Count + ')')

# ---- effective upscaler step (DLAA/native on 32 GB + 12 GB, lower on smaller PCs)
$pQ = $Presets['rtx4070-12-quality']
$cfgE = @{ experience = 'ps5_fidelity30' }
Assert-True ((Get-EffectiveScale $pQ $cfgE $gpu $cpu) -eq 'native') '32 GB RAM + 12 GB VRAM gets native (DLAA)'
$cpu16 = @{ Name = $cpu.Name; RamGB = 16; Threads = 6; Cores = 6; Hybrid = $false }
Assert-True ((Get-EffectiveScale $pQ $cfgE $gpu $cpu16) -eq 'quality') '16 GB RAM falls back to quality upscaling'
$cpu24 = @{ Name = $cpu.Name; RamGB = 24; Threads = 6; Cores = 6; Hybrid = $false }
Assert-True ((Get-EffectiveScale $pQ $cfgE $gpu $cpu24) -eq 'ultra quality') '24 GB RAM gets ultra quality'
$cpu16b = @{ Name = $cpu.Name; RamGB = 32; Threads = 6; Cores = 6; Hybrid = $false }
$gpu8 = @{ Name = '8 GB'; IsNvidia = $true; IsAmd = $false; Arch = 'ampere'; VramGB = 8; RefreshHz = 60; ScreenH = 1080; Vendor = 'nvidia' }
Assert-True ((Get-EffectiveScale $pQ $cfgE $gpu8 $cpu16b) -eq 'quality') '8 GB VRAM stays at quality'
Assert-True ((Get-EffectiveScale $pQ @{ experience = 'balanced' } $gpu $cpu) -eq 'quality') 'other experiences keep the preset scale'

# ---- summary + cards
$sm = Get-ExperienceSummary 'ps5_fidelity30' $baseCfg $gpu $guard $cpu
Assert-True ($sm.TotalFps -eq 30 -and [string]$sm.Plan.FrameRate -eq '30' -and $sm.Plan.FrameGen -eq 'off') 'summary reports a steady 30 FPS without frame generation'
Assert-True ($sm.Preset -eq 'rtx4070-12-quality' -and $sm.UpsRank -eq 5) ('summary uses the sharpest picture rank (' + $sm.UpsRank + ')')
Assert-True ($sm.Line1 -match '30 FPS' -and $sm.Line1 -match 'Frame Gen|ไม่ใช้ Frame Gen') ('summary line 1: ' + $sm.Line1)
Assert-True ($sm.Line2 -match 'DLSS native' -and $sm.Line2 -match '1080p') ('summary line 2 shows native DLSS at 1080p: ' + $sm.Line2)
$gr = @(Get-ExperienceGroups $baseCfg $gpu $guard $cpu)
$gr = @($gr | ForEach-Object { $_ })
if ($gr.Count -eq 1 -and ($gr[0] -is [System.Collections.IList])) { $gr = @($gr[0]) }
$ps5grp = @($gr | Where-Object { @($_.Exps) -contains 'ps5_fidelity30' })
Assert-True ($ps5grp.Count -eq 1) ('experience groups contain a ps5_fidelity30 card (' + $gr.Count + ' cards)')
Assert-True ($ps5grp[0].Title -eq 'exp.ps5_fidelity30' -and (T $ps5grp[0].Title) -match 'PS5') 'card title resolves to the PS5 fidelity text'

# ---- Set-Experience: apply and switch back cleanly
$cfgS = [ordered]@{}; foreach ($k in $baseCfg.Keys) { $cfgS[$k] = $baseCfg[$k] }
Set-Experience $cfgS 'ps5_fidelity30' $gpu $guard
Assert-True ($cfgS['experience'] -eq 'ps5_fidelity30' -and $cfgS['perf_mode'] -eq 'ps5-fidelity' -and $cfgS['fps_cap'] -eq '30' -and $cfgS['frame_pacing_owner'] -eq 'cap' -and $cfgS['max_fps'] -eq '30' -and $cfgS['frame_generation'] -eq 'off' -and $cfgS['cpu_assist'] -eq 'on' -and $cfgS['reflex'] -eq 'off') 'Set-Experience applies every PS5 fidelity value'
Set-Experience $cfgS 'balanced' $gpu $guard
Assert-True ($cfgS['experience'] -eq 'balanced' -and $cfgS['fps_cap'] -eq '0' -and $cfgS['frame_pacing_owner'] -eq 'auto' -and $cfgS['frame_generation'] -eq 'auto' -and $cfgS['perf_mode'] -eq 'auto' -and $cfgS['reflex'] -eq 'boost') 'switching back to balanced clears the PS5 fidelity overrides'

# ---- weak PC safety: low-end guard keeps lowend/cpu-saver and 30 FPS off frame gen
$guardWeak = @{ Level = 'unsupported'; Preset = 'lowend'; CpuBound = $true; CpuLimited = $true; CpuTier = @{ Tier = 'low'; Score = 10 } }
$vw = Get-ExperienceValues 'ps5_fidelity30' $gpu $guardWeak $baseCfg
Assert-True ($vw.preset -eq 'lowend' -and $vw.perf_mode -eq 'cpu-saver' -and $vw.frame_generation -eq 'off' -and [string]$vw.max_fps -eq '30') 'weak PC falls back to lowend / cpu-saver at 30 FPS'

# ---- game settings written by the ps5-fidelity mode exist in the settings catalog with allowed values
$catalog = @{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $repo 'LnwZaTH.settings-catalog.txt'))) {
    $t = $line.Trim(); if (-not $t -or $t.StartsWith(';') -or $t.StartsWith('#')) { continue }
    $p = $t -split '\|'
    if ($p.Count -ge 4) { $catalog[$p[1]] = @{ Section = $p[0]; Values = @($p[3] -split ',') } }
}
$badKeys = @(); $badVals = @()
foreach ($k in $ModeSettings['ps5-fidelity'].Keys) {
    if (-not $catalog.ContainsKey($k)) { $badKeys += $k; continue }
    $allowed = @($catalog[$k].Values | Where-Object { $_ -ne '' })
    if ($allowed.Count -gt 0 -and ([string]$ModeSettings['ps5-fidelity'][$k]) -notin $allowed) { $badVals += ($k + '=' + $ModeSettings['ps5-fidelity'][$k]) }
}
Assert-True ($badKeys.Count -eq 0) ('all ps5-fidelity game keys exist in the catalog ' + ($badKeys -join ','))
Assert-True ($badVals.Count -eq 0) ('all ps5-fidelity game values are allowed by the catalog ' + ($badVals -join ','))
$ms = $ModeSettings['ps5-fidelity']
Assert-True ($ms['rt_directional_shadows'] -eq 'high' -and $ms['rt_local_shadows'] -eq 'high' -and $ms['volumetrics_quality'] -eq 'ultra' -and $ms['shadow_soft_shadows'] -eq 'ultra') 'ps5-fidelity sets RT shadows high, ultra volumetrics and soft shadows'
Assert-True ($ms['crowd_density'] -eq '85%' -and $ms['traffic_density'] -eq '85%' -and $ms['vehicle_hd_count'] -eq '4') 'ps5-fidelity light CPU trims are set'

# ---- Get-ModeWrites would write the ps5-fidelity keys (using the real settings module)
. (Join-Path $repo 'LnwZaTH-Settings.ps1')
$fakeSet = Join-Path $tmp 'settings.ini'
[IO.File]::WriteAllText($fakeSet, "[picture]`r`nframe_rate=60`r`n")
$cfgM = @{ perf_mode = 'ps5-fidelity' }
$mw = Get-ModeWrites $cfgM 'ps5-fidelity' $fakeSet $null
$missingWrites = @($ms.Keys | Where-Object { -not $mw.Write.Contains($_) })
Assert-True ($missingWrites.Count -eq 0 -and $mw.Write.Count -ge $ms.Count) ('Get-ModeWrites writes every ps5-fidelity key (' + $mw.Write.Count + ' / ' + $ms.Count + ') ' + ($missingWrites -join ','))
Assert-True ([string]$mw.Write['volumetrics_quality'] -eq 'ultra' -and [string]$mw.Write['rt_local_shadows'] -eq 'high' -and [string]$mw.Write['crowd_density'] -eq '85%') 'Get-ModeWrites values match the mode settings'
# leaving the mode clears keys it set earlier (back to original)
$cfgM2 = @{ perf_mode = 'balanced' }; foreach ($k in $mw.Set.Keys) { $cfgM2['mode.' + $k] = $mw.Set[$k] }
[IO.File]::WriteAllText($fakeSet, "[picture]`r`n" + (($ms.Keys | ForEach-Object { $_ + '=' + $ms[$_] }) -join "`r`n") + "`r`n")
$mw2 = Get-ModeWrites $cfgM2 'balanced' $fakeSet $null
Assert-True ($mw2.Clear.Count -ge $ms.Count -and @($ms.Keys | Where-Object { $_ -notin $mw2.Clear }).Count -eq 0) 'leaving ps5-fidelity clears every key it wrote'

# ---- budget model with the PS5 fidelity experience
$script:LnwPerfRoot = $tmp
. (Join-Path $repo 'LnwZaTH-Safety.ps1')
. (Join-Path $repo 'LnwZaTH-Perf.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Apply.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Detect.ps1')
. (Join-Path $repo 'LnwZaTH-Perf-Budget.ps1')
$script:LnwPerfRoot = $tmp
$cfgB = [ordered]@{}
foreach ($k in @('preset', 'resolution', 'max_fps', 'fps_mode', 'frame_generation', 'cpu_assist', 'perf_mode', 'fps_cap', 'frame_pacing_owner', 'experience', 'perf_profile', 'perf_ab', 'affinity_mode', 'power_throttling', 'dgpu_preference', 'swap_effect_upgrade', 'resizable_bar_check', 'nvidia_profile', 'power_plan_mode', 'game_dvr', 'hags_preference', 'sha_cache_enabled', 'launch_log', 'resolution_scale', 'texture_tier', 'shadow_tier', 'ray_tracing', 'crowd_density', 'streaming_budget_mb', 'pause_fps_cap', 'crash_guard')) { $cfgB[$k] = 'auto' }
Set-Experience $cfgB 'ps5_fidelity30' $gpu $guard
foreach ($k in @('perf_profile', 'perf_ab', 'affinity_mode', 'power_throttling', 'dgpu_preference', 'swap_effect_upgrade', 'resizable_bar_check', 'nvidia_profile', 'power_plan_mode', 'game_dvr', 'hags_preference', 'sha_cache_enabled', 'launch_log', 'crash_guard')) { $cfgB[$k] = 'auto' }
$cfgB['perf_ab'] = 'on'; $cfgB['affinity_mode'] = 'off'; $cfgB['power_throttling'] = 'unchanged'; $cfgB['dgpu_preference'] = 'unchanged'; $cfgB['resizable_bar_check'] = 'on'; $cfgB['nvidia_profile'] = 'checklist'; $cfgB['power_plan_mode'] = 'unchanged'; $cfgB['game_dvr'] = 'unchanged'; $cfgB['hags_preference'] = 'unchanged'; $cfgB['sha_cache_enabled'] = 'on'; $cfgB['launch_log'] = 'normal'; $cfgB['crash_guard'] = 'on'; $cfgB['resolution_scale'] = 'auto'; $cfgB['texture_tier'] = 'auto'; $cfgB['shadow_tier'] = 'auto'; $cfgB['ray_tracing'] = 'auto'; $cfgB['crowd_density'] = 'auto'; $cfgB['streaming_budget_mb'] = 'auto'
$bePs5 = Get-LnwBudgetEstimate $cfgB $gpu $cpu
Assert-True ($bePs5.FactorsText -match 'ps5-fidelity' -and $bePs5.FactorsText -match 'cpu_assist=on' -and $bePs5.FactorsText -match 'fps=30') ('budget factors show the PS5 fidelity preset: ' + $bePs5.FactorsText)
Assert-True ($bePs5.FactorsText -match 'experience=ps5_fidelity30') 'budget factors show the experience id'
Assert-True ($bePs5.DeltasText -match 'ps5-fidelity.*\+[0-9]+ MB VRAM.*\+200 MB RAM.*\+2 CPU') ('PS5 fidelity delta is itemised: ' + $bePs5.DeltasText)
Assert-True ($bePs5.DeltasText -match 'fps 30: -8 CPU' -and $bePs5.DeltasText -match 'cpu_assist on: .*VRAM') 'PS5 fidelity deltas show fps 30 and cpu_assist savings'
Assert-True ($bePs5.DeltasText -notmatch 'scale 67%') 'native DLAA has no negative scale delta'
Assert-True ($bePs5.Settings.ResolutionScalePct -eq 100) ('budget uses native render scale (100%) on 32 GB + 12 GB (' + $bePs5.Settings.ResolutionScalePct + ')')
Assert-True ($bePs5.VramEstMB -gt 0 -and $bePs5.Status -in @('ok', 'low', 'over')) ('PS5 fidelity estimate: ' + $bePs5.VramText + ' | ' + $bePs5.Status + ' ' + $bePs5.WorstPct + '%')
$cfgB2 = [ordered]@{}; foreach ($k in $cfgB.Keys) { $cfgB2[$k] = $cfgB[$k] }
Set-Experience $cfgB2 'balanced' $gpu $guard
$beBal = Get-LnwBudgetEstimate $cfgB2 $gpu $cpu
Assert-True ($bePs5.VramEstMB -gt $beBal.VramEstMB) ('PS5 fidelity uses more VRAM than balanced in the model (' + $beBal.VramEstMB + ' -> ' + $bePs5.VramEstMB + ' MB)')
$cpu16b = @{ Name = $cpu.Name; RamGB = 32; Cores = 6; Threads = 6; Hybrid = $false; Vendor = 'GenuineIntel' }
$gpuSmallRam = @{ Name = 'x'; IsNvidia = $true; IsAmd = $false; Arch = 'ada'; VramGB = 8; RefreshHz = 60; ScreenH = 1080; Vendor = 'nvidia'; Tier = 'supported'; Integrated = $false }
$beSmall = Get-LnwBudgetEstimate $cfgB $gpuSmallRam $cpu
Assert-True ($beSmall.Settings.ResolutionScalePct -eq 67) ('8 GB card stays at quality scale in the budget (' + $beSmall.Settings.ResolutionScalePct + ')')

# ---- summary line / docs / lang parity
Assert-True ((T 'exp.ps5_fidelity30') -match 'PS5' -and (T 'exp.ps5_fidelity30_desc').Length -gt 10) 'Thai experience title and description exist'
Assert-True ((T 'exp.q_native') -ne 'exp.q_native') 'Thai native-AA quality word exists'
Assert-True ((T 'pm.ps5_fidelity').Length -gt 0 -and (T 'pmr.ps5_fidelity') -match '30') 'Thai perf-mode label and reason exist'
[void](Set-LnwLanguage 'en')
Assert-True ((T 'exp.ps5_fidelity30') -match 'PS5' -and (T 'exp.q_native') -ne 'exp.q_native' -and (T 'pmr.ps5_fidelity') -match '30') 'English experience/perf-mode strings exist'
Assert-True ((Test-Path -LiteralPath (Join-Path $repo 'docs\PS5_FIDELITY_PRESET.md'))) 'preset guide doc exists'
$map = [IO.File]::ReadAllText((Join-Path $repo 'docs\perf\ps5_fidelity_mapping.json')) | ConvertFrom-Json
Assert-True ($map.experience_id -eq 'ps5_fidelity30' -and $map.overlay_required -eq $false -and $map.overlay_manifest_template.enabled_by_default -eq $false) 'mapping spec exists, overlay not required and disabled by default'
$docText = [IO.File]::ReadAllText((Join-Path $repo 'docs\PS5_FIDELITY_PRESET.md'))
Assert-True ($docText -match '30 FPS' -and $docText -match 'untested' -and $docText -match 'ไม่กล่าวอ้าง') 'preset guide explains the 30 FPS target and the untested-key limitation'
$uiText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui.ps1'))
Assert-True ($uiText -match "ps5_fidelity30'") 'UI has PS5 fidelity card styling'

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
