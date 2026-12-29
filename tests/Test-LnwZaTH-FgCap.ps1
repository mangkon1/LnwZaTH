<#
  Tests for the FPS cap + frame-generation mode matrix (28-29 Dec 2026):
  unlimited cap = title frame_rate 240, PS5 default = unlimited + DLSS FG 2x + Reflex Boost (3x-6x stay
  selectable through the built-in MFG Unlocker on RTX 40), fallbacks (2x / MVFG / FSR) when the unlocker
  is off or unsupported, frame pacing owner with Reflex, and the launcher UI/ini wiring.
    powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-LnwZaTH-FgCap.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-fgcap-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp | Out-Null
$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}
$lang = Join-Path $repo 'lang\LnwZaTH-Lang.ps1'
. $lang
[void](Set-LnwLanguage 'th')

$src = Join-Path $repo 'LnwZaTH.ps1'
$errs = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$errs)
if ($errs.Count -gt 0) { throw ('LnwZaTH.ps1 parse errors: ' + $errs.Count) }
$srcText = [IO.File]::ReadAllText($src)
$wantVars = @('FrameRateSteps', 'BaseSteps', 'FrameGens')
foreach ($st in $ast.EndBlock.Statements) {
    if ($st -is [System.Management.Automation.Language.AssignmentStatementAst] -and $st.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
        if ($wantVars -contains $st.Left.VariablePath.UserPath) { Invoke-Expression $st.Extent.Text }
    }
}
$wantFuncs = @('Get-Base', 'Get-SteadyBase', 'Get-FpsPlan', 'Get-AssistPlan')
$have = @{}
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
    if ($wantFuncs -contains $f.Name -and -not $have.ContainsKey($f.Name)) { $have[$f.Name] = $true; Invoke-Expression $f.Extent.Text }
}
foreach ($fn in $wantFuncs) { if (-not $have.ContainsKey($fn)) { throw ('function not found in LnwZaTH.ps1: ' + $fn) } }
$Root = $repo
function Test-DlssDll { return $true }
function Test-DlssFgDll { return $true }
function Get-LastVerdict { return $null }

$gpuAda = @{ Name = 'NVIDIA GeForce RTX 4070'; Vendor = 'nvidia'; Arch = 'ada'; IsNvidia = $true; IsAmd = $false; Tier = 'supported'; VramGB = 12; RefreshHz = 60; ScreenH = 1080; Driver = '32' }
$gpu30 = @{ Name = 'RTX 3080'; Vendor = 'nvidia'; Arch = 'ampere'; IsNvidia = $true; IsAmd = $false; Tier = 'supported'; VramGB = 10; RefreshHz = 60; ScreenH = 1080; Driver = '32' }
$gpuAmd = @{ Name = 'RX 9070 XT'; Vendor = 'amd'; Arch = 'rdna4'; IsNvidia = $false; IsAmd = $true; Tier = 'supported'; VramGB = 16; RefreshHz = 60; ScreenH = 1080; Driver = '32' }
$script:gpu = $gpuAda

