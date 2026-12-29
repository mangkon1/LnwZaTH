<#
  Tests for the "PS5-class fidelity at 30 FPS" experience (ps5_fidelity30), safe redesign 28 Dec 2026:
  experience mapping (Series S preset + DLSS/FSR Quality), frame plan/pacing, effective upscaler step
  (never DLAA/native), summary/cards, game settings written by the ps5-fidelity mode (tested
  "picture" keys only, checked against LnwZaTH.settings-catalog.txt), opt-in untested keys,
  budget model recalc and UI/lang/docs wiring. Runs the real function definitions extracted from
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
$wantVars = @('Presets', 'Experiences', 'ModeNames', 'ModeSettings', 'Ps5UntestedSettings', 'ManagedKeys', 'ScaleLadder', 'FrameRateSteps', 'BaseSteps', 'FrameGens', 'Resolutions')
$seenVars = @{}
foreach ($st in $ast.EndBlock.Statements) {
    if ($st -is [System.Management.Automation.Language.AssignmentStatementAst] -and $st.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
        $nm = $st.Left.VariablePath.UserPath
        if ($wantVars -contains $nm) { Invoke-Expression $st.Extent.Text; $seenVars[$nm] = $true }
    }
}
foreach ($vn in @('Ps5UntestedSettings', 'ModeSettings')) { if (-not $seenVars.ContainsKey($vn)) { throw ('variable not found in LnwZaTH.ps1: ' + $vn) } }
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
$gpuAmd = @{ Name = 'AMD Radeon RX 9070 XT'; Vendor = 'amd'; Arch = 'rdna4'; IsNvidia = $false; IsAmd = $true; Integrated = $false; Tier = 'supported'; VramGB = 16; RefreshHz = 60; ScreenH = 1080; Driver = '32' }
$cpu = @{ Name = 'Intel(R) Core(TM) i5-9400F CPU @ 2.90GHz'; Vendor = 'GenuineIntel'; Cores = 6; Threads = 6; PCores = 0; ECores = 0; Hybrid = $false; RamGB = 32 }
$guard = @{ Level = 'ok'; Preset = 'rtx4070-12'; CpuBound = $true; CpuLimited = $true; CpuTier = @{ Tier = 'six-core'; Score = 50 } }
$script:gpu = $gpu
$baseCfg = [ordered]@{}
foreach ($k in @('game_dir', 'preset', 'resolution', 'max_fps', 'fps_mode', 'frame_generation', 'cpu_assist', 'perf_mode', 'fps_cap', 'frame_pacing_owner', 'experience', 'reflex', 'no_tearing', 'antilag2', 'even_pacing', 'display_mode', 'lift_30fps', 'perf_log', 'ps5_fidelity_untested', 'dlss_preset')) { $baseCfg[$k] = '' }
$baseCfg['game_dir'] = $tmp; $baseCfg['perf_log'] = 'light'; $baseCfg['experience'] = 'balanced'; $baseCfg['preset'] = 'rtx4070-12-balanced'; $baseCfg['max_fps'] = '60'; $baseCfg['fps_mode'] = 'framegen'; $baseCfg['frame_generation'] = 'auto'; $baseCfg['cpu_assist'] = 'auto'; $baseCfg['perf_mode'] = 'auto'; $baseCfg['fps_cap'] = '0'; $baseCfg['frame_pacing_owner'] = 'auto'; $baseCfg['reflex'] = 'boost'; $baseCfg['no_tearing'] = '1'; $baseCfg['antilag2'] = '0'; $baseCfg['even_pacing'] = '1'; $baseCfg['ps5_fidelity_untested'] = 'off'; $baseCfg['dlss_preset'] = 'auto'

# ---- registration
Assert-True ($Experiences -contains 'ps5_fidelity30') 'Experiences includes ps5_fidelity30'
Assert-True ($ModeNames -contains 'ps5-fidelity') 'ModeNames includes ps5-fidelity'
Assert-True ($ModeSettings.ContainsKey('ps5-fidelity')) 'ModeSettings has ps5-fidelity'
$srcText = [IO.File]::ReadAllText($src)
Assert-True ($srcText -match "ValidateSet\('auto', 'cpu-saver', 'balanced', 'gpu-max', 'ps5-fidelity'\)") 'CLI -PerfMode accepts ps5-fidelity'
Assert-True ($srcText -match "pm\.ps5_fidelity") 'Advanced perf mode bar has the ps5_fidelity segment'
Assert-True ($srcText -match "pmBtns = New-Segments[^\r\n]*pm\.ps5_fidelity") 'perf mode segments include the 5th label'
Assert-True ($srcText -match "if \(\`$assist\.Active -and \`$pm\.Mode -ne 'ps5-fidelity'\)") 'cpu assist does not replace the ps5-fidelity picture mode'

