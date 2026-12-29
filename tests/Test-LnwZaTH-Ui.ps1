<#
  UI integrity tests: XAML well-formed, names, FindName targets, CornerRadius placement,
  dashboard wiring, and budget text units. Runs on pwsh / Windows PowerShell.
    pwsh -NoProfile -File tests\Test-LnwZaTH-Ui.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}
foreach ($file in @('LnwZaTH-Ui.ps1', 'LnwZaTH-Ui-Dash.ps1', 'LnwZaTH.ps1')) {
    $errs = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $file), [ref]$null, [ref]$errs)
    Assert-True ($errs.Count -eq 0) ("parse " + $file)
}
$ui = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui.ps1'))
$m = [regex]::Match($ui, '(?s)\$xaml = @"\r?\n(.*?)\r?\n"@')
Assert-True $m.Success 'XAML here-string found'
$xamlText = $m.Groups[1].Value
$xmlOk = $true
try { $doc = [xml]$xamlText } catch { $xmlOk = $false; Write-Host $_.Exception.Message }
Assert-True $xmlOk 'XAML is well-formed XML'
if ($xmlOk) {
    Assert-True ($doc.DocumentElement.NamespaceURI -eq 'http://schemas.microsoft.com/winfx/2006/xaml/presentation') 'WPF presentation namespace'
    Assert-True ($doc.DocumentElement.GetAttribute('xmlns:x') -eq 'http://schemas.microsoft.com/winfx/2006/xaml') 'x namespace'
    Assert-True (-not $doc.DocumentElement.HasAttribute('Class')) 'no x:Class'
}
$outside = [regex]::Replace($xamlText, '(?s)<ControlTemplate.*?</ControlTemplate>', '')
$names = @([regex]::Matches($outside, 'x:Name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
$dups = @($names | Group-Object | Where-Object { $_.Count -gt 1 })
Assert-True ($dups.Count -eq 0) ('no duplicate x:Name outside templates ' + (($dups | ForEach-Object { $_.Name }) -join ','))
$allNames = @{}
foreach ($n in [regex]::Matches($xamlText, 'x:Name="([^"]+)"')) { $allNames[$n.Groups[1].Value] = 1 }
$dash = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui-Dash.ps1'))
$calls = @()
foreach ($srcText in @($ui, $dash)) {
    $calls += @([regex]::Matches($srcText, 'FindName\(\s*[''"]([^''"]+)[''"]') | ForEach-Object { $_.Groups[1].Value })
}
$missing = @($calls | Sort-Object -Unique | Where-Object { -not $allNames.ContainsKey($_) })
Assert-True ($missing.Count -eq 0) ('every FindName target exists ' + ($missing -join ','))
$badRadius = @([regex]::Matches($xamlText, '<(Button|TextBox|Grid|ComboBox|CheckBox|ListBox|StackPanel|DockPanel|ScrollViewer)\b[^>]*\bCornerRadius\s*='))
Assert-True ($badRadius.Count -eq 0) 'no CornerRadius on controls that do not support it'
foreach ($need in @('PageHome', 'PageBudget', 'PageAdv', 'PageSafe', 'BtnNavBudget', 'BtnNavSafe', 'BtnPlay', 'BtnRollbackNow', 'BtnRestoreSel', 'LstBackups', 'TogCrashGuard', 'TogCpuAssist', 'PerfPanel', 'BarHomeCpu', 'BarHomeRam', 'BarHomeVram', 'LangSection', 'ChecklistSection', 'BtnLangLoad', 'BtnChangeFolder', 'BrandIcon', 'TxtPacingNote', 'TxtPerfChecklist', 'BtnPerfReset', 'BtnRecheck', 'TxtPlanProfile', 'TxtPlanVram', 'TxtPlanVramBig', 'TxtPlanVramPct', 'BarPlanVram', 'TxtPlanRam', 'TxtPlanRamBig', 'TxtPlanRamPct', 'BarPlanRam', 'TxtPlanCpu', 'TxtPlanCpuBig', 'TxtPlanCpuPct', 'BarPlanCpu', 'TxtPlanDeltas', 'TxtPlanStatus', 'TxtPlanAdvice', 'BtnBudgetReset', 'BtnCalibrate', 'WhatIfResolution', 'WhatIfScale', 'WhatIfFps', 'WhatIfAssist', 'BtnWhatIfClear', 'TxtPlanWhatIfNote', 'TxtLiveTitle', 'TxtBudgetLive', 'GuidePanel', 'BtnExportDiag', 'BtnMinReq', 'BtnSysChecklistNow', 'TxtSafeReason', 'TxtGuideNote', 'TxtHomePlanSummary', 'BudgetPlanCard', 'TxtBudgetNote', 'HomeProtagonistPanel', 'TxtHomeProtagonistLabel', 'TxtHomeProtagonistNote', 'BtnHomeLucia', 'BtnHomeMandy')) {
    Assert-True ($allNames.ContainsKey($need)) ("element " + $need)
}
# Home female-lead picker: present between the poster and Play, wired with TH/EN labels and ini persistence.
$iHomePoster = $ui.IndexOf('x:Name="HomePosterFrame"'); $iHomeProt = $ui.IndexOf('x:Name="HomeProtagonistPanel"'); $iHomePlayBtn = $ui.IndexOf('x:Name="BtnHomePlay"')
Assert-True ($iHomePoster -gt 0 -and $iHomeProt -gt $iHomePoster -and $iHomePlayBtn -gt $iHomeProt) 'Home protagonist picker sits between the poster and the Play button'
Assert-True ($ui -match "cfg\['protagonist'\] = 'lucia'" -and $ui -match "cfg\['protagonist'\] = 'mandy'" -and $ui -match "Save-Ini \`$cfg" -and $ui -match 'T ''home\.protagonist_lucia''' -and $ui -match 'T ''home\.protagonist_mandy''' -and $ui -match 'T ''home\.protagonist_note''') 'Home picker saves protagonist to the ini and updates TH/EN labels'
$mainPs = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.ps1'))
$defIniProt = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.default.ini'))
Assert-True ($mainPs -match "protagonist\s*=\s*'lucia'" -and $mainPs -match "protagonist[^\r\n]*notin @\('lucia', 'mandy'\)") 'LnwZaTH.ps1 declares and validates protagonist'
Assert-True ($mainPs -match 'Resolve-LnwProtagonistMod' -and $mainPs -match 'mandy-love\\winmm\.dll' -and $mainPs -match 'mandy-love\.asi' -and $mainPs -match 'protagonist-swap\.ini' -and $mainPs -match "mod = on" -and $mainPs -match "mod = off") 'launcher installs the Mandy Love mod as mods\mandy-love.asi and writes protagonist-swap.ini'
Assert-True ($mainPs -match 'protagonist = \$protMod\.Protagonist' -and $mainPs -match 'protagonist_applied = \$protMod\.Applied' -and $mainPs -match 'protagonist_mod = \$protMod\.Mod') 'launch.json records protagonist, protagonist_applied and protagonist_mod'
Assert-True ($defIniProt -match '(?m)^\s*protagonist\s*=\s*lucia\s*$') 'LnwZaTH.default.ini ships protagonist=lucia'
foreach ($langFile in @('lang\th.psd1', 'lang\en.psd1')) {
    $lt = [IO.File]::ReadAllText((Join-Path $repo $langFile))
    Assert-True ($lt -match "'home\.protagonist_label'" -and $lt -match "'home\.protagonist_lucia'" -and $lt -match "'home\.protagonist_mandy'" -and $lt -match "'home\.protagonist_note'") ("Home protagonist strings exist in " + $langFile)
}
# Estimate first, live status demoted below it, with clearly separated labels.
$iPlan = $ui.IndexOf('x:Name="BudgetPlanCard"'); $iExp = $ui.IndexOf('x:Name="ExpSection"'); $iLiveTitle = $ui.IndexOf('x:Name="TxtLiveTitle"'); $iLiveCards = $ui.IndexOf('x:Name="TxtBudCpu"'); $iTitle = $ui.IndexOf('x:Name="TxtBudgetTitle"')
Assert-True ($iTitle -gt 0 -and $iTitle -lt $iPlan) 'performance tab title comes before the estimate card'
Assert-True ($iPlan -gt 0 -and $iPlan -lt $iExp) 'estimate card is above the experience cards'
Assert-True ($iExp -lt $iLiveTitle -and $iLiveTitle -lt $iLiveCards) 'live status section is below the estimate and the experience cards'
Assert-True ($iPlan -lt $iLiveCards) 'estimate card comes before the live status cards'
Assert-True ($ui -match 'ประมาณการจากการตั้งค่าปัจจุบัน') 'estimate section label exists'
Assert-True ($ui -match 'สถานะเครื่องตอนนี้ \(ของจริง\)') 'live status label says it is the real current state'
Assert-True ($ui -match 'ไม่ใช่ประมาณการ') 'live status label says it is not the estimate'
Assert-True ($ui -match 'คาดว่าจะใช้ .*เพดาน .*เหลือ') 'estimate cards show used / cap / left'
Assert-True ($ui -match 'MinHeight="78"') 'live status cards are compact'
Assert-True ($ui -match 'Initialize-LnwDash') 'dashboard is initialised from Show-WpfLauncher'
Assert-True (([IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.ps1'))) -match 'LnwZaTH-Ui-Dash\.ps1') 'dashboard file is loaded'
# Crash guard toggle must not be labelled as the INI backup anymore.
Assert-True ($ui -match 'TxtCrashGuardLbl" Text="Crash Guard') 'crash guard toggle has the crash guard label'
Assert-True ($ui -notmatch 'TxtCrashGuardLbl" Text="[^"]*INI') 'crash guard toggle is not labelled as INI backup'
Assert-True ($ui -match 'DASHBOARD: ') 'dashboard init failure is logged'
# The FPS slider saves through a debounce timer, not on every ValueChanged.
Assert-True ($dash -match 'capSaveTimer') 'fps slider has a debounce timer'
Assert-True ($dash -match 'Background|BeginInvoke|\[powershell\]::Create\(\)') 'budget snapshot runs off the UI thread'
Assert-True ($dash -match 'Get-LnwBudgetEstimate') 'budget page uses the P2 estimate'
Assert-True ($dash -match 'Get-LnwLiveMachineSnapshot') 'live status uses the fallback snapshot reader'
Assert-True ($dash -match 'LnwZaTH-Live\.ps1') 'the background sampler loads the live module'
# Shared state: closures made with GetNewClosure have their own $script: scope, so no $script: state may be shared through them.
Assert-True ($dash -match '\$script:LnwDashState = @\{') 'dashboard keeps shared state in one hashtable'
Assert-True ($dash -notmatch '\$script:LnwDashControls') 'controls registry is not stored in closure-local $script: scope'
Assert-True ($dash -notmatch '\$script:LnwDashSync') 'sync flag is not stored in closure-local $script: scope'
Assert-True ($dash -notmatch '\$script:LnwDashRefreshSafe') 'refreshSafe is not stored in closure-local $script: scope'
Assert-True ($dash -notmatch '\$script:LnwBudgetAsync') 'async handle is not stored in closure-local $script: scope'
Assert-True ($dash -match '\$S\.Async' -and $dash -match '\$S\.Controls') 'closures use the shared state object'
# Every change path recalculates the budget estimate immediately:
$savePerfBlock = [regex]::Match($dash, '(?s)\$savePerf = \{.*?\n    \}\.GetNewClosure\(\)').Value
Assert-True ($savePerfBlock -match '& \$updatePlan') 'savePerf (all Pro Mode toggles/combos) recalculates the estimate'
Assert-True ($savePerfBlock -match '& \$updateNotes') 'savePerf refreshes pacing/checklist notes'
$sliderBlock = [regex]::Match($dash, '(?s)\$slider\.Add_ValueChanged\(\{.*?\}\.GetNewClosure\(\)\)').Value
Assert-True ($sliderBlock -match '& \$updatePlan') 'fps slider recalculates the estimate while dragging'
$assistBlock = [regex]::Match($dash, '(?s)\$assist\.Add_Click\(\{.*?\}\.GetNewClosure\(\)\)').Value
Assert-True ($assistBlock -match '& \$updatePlan') 'CPU assist toggle recalculates the estimate'
$dgpuBlock = [regex]::Match($dash, '(?s)\$dgpuSw\.Add_Click\(\{.*?\}\.GetNewClosure\(\)\)').Value
Assert-True ($dgpuBlock -match '& \$updatePlan') 'dGPU switch recalculates the estimate'
Assert-True ($dash -match 'TxtHomePlanSummary') 'home page shows the plan summary'
Assert-True ($dash -match 'FactorsText') 'estimate factors are shown in the UI'
Assert-True ($dash -match 'DeltasText') 'estimate deltas vs the model base are shown in the UI'
Assert-True ($dash -match 'TxtPlanVramBig' -and $dash -match 'TxtPlanRamBig' -and $dash -match 'TxtPlanCpuBig') 'estimate cards show the used / cap big numbers'
Assert-True ($dash -match 'TxtPlanVramPct' -and $dash -match 'BarPlanVram' -and $dash -match 'BarPlanRam' -and $dash -match 'BarPlanCpu') 'estimate cards have percent and bars'
Assert-True ($dash -match 'TxtPlanVram' -and $dash -match 'TxtPlanRam' -and $dash -match 'TxtPlanCpu' -and $dash -match 'TxtPlanStatus' -and $dash -match 'TxtPlanAdvice') 'budget card fields are all updated'
Assert-True ($dash -match 'TxtPlanDeltas' -and $dash -match 'TxtPlanProfile') 'profile and delta lines are updated'
Assert-True ($dash -match '\$S\.WhatIf' -and $dash -match 'WhatIfResolution' -and $dash -match 'WhatIfScale' -and $dash -match 'WhatIfFps' -and $dash -match 'WhatIfAssist') 'what-if selectors drive the estimate'
$whatIfBlock = [regex]::Match($dash, '(?s)\$setWhatIf = \{.*?\}\.GetNewClosure\(\)').Value
Assert-True ($whatIfBlock -match '\$S\.WhatIf' -and $whatIfBlock -match '& \$updatePlan') 'what-if updates the preview immediately'
Assert-True ($dash -match 'What-if เปิดอยู่') 'active what-if is labelled as not saved'
$homeIdx = $dash.IndexOf("TxtHomePlanSummary")
$homeSlice = if ($homeIdx -ge 0) { $dash.Substring($homeIdx, [math]::Min(1400, $dash.Length - $homeIdx)) } else { '' }
Assert-True ($homeSlice -match 'VramEstMB' -and $homeSlice -match 'VramCapMB' -and $homeSlice -match 'CpuPct' -and $homeSlice -match 'StatusText') 'home summary uses the same estimate values'
Assert-True ($ui -match 'LnwDashState\.UpdatePlan') 'refreshMain (experience cards, Advanced, language) recalculates the estimate'
Assert-True ($ui -match 'LnwDashState\.ClearWhatIf') 'a saved change clears the what-if preview'
Assert-True ($ui -match 'TxtHomePlanSummary') 'home summary element exists in the XAML'
Assert-True ($dash -match 'LastError') 'live reader errors are surfaced instead of a silent "-"'
Assert-True ($dash -match 'Restore-LnwPerfChanges -OnlyGameExit') 'game DVR toggle-off restores pending changes'
Assert-True ($dash -match 'Get-LnwPerfChecklistLines') 'Pro Mode shows the read-only checklist'
Assert-True ($dash -match 'Export-LnwDiagnostics') 'diagnostics export is wired'
Assert-True ($dash -match 'Reset-LnwPerfKeys') 'reset button uses Reset-LnwPerfKeys'
Assert-True ($dash -match 'Get-LnwGuideItems') 'guide items are rendered'

# Every [perf] control writes a real key.
. (Join-Path $repo 'LnwZaTH-Safety.ps1')
. (Join-Path $repo 'LnwZaTH-Perf.ps1')
$bound = @([regex]::Matches($dash, "'(affinity_mode|cpu_priority|dgpu_preference|power_plan_mode|frame_pacing_owner|game_dvr|sha_cache_enabled|perf_ab|power_throttling|launch_log|perf_profile|fps_cap)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
foreach ($key in @('affinity_mode', 'dgpu_preference', 'power_plan_mode', 'frame_pacing_owner', 'game_dvr', 'sha_cache_enabled', 'perf_ab', 'fps_cap')) {
    Assert-True ($key -in $bound) ("Pro Mode binds " + $key)
    Assert-True ($script:LnwPerfDefaults.Contains($key) -or $key -eq 'cpu_priority') ("key exists " + $key)
}
Assert-True ($dash -match 'Invoke-LnwZaTHPerfRollback') 'rollback button uses Invoke-LnwZaTHPerfRollback'
Assert-True ($dash -match 'Restore-LnwIni') 'restore selected ini is wired'
Assert-True ($dash -match 'Reset-LnwCrashGuard') 'reset safe mode is wired'
Assert-True ($dash -match '\$timer\.Stop\(\)') 'budget timer stops'

# Units
. (Join-Path $repo 'LnwZaTH-Ui-Dash.ps1')
$snap = @{ CpuPct = 58; RamUsedGB = 11.4; RamTotalGB = 32; VramUsedGB = 6.8; VramTotalGB = 12; CpuGHz = 2.9; Cores = 6 }
$txt = Get-LnwBudgetTexts $snap $true
Assert-True ($txt.Ram -eq '11.4 / 32.0 GB') ('RAM in GB: ' + $txt.Ram)
Assert-True ($txt.Vram -eq '6.8 / 12.0 GB') ('VRAM in GB: ' + $txt.Vram)
Assert-True ($txt.Cpu -like '58%*6 *' -and $txt.Cpu -like '*2.9 GHz*') ('CPU % with cores and GHz: ' + $txt.Cpu)
Assert-True ($txt.Ram -notmatch 'MB' -and $txt.Vram -notmatch 'MB') 'no MB in memory readouts'
$snap2 = @{ CpuPct = $null; RamUsedGB = $null; RamTotalGB = 16; VramUsedGB = $null; VramTotalGB = $null; CpuGHz = $null; Cores = 4 }
$txt2 = Get-LnwBudgetTexts $snap2 $false
Assert-True ($txt2.Cpu -eq '-' -and $txt2.Ram -eq '16.0 GB' -and $txt2.Vram -eq '-') 'missing counters show - or total only'

Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