# ---- registration / config wiring
Assert-True (($FrameGens -join ',') -eq 'auto,off,2x,3x,4x,5x,6x') ('FrameGens lists auto/off/2x-6x (' + ($FrameGens -join ',') + ')')
Assert-True ($srcText -match "ValidateSet\('auto', 'off', '2x', '3x', '4x', '5x', '6x'\)") 'CLI -FrameGen accepts 5x and 6x'
Assert-True ($srcText -match "mfg_unlocker = 'auto'" -and $srcText -match "LARP_MFG_UNLOCKER" -and $srcText -match "if \(\`$mfgEnv\) \{ \`$envs\['LARP_MFG_UNLOCKER'\] = '1' \}") 'launcher has mfg_unlocker ini key and LARP_MFG_UNLOCKER env wiring'
$defIni = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.default.ini'))
Assert-True ($defIni -match '(?m)^\s*mfg_unlocker\s*=\s*auto\s*$') 'LnwZaTH.default.ini ships mfg_unlocker=auto'
Assert-True ($srcText -match "if \(\`$exp -eq 'ps5_fidelity30'\) \{ \`$v\.frame_generation = '2x'; \`$v\.fg_engine = 'dlss' \}") 'PS5 experience default is DLSS FG 2x'
Assert-True ($srcText -match "if \(\`$maxFps -eq 'unlimited'\) \{ return \`$null \}") 'Get-AssistPlan never turns an unlimited cap into a finite 30/60 cap'
$assistTest = @{ Active = $true; Base = 30 }
$script:gpu = $gpuAda
$apUnl = Get-AssistPlan $assistTest 'unlimited' 'framegen' '2x' 'dlss' 'rtx4070-12-balanced'
Assert-True ($null -eq $apUnl) 'assist plan returns null for unlimited + 2x'
$apFin = Get-AssistPlan $assistTest '60' 'framegen' '2x' 'dlss' 'rtx4070-12-balanced'
Assert-True ($null -ne $apFin -and [string]$apFin.FrameRate -eq '30' -and $apFin.FrameGen -eq '2x') 'assist plan still targets 30 + 2x for a finite 60 cap'
$apUnlOff = Get-AssistPlan $assistTest 'unlimited' 'framegen' 'off' 'dlss' 'rtx4070-12-balanced'
Assert-True ($null -eq $apUnlOff) 'assist plan leaves unlimited + FG off alone'

# ---- matrix: unlimited cap (title frame_rate 240 -> no 15 FPS lock when FG is on)
function Plan([string]$fps, [string]$fg, [string]$eng, [bool]$mfg, $gpu = $gpuAda) {
    $script:gpu = $gpu
    return (Get-FpsPlan $fps 'framegen' $fg $eng 'rtx4070-12-balanced' $mfg)
}
$p = Plan 'unlimited' 'off' 'auto' $false
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq 'off' -and $p.Multiplier -eq 1) ('unlimited + off -> title frame_rate 240, no FG (' + $p.FrameRate + ' / ' + $p.FrameGen + ')')
$p = Plan 'unlimited' '2x' 'dlss' $false
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '2x' -and $p.Generator -eq 'dlss') ('unlimited + 2x DLSS, no unlocker -> 240 / 2x / dlss (' + $p.FrameRate + ' / ' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '3x' 'dlss' $true
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '3x' -and $p.Multiplier -eq 3 -and $p.Generator -eq 'dlss') ('unlimited + 3x DLSS with MFG unlocker -> 240 / 3x / dlss (' + $p.FrameRate + ' / ' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '4x' 'dlss' $true
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '4x' -and $p.Multiplier -eq 4 -and $p.Generator -eq 'dlss') ('unlimited + 4x DLSS with MFG unlocker -> 240 / 4x / dlss (' + $p.FrameRate + ' / ' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '5x' 'dlss' $true
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '5x' -and $p.Generator -eq 'dlss') 'unlimited + 5x DLSS with MFG unlocker -> 5x dlss'
$p = Plan 'unlimited' '6x' 'auto' $true
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '6x' -and $p.Multiplier -eq 6 -and $p.Generator -eq 'dlss') ('unlimited + 6x auto with MFG unlocker -> 240 / 6x / dlss (' + $p.FrameRate + ' / ' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '4x' 'dlss' $false
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '2x' -and $p.Generator -eq 'dlss') ('MFG unlocker off: DLSS 4x clamps to 2x (' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '3x' 'auto' $false
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '3x' -and $p.Generator -eq 'mvfg') ('MFG unlocker off + auto: 3x falls back to MVFG (' + $p.FrameGen + ' / ' + $p.Generator + ')')
Assert-True ($p.Summary -match 'MVFG' -and $p.Summary -match '3x' -and $p.Summary -notmatch '240 FPS') ('unlimited FG summary has no numeric cap (' + $p.Summary + ')')

# ---- finite caps keep their numeric plan; FG targets the base under the cap
$p = Plan '60' 'off' 'auto' $false
Assert-True ([string]$p.FrameRate -eq '60' -and $p.FrameGen -eq 'off') ('cap 60 + off -> title frame_rate 60 (' + $p.FrameRate + ')')
$p = Plan '30' 'off' 'auto' $false
Assert-True ([string]$p.FrameRate -eq '30' -and $p.FrameGen -eq 'off') ('cap 30 + off -> title frame_rate 30 (' + $p.FrameRate + ')')
$p = Plan '60' '3x' 'dlss' $true
Assert-True ([string]$p.FrameRate -eq '30' -and $p.FrameGen -eq '3x' -and $p.Generator -eq 'dlss') ('cap 60 + 3x DLSS -> base 30, 3x dlss (' + $p.FrameRate + ' / ' + $p.FrameGen + ' / ' + $p.Generator + ')')