# ---- experience values on this PC (safe redesign)
$vals = Get-ExperienceValues 'ps5_fidelity30' $gpu $guard $baseCfg
Assert-True ($vals.preset -eq 'rtx4070-12-balanced') ('preset is the Series S balanced preset, no 3000 MB stream cap (' + $vals.preset + ')')
Assert-True ($vals.resolution -eq '1080p') ('resolution stays the screen native 1080p (' + $vals.resolution + ')')
Assert-True ([string]$vals.max_fps -eq 'unlimited') 'max_fps is unlimited (FPS cap unlocked)'
Assert-True ($vals.fps_mode -eq 'framegen') 'fps_mode stays framegen'
Assert-True ($vals.frame_generation -eq '2x' -and $vals.fg_engine -eq 'dlss') ('frame_generation is 2x with DLSS generator (' + $vals.frame_generation + ' / ' + $vals.fg_engine + ')')
Assert-True ($vals.perf_mode -eq 'ps5-fidelity') 'perf_mode is ps5-fidelity'
Assert-True ($vals.cpu_assist -eq 'on') 'cpu_assist is on'
Assert-True ($vals.reflex -eq 'boost' -and [string]$vals.no_tearing -eq '0' -and [string]$vals.antilag2 -eq '0') 'Reflex Boost on, tearing allowed, Anti-Lag off (low latency with FG)'
Assert-True ([string]$vals.fps_cap -eq '0' -and $vals.frame_pacing_owner -eq 'auto') 'no launcher FPS cap (fps_cap=0, frame_pacing_owner=auto)'
Assert-True ([string]$vals.even_pacing -eq '1') 'even pacing is on'
Assert-True ($vals.experience -eq 'ps5_fidelity30') 'values carry experience id'
Assert-True ($vals.ps5_fidelity_untested -eq 'off') 'ps5_fidelity_untested defaults to off'
Assert-True ($vals.dlss_preset -eq 'K') 'dlss_preset is K (DLSS 4.5 model recommended for Quality/Balanced)'
Assert-True ($vals.mfg_unlocker -eq 'auto') 'mfg_unlocker defaults to auto'
$valsBal = Get-ExperienceValues 'balanced' $gpu $guard $baseCfg
Assert-True ($valsBal.dlss_preset -eq 'auto') 'other experiences leave dlss_preset auto (engine default)'
Assert-True ($srcText -match "LARP_DLSS_PRESET'\s*\]\s*=\s*\`$dlssPreset" -and $srcText -match "dlss_preset\s*=\s*'auto'" -and $srcText -match "dlss_preset\s*=\s*\`$\(if \(\`$envs\['LARP_DLSS_PRESET'\]\)") 'launcher maps dlss_preset to LARP_DLSS_PRESET and logs it in launch.json'
Assert-True ($srcText -match "if \(\`$mfgEnv\) \{ \`$envs\['LARP_MFG_UNLOCKER'\] = '1' \}" -and $srcText -match "mfg_unlocker = \`$\(if \(\`$envs\['LARP_MFG_UNLOCKER'\]\)") 'launcher sets LARP_MFG_UNLOCKER for DLSS multi-frame and logs it in launch.json'
Assert-True ([string]$vals.stream_budget -eq '') 'stream_budget stays empty (engine default, not 3000 MB)'
$valsAmd = Get-ExperienceValues 'ps5_fidelity30' $gpuAmd $guard $baseCfg
Assert-True ($valsAmd.preset -eq 'amd16-quality') ('AMD card uses amd16-quality (' + $valsAmd.preset + ')')

# ---- frame plan and CPU assist plan
$plan = Get-FpsPlan ([string]$vals.max_fps) $vals.fps_mode $vals.frame_generation $vals.fg_engine 'rtx4070-12-balanced' ($vals.mfg_unlocker -ne 'off')
Assert-True ([string]$plan.FrameRate -eq '240' -and $plan.FrameGen -eq '2x' -and $plan.Multiplier -eq 2 -and $plan.Generator -eq 'dlss') ('frame plan: unlimited (title frame_rate 240) + DLSS 2x (' + $plan.FrameRate + ' / ' + $plan.FrameGen + ' / ' + $plan.Generator + ')')
$plan3 = Get-FpsPlan ([string]$vals.max_fps) $vals.fps_mode '3x' $vals.fg_engine 'rtx4070-12-balanced' $true
Assert-True ([string]$plan3.FrameRate -eq '240' -and $plan3.FrameGen -eq '3x' -and $plan3.Multiplier -eq 3 -and $plan3.Generator -eq 'dlss') ('3x stays selectable with the MFG unlocker (' + $plan3.FrameRate + ' / ' + $plan3.FrameGen + ' / ' + $plan3.Generator + ')')
$cfgP = @{}; foreach ($k in $vals.Keys) { $cfgP[$k] = $vals[$k] }
$assist = Get-CpuAssist $cfgP $cpu $gpu
Assert-True ($assist.Active) 'CPU assist resolves to on for the preset'
$ap = Get-AssistPlan $assist 'unlimited' 'framegen' '2x' 'dlss' 'rtx4070-12-balanced'
Assert-True ($null -eq $ap) 'assist plan leaves the unlimited + 2x frame plan untouched (no hidden 30/60 cap)'
$apFin = Get-AssistPlan $assist '60' 'framegen' '2x' 'dlss' 'rtx4070-12-balanced'
Assert-True ($null -ne $apFin -and [string]$apFin.FrameRate -eq '30' -and $apFin.FrameGen -eq '2x') 'assist plan still picks a base for finite targets (60 -> 30 + 2x)'
$pacing = @{ frame_pacing_owner = $vals.frame_pacing_owner; fps_cap = [string]$vals.fps_cap }
. (Join-Path $repo 'LnwZaTH-Perf.ps1') 2>$null
$script:LnwPerfRoot = $tmp
$owner = Get-LnwFramePacingOwner $pacing @{ reflex = $vals.reflex; no_tearing = [string]$vals.no_tearing } $gpu
Assert-True ($owner.Owner -eq 'reflex' -and (-not $owner.ApplyLauncherCap) -and $owner.Cap -eq 0 -and @($owner.Notes).Count -eq 0) ('frame pacing owner is Reflex (no launcher cap, no overlap) (' + $owner.Owner + ' cap=' + $owner.Cap + ' notes=' + @($owner.Notes).Count + ')')

# ---- effective upscaler step: always Quality for the PS5 card (never DLAA/native, even with headroom step)
$pB = $Presets['rtx4070-12-balanced']
$pQ = $Presets['rtx4070-12-quality']
$cfgE = @{ experience = 'ps5_fidelity30'; perf_mode = 'ps5-fidelity'; gpu_headroom = 'auto'; headroom_step = '3' }
Assert-True ((Get-EffectiveScale $pB $cfgE $gpu $cpu) -eq 'quality') '32 GB RAM + 12 GB VRAM keeps DLSS Quality on the balanced preset (never native)'
Assert-True ((Get-EffectiveScale $pB @{ experience = 'ps5_fidelity30'; perf_mode = 'ps5-fidelity'; headroom_step = '0' } $gpu $cpu) -eq 'quality') 'headroom step 0 stays at quality'
Assert-True ((Get-EffectiveScale $pQ $cfgE $gpu $cpu) -eq 'quality') 'PS5 experience never escalates to native even with the Series X preset and headroom room'
$cfgO = @{ experience = 'quality'; gpu_headroom = 'auto'; headroom_step = '3' }
Assert-True ((Get-EffectiveScale $pQ $cfgO $gpu $cpu) -eq 'native') 'other experiences still climb the headroom ladder (Series X + 32 GB + 12 GB -> native)'
Assert-True ((Get-EffectiveScale $pQ @{ experience = 'balanced' } $gpu $cpu) -eq 'quality') 'other experiences keep the preset scale with step 0'

# ---- summary + cards
$sm = Get-ExperienceSummary 'ps5_fidelity30' $baseCfg $gpu $guard $cpu
Assert-True ($sm.TotalFps -eq 0 -and [string]$sm.Plan.FrameRate -eq '240' -and $sm.Plan.FrameGen -eq '2x') 'summary reports unlimited FPS with Frame Gen 2x'
Assert-True ($sm.Preset -eq 'rtx4070-12-balanced' -and $sm.UpsRank -eq 2) ('summary uses the balanced preset at quality rank (' + $sm.Preset + ' / rank ' + $sm.UpsRank + ')')
Assert-True ($sm.Line1 -match 'ไม่จำกัด|Unlimited' -and $sm.Line1 -match 'Frame Gen 2x') ('summary line 1: ' + $sm.Line1)
Assert-True ($sm.Line2 -match 'DLSS quality' -and $sm.Line2 -match '1080p' -and $sm.Line2 -notmatch 'native') ('summary line 2 shows DLSS quality at 1080p: ' + $sm.Line2)
$gr = @(Get-ExperienceGroups $baseCfg $gpu $guard $cpu)
$gr = @($gr | ForEach-Object { $_ })
if ($gr.Count -eq 1 -and ($gr[0] -is [System.Collections.IList])) { $gr = @($gr[0]) }
$ps5grp = @($gr | Where-Object { @($_.Exps) -contains 'ps5_fidelity30' })
Assert-True ($ps5grp.Count -eq 1) ('experience groups contain a ps5_fidelity30 card (' + $gr.Count + ' cards)')
Assert-True ($ps5grp[0].Title -eq 'exp.ps5_fidelity30' -and (T $ps5grp[0].Title) -match 'PS5') 'card title resolves to the PS5 fidelity text'