# ---- other cards
$p = Plan 'unlimited' '3x' 'dlss' $true $gpu30
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '2x' -and $p.Generator -eq 'fsr') ('RTX 30: no DLSS FG; 3x clamps to 2x FSR (' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '3x' 'auto' $true $gpuAmd
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '3x' -and $p.Generator -eq 'mvfg') ('AMD: 3x auto -> MVFG (' + $p.FrameGen + ' / ' + $p.Generator + ')')
$p = Plan 'unlimited' '4x' 'dlss' $true $gpuAmd
Assert-True ([string]$p.FrameRate -eq '240' -and $p.FrameGen -eq '2x' -and $p.Generator -eq 'fsr') ('AMD: DLSS 4x clamps to 2x FSR (' + $p.FrameGen + ' / ' + $p.Generator + ')')

# ---- frame pacing owner: Reflex owns pacing when no launcher cap is set (no overlap)
. (Join-Path $repo 'LnwZaTH-Perf.ps1') 2>$null
$script:LnwPerfRoot = $tmp
$o = Get-LnwFramePacingOwner @{ frame_pacing_owner = 'auto'; fps_cap = '0' } @{ reflex = 'boost'; no_tearing = '0' } $gpuAda
Assert-True ($o.Owner -eq 'reflex' -and (-not $o.ApplyLauncherCap) -and $o.Cap -eq 0 -and @($o.Notes).Count -eq 0) ('auto pacing + Reflex Boost + no cap -> owner reflex, launcher cap off (' + $o.Owner + ' / notes=' + @($o.Notes).Count + ')')
$o = Get-LnwFramePacingOwner @{ frame_pacing_owner = 'auto'; fps_cap = '0' } @{ reflex = 'off'; no_tearing = '0' } $gpuAda
Assert-True ($o.Owner -eq 'none' -and (-not $o.ApplyLauncherCap)) 'auto pacing + Reflex off + no cap -> none (no launcher cap)'
$o = Get-LnwFramePacingOwner @{ frame_pacing_owner = 'cap'; fps_cap = '60' } @{ reflex = 'off'; no_tearing = '0' } $gpuAda
Assert-True ($o.Owner -eq 'cap' -and $o.ApplyLauncherCap -and $o.Cap -eq 60) 'explicit cap owner still applies LARP_FRAME_RATE=60'
$o = Get-LnwFramePacingOwner @{ frame_pacing_owner = 'auto'; fps_cap = '30' } @{ reflex = 'boost'; no_tearing = '0' } $gpuAda
Assert-True ($o.Owner -eq 'reflex' -and (-not $o.ApplyLauncherCap) -and (@($o.Notes) -join ' ') -match 'overlap') 'cap 30 + Reflex Boost is flagged as overlap and the launcher cap is not applied'

# ---- UI wiring: Pro Mode combos and Advanced 5x/6x
$dash = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Ui-Dash.ps1'))
Assert-True ($dash -match "'frame_generation' @\('off', 'auto', '2x', '3x', '4x', '5x', '6x'\)" -and $dash -match "'mfg_unlocker' @\('auto', 'on', 'off'\)" -and $dash -match "'reflex' @\('boost', 'on', 'off'\)") 'Pro Mode has frame_generation, mfg_unlocker and reflex combos (TH/EN)'
Assert-True ($dash -match 'latency' -and $dash -match 'MFG Unlocker') 'Pro Mode notes warn about latency and the MFG Unlocker'
Assert-True ($srcText -match "'2x', '3x', '4x', '5x', '6x'\)" -and $srcText -match "K = @\('fg.auto', 'fg.off', '2x', '3x', '4x', '5x', '6x'\)") 'Advanced tab frame generation combo offers 2x-6x'

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