# ---- Set-Experience: apply and switch back cleanly
$cfgS = [ordered]@{}; foreach ($k in $baseCfg.Keys) { $cfgS[$k] = $baseCfg[$k] }
$cfgS['ps5_fidelity_untested'] = 'on'; $cfgS['dlss_preset'] = 'auto'
Set-Experience $cfgS 'ps5_fidelity30' $gpu $guard
Assert-True ($cfgS['experience'] -eq 'ps5_fidelity30' -and $cfgS['perf_mode'] -eq 'ps5-fidelity' -and $cfgS['fps_cap'] -eq '0' -and $cfgS['frame_pacing_owner'] -eq 'auto' -and $cfgS['max_fps'] -eq 'unlimited' -and $cfgS['frame_generation'] -eq '2x' -and $cfgS['fg_engine'] -eq 'dlss' -and $cfgS['cpu_assist'] -eq 'on' -and $cfgS['reflex'] -eq 'boost' -and $cfgS['preset'] -eq 'rtx4070-12-balanced') 'Set-Experience applies every PS5 fidelity value'
Assert-True ($cfgS['ps5_fidelity_untested'] -eq 'off' -and $cfgS['dlss_preset'] -eq 'K' -and $cfgS['mfg_unlocker'] -eq 'auto') 'Set-Experience resets ps5_fidelity_untested to off and sets dlss_preset K + mfg_unlocker auto'
Set-Experience $cfgS 'balanced' $gpu $guard
Assert-True ($cfgS['experience'] -eq 'balanced' -and $cfgS['fps_cap'] -eq '0' -and $cfgS['frame_pacing_owner'] -eq 'auto' -and $cfgS['frame_generation'] -eq 'auto' -and $cfgS['fg_engine'] -eq 'auto' -and $cfgS['max_fps'] -eq '60' -and $cfgS['perf_mode'] -eq 'auto' -and $cfgS['reflex'] -eq 'boost' -and $cfgS['ps5_fidelity_untested'] -eq 'off' -and $cfgS['dlss_preset'] -eq 'auto' -and $cfgS['mfg_unlocker'] -eq 'auto') 'switching back to balanced clears the PS5 fidelity overrides'

# ---- weak PC safety: low-end guard keeps lowend/cpu-saver and 30 FPS off frame gen
$guardWeak = @{ Level = 'unsupported'; Preset = 'lowend'; CpuBound = $true; CpuLimited = $true; CpuTier = @{ Tier = 'low'; Score = 10 } }
$vw = Get-ExperienceValues 'ps5_fidelity30' $gpu $guardWeak $baseCfg
Assert-True ($vw.preset -eq 'lowend' -and $vw.perf_mode -eq 'cpu-saver' -and $vw.frame_generation -eq 'off' -and $vw.fg_engine -eq 'auto' -and [string]$vw.max_fps -eq '30') 'weak PC falls back to lowend / cpu-saver at 30 FPS off frame gen'

# ---- game settings written by the ps5-fidelity mode exist in the settings catalog with allowed values
$catalog = @{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $repo 'LnwZaTH.settings-catalog.txt'))) {
    $t = $line.Trim(); if (-not $t -or $t.StartsWith(';') -or $t.StartsWith('#')) { continue }
    $p = $t -split '\|'
    if ($p.Count -ge 4) { $catalog[$p[1]] = @{ Section = $p[0]; Values = @($p[3] -split ',') } }
}
$ms = $ModeSettings['ps5-fidelity']
$badKeys = @(); $badVals = @(); $badSections = @()
foreach ($k in $ms.Keys) {
    if (-not $catalog.ContainsKey($k)) { $badKeys += $k; continue }
    if ($catalog[$k].Section -ne 'picture') { $badSections += ($k + '=' + $catalog[$k].Section) }
    $allowed = @($catalog[$k].Values | Where-Object { $_ -ne '' })
    if ($allowed.Count -gt 0 -and ([string]$ms[$k]) -notin $allowed) { $badVals += ($k + '=' + $ms[$k]) }
}
Assert-True ($badKeys.Count -eq 0) ('all ps5-fidelity game keys exist in the catalog ' + ($badKeys -join ','))
Assert-True ($badVals.Count -eq 0) ('all ps5-fidelity game values are allowed by the catalog ' + ($badVals -join ','))
Assert-True ($badSections.Count -eq 0) ('default ps5-fidelity keys are from the tested picture page only ' + ($badSections -join ','))
Assert-True ($ms.Count -eq 4 -and $ms['texture_detail'] -eq 'full' -and $ms['upscaler_sharpening'] -eq '0.2' -and $ms['crowd_density'] -eq '50%' -and $ms['traffic_density'] -eq '50%') 'ps5-fidelity default writes exactly 4 tested keys: texture full, sharpening 0.2, crowd 50%, traffic 50%'
Assert-True (-not $ms.Contains('texture_streaming_quality') -and -not $ms.Contains('rt_directional_shadows') -and -not $ms.Contains('volumetrics_quality') -and -not $ms.Contains('vehicle_hd_count')) 'no untested high/ultra key is in the default ps5-fidelity mode'
$un = $Ps5UntestedSettings
Assert-True ($un.Count -eq 27) ('ps5 untested opt-in set keeps the 27 old keys (' + $un.Count + ')')
$unBad = @(); $unSections = @()
foreach ($k in $un.Keys) {
    if (-not $catalog.ContainsKey($k)) { $unBad += $k; continue }
    if ($catalog[$k].Section -ne 'untested') { $unSections += ($k + '=' + $catalog[$k].Section) }
    $allowed = @($catalog[$k].Values | Where-Object { $_ -ne '' })
    if ($allowed.Count -gt 0 -and ([string]$un[$k]) -notin $allowed) { $unBad += ($k + '=' + $un[$k]) }
}
Assert-True ($unBad.Count -eq 0) ('all ps5 untested keys/values are in the catalog ' + ($unBad -join ','))
Assert-True ($unSections.Count -eq 0) ('all ps5 untested keys are on the catalog untested page ' + ($unSections -join ','))
Assert-True ($un['texture_streaming_quality'] -eq 'high' -and $un['rt_directional_shadows'] -eq 'high' -and $un['volumetrics_quality'] -eq 'ultra' -and $un['shadow_soft_shadows'] -eq 'ultra') 'untested opt-in keeps streaming high, RT shadows high, ultra volumetrics and soft shadows'
$defIni = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.default.ini'))
Assert-True ($defIni -match '(?m)^\s*ps5_fidelity_untested\s*=\s*off\s*$') 'LnwZaTH.default.ini ships ps5_fidelity_untested=off'
Assert-True ($defIni -match '(?m)^\s*dlss_preset\s*=\s*auto\s*$') 'LnwZaTH.default.ini ships dlss_preset=auto'

# ---- Get-ModeWrites writes the default keys only; opt-in adds untested keys; turning off clears them
. (Join-Path $repo 'LnwZaTH-Settings.ps1')
$fakeSet = Join-Path $tmp 'settings.ini'
[IO.File]::WriteAllText($fakeSet, "[picture]`r`nframe_rate=60`r`n")
$cfgM = @{ perf_mode = 'ps5-fidelity' }
$mw = Get-ModeWrites $cfgM 'ps5-fidelity' $fakeSet $null
$missingWrites = @($ms.Keys | Where-Object { -not $mw.Write.Contains($_) })
$extraWrites = @($mw.Write.Keys | Where-Object { $_ -notin $ms.Keys })
Assert-True ($missingWrites.Count -eq 0 -and $extraWrites.Count -eq 0 -and $mw.Write.Count -eq $ms.Count) ('default Get-ModeWrites writes exactly the 4 tested ps5-fidelity keys (' + $mw.Write.Count + ' / ' + $ms.Count + ') ' + ($missingWrites -join ','))
Assert-True ([string]$mw.Write['texture_detail'] -eq 'full' -and [string]$mw.Write['upscaler_sharpening'] -eq '0.2' -and [string]$mw.Write['crowd_density'] -eq '50%' -and [string]$mw.Write['traffic_density'] -eq '50%') 'default Get-ModeWrites values match the mode settings'
$mwOn = Get-ModeWrites $cfgM 'ps5-fidelity' $fakeSet $Ps5UntestedSettings
$missingUn = @($un.Keys | Where-Object { -not $mwOn.Write.Contains($_) })
Assert-True ($missingUn.Count -eq 0 -and $mwOn.Write.Count -ge ($ms.Count + $un.Count)) ('opt-in overlay writes every untested ps5 key too (' + $mwOn.Write.Count + ' / ' + ($ms.Count + $un.Count) + ') ' + ($missingUn -join ','))
Assert-True ([string]$mwOn.Write['texture_streaming_quality'] -eq 'high' -and [string]$mwOn.Write['vehicle_hd_count'] -eq '4') 'opt-in overlay values match the untested set'
$cfgM2 = @{ perf_mode = 'ps5-fidelity' }; foreach ($k in $mwOn.Set.Keys) { $cfgM2['mode.' + $k] = $mwOn.Set[$k] }
[IO.File]::WriteAllText($fakeSet, "[picture]`r`n" + (($mwOn.Set.Keys | ForEach-Object { $_ + '=' + $mwOn.Set[$_] }) -join "`r`n") + "`r`n")
$mwOff = Get-ModeWrites $cfgM2 'ps5-fidelity' $fakeSet $null
Assert-True (@($un.Keys | Where-Object { $_ -notin $mwOff.Clear }).Count -eq 0) 'turning ps5_fidelity_untested off clears every untested key it wrote'
Assert-True (@($ms.Keys | Where-Object { $_ -in $mwOff.Clear }).Count -eq 0) 'turning untested off keeps the tested ps5-fidelity keys'
# leaving the mode clears every key it set earlier (tested + untested)
$cfgM3 = @{ perf_mode = 'balanced' }; foreach ($k in $mwOn.Set.Keys) { $cfgM3['mode.' + $k] = $mwOn.Set[$k] }
$mwBal = Get-ModeWrites $cfgM3 'balanced' $fakeSet $null
Assert-True (@($mwOn.Set.Keys | Where-Object { $_ -notin $mwBal.Clear }).Count -eq 0) 'leaving ps5-fidelity clears every tested and untested key it wrote'

# ---- budget model with the PS5 fidelity experience (safe redesign)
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
$cfgB['perf_ab'] = 'on'; $cfgB['affinity_mode'] = 'off'; $cfgB['power_throttling'] = 'unchanged'; $cfgB['dgpu_preference'] = 'unchanged'; $cfgB['resizable_bar_check'] = 'on'; $cfgB['nvidia_profile'] = 'checklist'; $cfgB['power_plan_mode'] = 'unchanged'; $cfgB['game_dvr'] = 'unchanged'; $cfgB['hags_preference'] = 'unchanged'; $cfgB['sha_cache_enabled'] = 'on'; $cfgB['launch_log'] = 'normal'; $cfgB['crash_guard'] = 'on'; $cfgB['resolution_scale'] = 'auto'; $cfgB['texture_tier'] = 'auto'; $cfgB['shadow_tier'] = 'auto'; $cfgB['ray_tracing'] = 'auto'; $cfgB['crowd_density'] = 'auto'; $cfgB['streaming_budget_mb'] = 'auto'; $cfgB['ps5_fidelity_untested'] = 'off'
$bePs5 = Get-LnwBudgetEstimate $cfgB $gpu $cpu
Assert-True ($bePs5.FactorsText -match 'ps5-fidelity: DLSS 4\.5 Quality \(preset K, sharpening 0\.2\), FPS unlocked \(unlimited\), Frame Gen 2x \+ Reflex Boost, tested picture keys only' -and $bePs5.FactorsText -match 'cpu_assist=on' -and $bePs5.FactorsText -match 'fps=60' -and $bePs5.FactorsText -match 'frame_gen=2x') ('budget factors show the PS5 fidelity preset: ' + $bePs5.FactorsText)
Assert-True ($bePs5.FactorsText -match 'experience=ps5_fidelity30') 'budget factors show the experience id'
Assert-True ($bePs5.FactorsText -notmatch 'ps5 untested keys ON') 'budget factors have no untested warning by default'
Assert-True ($bePs5.DeltasText -match 'ps5-fidelity \(tested keys: texture full, sharpening 0\.2, crowd 50%, traffic 50%\): -100 MB VRAM -400 MB RAM -4 CPU') ('PS5 fidelity tested-key delta is itemised: ' + $bePs5.DeltasText)
Assert-True ($bePs5.DeltasText -match 'frame_gen 2x: \+250 MB VRAM \+2 CPU' -and $bePs5.DeltasText -match 'cpu_assist on: -150 MB VRAM -300 MB RAM -10 CPU') ('PS5 fidelity deltas show frame_gen 2x and cpu_assist costs/savings: ' + $bePs5.DeltasText)
Assert-True ($bePs5.Settings.ResolutionScalePct -eq 67) ('budget uses the quality render scale 67%, not native (' + $bePs5.Settings.ResolutionScalePct + ')')
Assert-True ($bePs5.Settings.Preset -eq 'rtx4070-12-balanced') ('budget resolves the balanced preset (' + $bePs5.Settings.Preset + ')')
Assert-True ($bePs5.DeltasText -match 'scale 67%: -') 'budget deltas include the 67% scale reduction'
Assert-True ($bePs5.VramEstMB -gt 0 -and $bePs5.Status -in @('ok', 'low', 'over')) ('PS5 fidelity estimate: ' + $bePs5.VramText + ' | ' + $bePs5.Status + ' ' + $bePs5.WorstPct + '%')
# opt-in untested keys add the warning and the extra cost
$cfgU = [ordered]@{}; foreach ($k in $cfgB.Keys) { $cfgU[$k] = $cfgB[$k] }; $cfgU['ps5_fidelity_untested'] = 'on'
$beUn = Get-LnwBudgetEstimate $cfgU $gpu $cpu
Assert-True ($beUn.FactorsText -match 'ps5 untested keys ON \(WARNING') 'budget factors warn when ps5_fidelity_untested=on'
Assert-True ($beUn.DeltasText -match 'ps5 untested keys ON.*\+500 MB VRAM \+100 MB RAM \+2 CPU') ('untested opt-in delta is itemised: ' + $beUn.DeltasText)
Assert-True ($beUn.VramEstMB -eq ($bePs5.VramEstMB + 500) -and $beUn.RamEstMB -eq ($bePs5.RamEstMB + 100)) ('untested opt-in raises the estimate by 500 MB VRAM / 100 MB RAM (' + $bePs5.VramEstMB + ' -> ' + $beUn.VramEstMB + ')')
# ps5 vs balanced (same Series S preset; ps5 has DLSS FG 2x, CPU assist on and the tested-key delta)
$cfgB2 = [ordered]@{}; foreach ($k in $cfgB.Keys) { $cfgB2[$k] = $cfgB[$k] }
Set-Experience $cfgB2 'balanced' $gpu $guard
$beBal = Get-LnwBudgetEstimate $cfgB2 $gpu $cpu
Assert-True ($bePs5.VramEstMB -le $beBal.VramEstMB -and $bePs5.RamEstMB -lt $beBal.RamEstMB -and $bePs5.CpuEst -lt $beBal.CpuEst) ('PS5 estimate: FG 2x (+250 MB VRAM) is offset by the tested-key delta (-100 MB) vs balanced auto, while CPU assist saves RAM/CPU: VRAM ' + $beBal.VramEstMB + ' -> ' + $bePs5.VramEstMB + ' MB, RAM ' + $beBal.RamEstMB + ' -> ' + $bePs5.RamEstMB + ', CPU ' + $beBal.CpuEst + ' -> ' + $bePs5.CpuEst)
$gpuSmallRam = @{ Name = 'x'; IsNvidia = $true; IsAmd = $false; Arch = 'ada'; VramGB = 8; RefreshHz = 60; ScreenH = 1080; Vendor = 'nvidia'; Tier = 'supported'; Integrated = $false }
$beSmall = Get-LnwBudgetEstimate $cfgB $gpuSmallRam $cpu
Assert-True ($beSmall.Settings.ResolutionScalePct -eq 67) ('8 GB card stays at quality scale in the budget (' + $beSmall.Settings.ResolutionScalePct + ')')

# ---- export/import settings carries ps5_fidelity_untested (validated on/off)
$expPath = Join-Path $tmp 'export.json'
$ex = Export-LnwSettings $cfgB $expPath
Assert-True ($ex.Keys -gt 0 -and ([IO.File]::ReadAllText($expPath)) -match '"ps5_fidelity_untested"\s*:\s*"off"' -and ([IO.File]::ReadAllText($expPath)) -match '"mfg_unlocker"\s*:\s*"auto"') 'settings export includes ps5_fidelity_untested=off and mfg_unlocker=auto'
$badSet = [ordered]@{ ps5_fidelity_untested = 'maybe' }
$badDoc = [ordered]@{ schema_version = 1; settings = $badSet; sha256 = (Get-LnwSettingsCanonicalHash $badSet) }
$badPath = Join-Path $tmp 'bad.json'
[IO.File]::WriteAllText($badPath, ($badDoc | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
$cfgImp = [ordered]@{ ps5_fidelity_untested = 'off' }
$cfgImp['dlss_preset'] = 'auto'
$cfgImp['mfg_unlocker'] = 'auto'
$impBad = Import-LnwSettings $cfgImp $badPath ''
Assert-True (-not $impBad.Ok -and $impBad.Why -match 'invalid ps5_fidelity_untested') ('settings import rejects ps5_fidelity_untested=maybe (' + $impBad.Why + ')')
$badDlss = [ordered]@{ dlss_preset = 'Z' }
$badDlssDoc = [ordered]@{ schema_version = 1; settings = $badDlss; sha256 = (Get-LnwSettingsCanonicalHash $badDlss) }
$badDlssPath = Join-Path $tmp 'bad-dlss.json'
[IO.File]::WriteAllText($badDlssPath, ($badDlssDoc | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
$impBadDlss = Import-LnwSettings $cfgImp $badDlssPath ''
Assert-True (-not $impBadDlss.Ok -and $impBadDlss.Why -match 'invalid dlss_preset') ('settings import rejects dlss_preset=Z (' + $impBadDlss.Why + ')')
$badMfg = [ordered]@{ mfg_unlocker = 'always' }
$badMfgDoc = [ordered]@{ schema_version = 1; settings = $badMfg; sha256 = (Get-LnwSettingsCanonicalHash $badMfg) }
$badMfgPath = Join-Path $tmp 'bad-mfg.json'
[IO.File]::WriteAllText($badMfgPath, ($badMfgDoc | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
$impBadMfg = Import-LnwSettings $cfgImp $badMfgPath ''
Assert-True (-not $impBadMfg.Ok -and $impBadMfg.Why -match 'invalid mfg_unlocker') ('settings import rejects mfg_unlocker=always (' + $impBadMfg.Why + ')')

# ---- summary line / docs / lang parity
Assert-True ((T 'exp.ps5_fidelity30') -match 'PS5' -and (T 'exp.ps5_fidelity30_desc').Length -gt 10 -and (T 'exp.ps5_fidelity30_desc') -match 'Quality') 'Thai experience title and description exist and mention Quality'
Assert-True ((T 'pm.ps5_fidelity').Length -gt 0 -and (T 'pmr.ps5_fidelity') -match '2x' -and (T 'pmr.ps5_fidelity') -match 'untested') 'Thai perf-mode label and reason exist and mention Frame Gen 2x and untested opt-in'
[void](Set-LnwLanguage 'en')
Assert-True ((T 'exp.ps5_fidelity30') -match 'PS5' -and (T 'exp.ps5_fidelity30_desc') -match 'Quality' -and (T 'pmr.ps5_fidelity') -match '2x' -and (T 'pmr.ps5_fidelity') -match 'untested') 'English experience/perf-mode strings exist and describe the FG 2x design'
Assert-True ((Test-Path -LiteralPath (Join-Path $repo 'docs\PS5_FIDELITY_PRESET.md'))) 'preset guide doc exists'
$map = [IO.File]::ReadAllText((Join-Path $repo 'docs\perf\ps5_fidelity_mapping.json')) | ConvertFrom-Json
Assert-True ($map.experience_id -eq 'ps5_fidelity30' -and $map.overlay_required -eq $false -and $map.overlay_manifest_template.enabled_by_default -eq $false) 'mapping spec exists, overlay not required and disabled by default'
$mapUntestedDef = [string]$map.ps5_fidelity_untested.PSObject.Properties['default'].Value
Assert-True ($map.schema -eq 'lnwzath-ps5-fidelity-mapping-2' -and $mapUntestedDef -eq 'off') 'mapping spec documents the safe redesign and untested default off'
$mKeys = @($map.game_settings_ps5_fidelity.PSObject.Properties.Name)
Assert-True ($mKeys.Count -eq 4 -and ($mKeys -join ',') -eq 'texture_detail,upscaler_sharpening,crowd_density,traffic_density') ('mapping game_settings_ps5_fidelity lists only the 4 tested keys (' + ($mKeys -join ',') + ')')
$mDlss = [string]$map.launcher_controlled.dlss_preset
Assert-True ($map.launcher_controlled.dlss_preset -match 'K' -and $map.launcher_controlled.dlss_preset -match 'DLSS 4.5') ('mapping launcher_controlled documents dlss_preset K (' + $mDlss + ')')
$mUn = @($map.ps5_fidelity_untested.keys.PSObject.Properties.Name)
Assert-True ($mUn.Count -eq 27 -and @($un.Keys | Where-Object { $_ -notin $mUn }).Count -eq 0) ('mapping untested keys match the code list (' + $mUn.Count + ')')
$docText = [IO.File]::ReadAllText((Join-Path $repo 'docs\PS5_FIDELITY_PRESET.md'))
Assert-True ($docText -match '30 FPS' -and $docText -match 'untested' -and $docText -match 'ps5_fidelity_untested' -and $docText -match '9095726 refusals' -and $docText -match '6236 MB') 'preset guide explains the 30 FPS target, the untested opt-in and the incident evidence'
Assert-True ($docText -match 'DLSS 4\.5' -and $docText -match 'preset K' -and $docText -match 'upscaler_sharpening=0\.2' -and $docText -match 'DLSS 5') 'preset guide documents DLSS 4.5 preset K, sharpening 0.2 and the DLSS 5 limitation'
$prText = [IO.File]::ReadAllText((Join-Path $repo 'docs\PERF_RESULTS.md'))
Assert-True ($prText -match '## 14\.' -and $prText -match '20\.06' -and $prText -match '310\.9\.16' -and $prText -match 'DLSS 5') 'PERF_RESULTS section 14 records the DLSS audit and the new measurement'
$dash2 = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui-Dash.ps1'))
Assert-True ($dash2 -match "'dlss_preset' @\('auto', 'J', 'K', 'L', 'M'\)" -and $dash2 -match "DLSS model preset \(dlss_preset\)") 'Pro Mode has the dlss_preset combo (TH/EN)'
Assert-True ($prText -match '## 13\.' -and $prText -match '9095726 refusals' -and $prText -match 'rtx4070-12-balanced') 'PERF_RESULTS section 13 records the incident evidence and redesigned values'
$uiText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui.ps1'))
Assert-True ($uiText -match "ps5_fidelity30'") 'UI has PS5 fidelity card styling'
$dashText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui-Dash.ps1'))
Assert-True ($dashText -match "'ps5_fidelity_untested' 'on' 'off'" -and $dashText -match "@\('ps5_fidelity_untested', 'on'\)") 'Pro Mode has the warned ps5_fidelity_untested toggle and reset mapping'

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
