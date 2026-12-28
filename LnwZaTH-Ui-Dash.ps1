<#
  LnwZaTH dashboard shell: sidebar tabs, live hardware readings (sampled off the UI thread),
  the P2 budget estimate (recalculated on every setting change), Pro Mode [perf] controls (P1),
  safe mode / backup / rollback, the P5 guide and diagnostics export.
  Dot-sourced by LnwZaTH.ps1 after LnwZaTH-Ui.ps1.

  State shared between closures lives in ONE hashtable ($script:LnwDashState): scriptblocks made with
  GetNewClosure() get their own $script: scope, so $script: variables are NOT shared between them.
#>

function Format-LnwGb([double]$gb) {
    return ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', $gb))
}

# Synchronous snapshot (kept for tools/tests). Live data uses LnwZaTH-Live.ps1 with fallbacks + logging.
function Get-LnwBudgetSnapshot($gpu, $cpuInfo) {
    if (Get-Command Get-LnwLiveMachineSnapshot -ErrorAction SilentlyContinue) { return (Get-LnwLiveMachineSnapshot $gpu $cpuInfo) }
    $snap = @{ CpuPct = $null; RamUsedGB = $null; RamTotalGB = $null; VramUsedGB = $null; VramTotalGB = $null; CpuGHz = $null; Cores = 0; CpuSource = ''; VramSource = ''; Errors = @() }
    if ($cpuInfo) { $snap.Cores = [int]$cpuInfo.Cores }
    try {
        $load = (Get-CimInstance Win32_Processor -ErrorAction Stop | Measure-Object -Property LoadPercentage -Average).Average
        if ($null -ne $load) { $snap.CpuPct = [math]::Round([double]$load) }
    } catch { }
    try {
        $mhz = (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).CurrentClockSpeed
        if ($mhz) { $snap.CpuGHz = [math]::Round([double]$mhz / 1000.0, 1) }
    } catch { }
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $totalKb = [double]$os.TotalVisibleMemorySize; $freeKb = [double]$os.FreePhysicalMemory
        if ($totalKb -gt 0) { $snap.RamTotalGB = $totalKb / 1MB; $snap.RamUsedGB = ($totalKb - $freeKb) / 1MB }
    } catch { }
    if ($null -eq $snap.RamTotalGB -and $cpuInfo -and $cpuInfo.RamGB) { $snap.RamTotalGB = [double]$cpuInfo.RamGB }
    if ($gpu -and $gpu.VramGB) { $snap.VramTotalGB = [double]$gpu.VramGB }
    try {
        $samples = (Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage' -ErrorAction Stop).CounterSamples
        $bytes = ($samples | Measure-Object -Property CookedValue -Sum).Sum
        if ($null -ne $bytes) { $snap.VramUsedGB = [double]$bytes / 1GB }
    } catch { }
    return $snap
}

function Get-LnwBudgetTexts($snap, [bool]$thai) {
    $coreWord = if ($thai) { 'คอร์' } else { 'cores' }
    $out = @{ Cpu = '-'; CpuSub = ''; CpuPct = 0; Ram = '-'; RamSub = ''; RamPct = 0; Vram = '-'; VramSub = ''; VramPct = 0 }
    if ($snap -and $null -ne $snap.CpuPct) {
        $out.CpuPct = [double]$snap.CpuPct
        $ctx = @()
        if ($snap.Cores) { $ctx += ('{0} {1}' -f $snap.Cores, $coreWord) }
        if ($snap.CpuGHz) { $ctx += ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0} GHz', [double]$snap.CpuGHz)) }
        $out.Cpu = ('{0}%' -f [int]$snap.CpuPct) + $(if ($ctx.Count) { ' • ' + ($ctx -join ' • ') } else { '' })
        $out.CpuSub = if ($thai) { 'การใช้งาน CPU ตอนนี้' } else { 'CPU load now' }
    }
    if ($snap -and $null -ne $snap.RamUsedGB -and $snap.RamTotalGB) {
        $pct = [math]::Round(100.0 * $snap.RamUsedGB / $snap.RamTotalGB)
        $out.RamPct = $pct
        $out.Ram = ('{0} / {1} GB' -f (Format-LnwGb $snap.RamUsedGB), (Format-LnwGb $snap.RamTotalGB))
        $out.RamSub = if ($thai) { 'ใช้งาน: {0}%' -f $pct } else { 'used: {0}%' -f $pct }
    } elseif ($snap -and $snap.RamTotalGB) {
        $out.Ram = ('{0} GB' -f (Format-LnwGb $snap.RamTotalGB))
        $out.RamSub = if ($thai) { 'อ่านการใช้งาน RAM ไม่ได้' } else { 'usage not readable' }
    }
    if ($snap -and $null -ne $snap.VramUsedGB -and $snap.VramTotalGB) {
        $pct = [math]::Round(100.0 * $snap.VramUsedGB / $snap.VramTotalGB)
        $out.VramPct = $pct
        $out.Vram = ('{0} / {1} GB' -f (Format-LnwGb $snap.VramUsedGB), (Format-LnwGb $snap.VramTotalGB))
        $out.VramSub = if ($thai) { 'ใช้งาน: {0}%' -f $pct } else { 'used: {0}%' -f $pct }
    } elseif ($snap -and $snap.VramTotalGB) {
        $out.Vram = ('{0} GB' -f (Format-LnwGb $snap.VramTotalGB))
        $out.VramSub = if ($thai) { 'อ่านการใช้งาน VRAM ไม่ได้ แสดงแค่ขนาดการ์ด' } else { 'card size (usage not readable)' }
    }
    return $out
}

# Rollback used by the Safety page: system changes made by [perf], recorded before they were made.
function Invoke-LnwZaTHPerfRollback {
    return (Restore-LnwPerfChanges -why 'ui-rollback')
}

function New-LnwPerfRow([string]$title, [string]$note, $control) {
    $card = New-Object System.Windows.Controls.Border
    $card.Background = New-WpfBrush '#D8190E2B'
    $card.BorderBrush = New-WpfBrush '#3D2460'
    $card.BorderThickness = New-Object System.Windows.Thickness(1)
    $card.CornerRadius = New-Object System.Windows.CornerRadius(12)
    $card.Padding = New-Object System.Windows.Thickness(14, 10, 14, 10)
    $card.Margin = New-Object System.Windows.Thickness(0, 0, 10, 10)
    $grid = New-Object System.Windows.Controls.Grid
    $colA = New-Object System.Windows.Controls.ColumnDefinition
    $colB = New-Object System.Windows.Controls.ColumnDefinition
    $colB.Width = [System.Windows.GridLength]::Auto
    [void]$grid.ColumnDefinitions.Add($colA); [void]$grid.ColumnDefinitions.Add($colB)
    $texts = New-Object System.Windows.Controls.StackPanel
    $texts.VerticalAlignment = 'Center'; $texts.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = $title; $tb.FontSize = 13.5; $tb.FontWeight = 'SemiBold'; $tb.Foreground = New-WpfBrush '#FFF7ED'; $tb.TextWrapping = 'Wrap'
    $nb = New-Object System.Windows.Controls.TextBlock
    $nb.Text = $note; $nb.FontSize = 11.5; $nb.Foreground = New-WpfBrush '#C4B5D6'; $nb.TextWrapping = 'Wrap'; $nb.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
    [void]$texts.Children.Add($tb); [void]$texts.Children.Add($nb)
    [System.Windows.Controls.Grid]::SetColumn($control, 1)
    $control.VerticalAlignment = 'Center'
    [void]$grid.Children.Add($texts); [void]$grid.Children.Add($control)
    $card.Child = $grid
    return $card
}

function New-LnwCombo([string[]]$items, [double]$width = 170) {
    $combo = New-Object System.Windows.Controls.ComboBox
    $combo.Width = $width; $combo.Height = 30
    foreach ($item in $items) { [void]$combo.Items.Add($item) }
    return $combo
}

function Initialize-LnwDash($win, $cfg, $gpu, [scriptblock]$refreshMain) {
    $thai = ((Get-LnwLanguage) -eq 'th')
    $cpuInfo = $Cpu
    $liveRoot = $Root
    # Shared state for every closure (see header): GetNewClosure gives each scriptblock its own $script: scope.
    $script:LnwDashState = @{
        Page = 'home'; Controls = @{}; Sync = $false
        UpdatePlan = $null; UpdateNotes = $null; RefreshSafe = $null; ShowPage = $null
        Async = $null; AsyncPower = $null; AsyncStart = $null; Last = $null; LastError = ''; LastPlan = $null
        LiveScript = ''
    }
    $S = $script:LnwDashState

    $pages = @{
        home   = $win.FindName('PageHome')
        budget = $win.FindName('PageBudget')
        adv    = $win.FindName('PageAdv')
        safe   = $win.FindName('PageSafe')
    }
    $navs = @{
        home   = $win.FindName('BtnNavPlay')
        budget = $win.FindName('BtnNavBudget')
        adv    = $win.FindName('BtnNavAdv')
        safe   = $win.FindName('BtnNavSafe')
    }
    $showPage = {
        param([string]$page)
        $S.Page = $page
        foreach ($key in $pages.Keys) {
            $pages[$key].Visibility = if ($key -eq $page) { 'Visible' } else { 'Collapsed' }
            if ($key -eq $page) {
                $navs[$key].Background = New-WpfBrush '#3A1530'
                $navs[$key].Foreground = New-WpfBrush '#EC4899'
            } else {
                $navs[$key].Background = [System.Windows.Media.Brushes]::Transparent
                $navs[$key].Foreground = New-WpfBrush '#C4B5D6'
            }
        }
        if ($page -eq 'safe' -and $S.RefreshSafe) { & $S.RefreshSafe }
        $ctaBar = $win.FindName('CtaBar')
        if ($ctaBar) { $ctaBar.Visibility = if ($page -eq 'home') { 'Collapsed' } else { 'Visible' } }
    }.GetNewClosure()
    $navs.home.Add_Click({ & $showPage 'home' }.GetNewClosure())
    $navs.budget.Add_Click({ & $showPage 'budget' }.GetNewClosure())
    $navs.adv.Add_Click({ & $showPage 'adv' }.GetNewClosure())
    $navs.safe.Add_Click({ & $showPage 'safe' }.GetNewClosure())
    $win.FindName('FootSafeBadge').Add_MouseLeftButtonUp({ & $showPage 'safe' }.GetNewClosure())
    & $showPage 'home'
    $S.ShowPage = $showPage

    # ---------------- ESTIMATE for the current settings (primary): what-if + instant recalc
    $S.WhatIf = @{}
    $updatePlan = {
        param($overrides = @{})
        try {
            $ov = @{}
            if ($S.WhatIf) { foreach ($wk in @($S.WhatIf.Keys)) { $ov[$wk] = $S.WhatIf[$wk] } }
            if ($overrides) { foreach ($ok in @($overrides.Keys)) { $ov[$ok] = $overrides[$ok] } }
            $be = Get-LnwBudgetEstimate $cfg $gpu $cpuInfo $ov
            $S.LastPlan = $be
            $inv = [Globalization.CultureInfo]::InvariantCulture
            $fmtGb1 = { param($mb) [string]::Format($inv, '{0:0.0}', $mb / 1024.0) }
            $fmtGb2 = { param($mb) [string]::Format($inv, '{0:0.00}', $mb / 1024.0) }
            $col = if ($be.Status -eq 'ok') { '#10B981' } elseif ($be.Status -eq 'low') { '#FBBF24' } else { '#F43F5E' }
            $barCol = { param($pct) if ($pct -gt 90) { '#F43F5E' } elseif ($pct -gt 75) { '#FBBF24' } else { '#10B981' } }
            $vLeftTxt = if ($be.VramLeftMB -ge 0) { 'เหลือ ' + (& $fmtGb1 $be.VramLeftMB) + ' GB' } else { 'เกินเพดาน ' + (& $fmtGb1 ([math]::Abs($be.VramLeftMB))) + ' GB' }
            $rLeftTxt = if ($be.RamLeftMB -ge 0) { 'เหลือ ' + (& $fmtGb1 $be.RamLeftMB) + ' GB' } else { 'เกินเพดาน ' + (& $fmtGb1 ([math]::Abs($be.RamLeftMB))) + ' GB' }
            $cLeftTxt = if ($be.CpuLeft -ge 0) { 'เหลือ ' + [string]$be.CpuLeft + ' แต้ม' } else { 'เกินเพดาน ' + [string][math]::Abs($be.CpuLeft) + ' แต้ม' }
            # VRAM card
            $win.FindName('TxtPlanVramBig').Text = $(if ($be.VramCapMB -gt 0) { '{0} / {1} GB' -f (& $fmtGb2 $be.VramEstMB), (& $fmtGb1 $be.VramCapMB) } else { (& $fmtGb2 $be.VramEstMB) + ' GB' })
            $win.FindName('TxtPlanVramPct').Text = ('{0}%' -f $be.VramPct)
            $vHalf = [math]::Round(($be.VramHiMB - $be.VramLoMB) / 2.0 / 1024.0, 2)
            $win.FindName('TxtPlanVram').Text = ('คาดว่าจะใช้ {0} GB / เพดาน {1} GB / {2}  (±{3} GB: {4}–{5} GB)' -f (& $fmtGb2 $be.VramEstMB), (& $fmtGb1 $be.VramCapMB), $vLeftTxt, (& $fmtGb2 ([double]$vHalf * 1024.0)), (& $fmtGb1 $be.VramLoMB), (& $fmtGb1 $be.VramHiMB))
            $win.FindName('BarPlanVram').Value = [math]::Min(100.0, [math]::Max(0.0, [double]$be.VramPct))
            $win.FindName('BarPlanVram').Foreground = New-WpfBrush (& $barCol ([double]$be.VramPct))
            # RAM card
            $win.FindName('TxtPlanRamBig').Text = $(if ($be.RamCapMB -gt 0) { '{0} / {1} GB' -f (& $fmtGb1 $be.RamEstMB), (& $fmtGb1 $be.RamCapMB) } else { (& $fmtGb1 $be.RamEstMB) + ' GB' })
            $win.FindName('TxtPlanRamPct').Text = ('{0}%' -f $be.RamPct)
            $rHalf = [math]::Round(($be.RamHiMB - $be.RamLoMB) / 2.0 / 1024.0, 2)
            $win.FindName('TxtPlanRam').Text = ('คาดว่าจะใช้ {0} GB / เพดาน {1} GB / {2}  (±{3} GB: {4}–{5} GB)' -f (& $fmtGb1 $be.RamEstMB), (& $fmtGb1 $be.RamCapMB), $rLeftTxt, (& $fmtGb2 ([double]$rHalf * 1024.0)), (& $fmtGb1 $be.RamLoMB), (& $fmtGb1 $be.RamHiMB))
            $win.FindName('BarPlanRam').Value = [math]::Min(100.0, [math]::Max(0.0, [double]$be.RamPct))
            $win.FindName('BarPlanRam').Foreground = New-WpfBrush (& $barCol ([double]$be.RamPct))
            # CPU card
            $win.FindName('TxtPlanCpuBig').Text = ('{0} / {1}' -f [math]::Round([double]$be.CpuEst, 1), [math]::Round([double]$be.CpuCap, 1))
            $win.FindName('TxtPlanCpuPct').Text = ('{0}%' -f $be.CpuPct)
            $cHalf = [math]::Round(($be.CpuHi - $be.CpuLo) / 2.0, 1)
            $win.FindName('TxtPlanCpu').Text = ('คาดว่าจะใช้ {0} / เพดาน {1} แต้ม / {2}  (±{3}: {4}–{5} แต้ม, ภาระ CPU โดยประมาณ)' -f [math]::Round([double]$be.CpuEst, 1), [math]::Round([double]$be.CpuCap, 1), $cLeftTxt, $cHalf, [math]::Round([double]$be.CpuLo, 1), [math]::Round([double]$be.CpuHi, 1))
            $win.FindName('BarPlanCpu').Value = [math]::Min(100.0, [math]::Max(0.0, [double]$be.CpuPct))
            $win.FindName('BarPlanCpu').Foreground = New-WpfBrush (& $barCol ([double]$be.CpuPct))
            $st = $win.FindName('TxtPlanStatus')
            $st.Text = ('สถานะ: ' + $be.StatusText + ' (ใช้สูงสุด ' + [string]$be.WorstPct + '% ของเพดาน' + $(if ($be.Calibrated) { ' • calibrated' } else { ' • ยังไม่ calibrate' }) + ')')
            $st.Foreground = New-WpfBrush $col
            $win.FindName('TxtPlanAdvice').Text = ('คำแนะนำ: ' + ($be.Recommendations -join ' | '))
            $win.FindName('TxtPlanProfile').Text = ('ประเมินจาก: ' + $be.FactorsText)
            $win.FindName('TxtPlanDeltas').Text = ('ผลต่างจากค่าฐานของโมเดล: ' + $(if ($be.DeltasText) { $be.DeltasText } else { 'ไม่มีการเปลี่ยนแปลง' }))
            $wiNote = ''
            if ($S.WhatIf -and @($S.WhatIf.Keys).Count -gt 0) {
                $wiParts = @(); foreach ($wk in @($S.WhatIf.Keys | Sort-Object)) { $wiParts += ($wk + '=' + [string]$S.WhatIf[$wk]) }
                $wiNote = 'What-if เปิดอยู่ (ยังไม่บันทึก): ' + ($wiParts -join ', ') + ' — กด "ล้าง What-if" เพื่อกลับไปใช้ค่าที่บันทึก'
            }
            $win.FindName('TxtPlanWhatIfNote').Text = $wiNote
            $homeSum = $win.FindName('TxtHomePlanSummary')
            if ($homeSum) {
                $homeSum.Text = ('ประมาณการ (สเปคเครื่องนี้): VRAM {0} GB / {1} GB ({2}%) • RAM {3} GB / {4} GB • CPU {5}% • สถานะ: {6}' -f (& $fmtGb2 $be.VramEstMB), (& $fmtGb1 $be.VramCapMB), $be.VramPct, (& $fmtGb1 $be.RamEstMB), (& $fmtGb1 $be.RamCapMB), $be.CpuPct, $be.StatusText)
                $homeSum.Foreground = New-WpfBrush $col
            }
        } catch {
            try { if (Get-Command Write-LnwLiveLog -ErrorAction SilentlyContinue) { Write-LnwLiveLog ('budget estimate failed: ' + $_.Exception.Message) } } catch { }
        }
    }.GetNewClosure()
    $S.UpdatePlan = $updatePlan

    # What-if selectors (preview only; nothing is saved to the ini)
    $wiRes = $win.FindName('WhatIfResolution'); foreach ($x in @('resolution: ตามค่า', '1080p', '1440p', '4k')) { [void]$wiRes.Items.Add($x) }; $wiRes.SelectedIndex = 0
    $wiScale = $win.FindName('WhatIfScale'); foreach ($x in @('scale: ตามค่า', '100%', '77%', '67%', '58%', '50%')) { [void]$wiScale.Items.Add($x) }; $wiScale.SelectedIndex = 0
    $wiFps = $win.FindName('WhatIfFps'); foreach ($x in @('fps: ตามค่า', '30', '45', '60', '90', '120')) { [void]$wiFps.Items.Add($x) }; $wiFps.SelectedIndex = 0
    $wiAssist = $win.FindName('WhatIfAssist'); foreach ($x in @('cpu_assist: ตามค่า', 'เปิด on', 'ปิด off')) { [void]$wiAssist.Items.Add($x) }; $wiAssist.SelectedIndex = 0
    $setWhatIf = {
        param([string]$key, $combo, [string[]]$values)
        if ($S.Sync) { return }
        $idx = [int]$combo.SelectedIndex
        if ($idx -le 0) { $S.WhatIf.Remove($key) }
        else { $S.WhatIf[$key] = [string]$values[$idx - 1] }
        & $updatePlan @{}
    }.GetNewClosure()
    $wiRes.Add_SelectionChanged({ & $setWhatIf 'resolution' $wiRes @('1080p', '1440p', '4k') }.GetNewClosure())
    $wiScale.Add_SelectionChanged({ & $setWhatIf 'resolution_scale' $wiScale @('100', '77', '67', '58', '50') }.GetNewClosure())
    $wiFps.Add_SelectionChanged({ & $setWhatIf 'fps_cap' $wiFps @('30', '45', '60', '90', '120') }.GetNewClosure())
    $wiAssist.Add_SelectionChanged({ & $setWhatIf 'cpu_assist' $wiAssist @('on', 'off') }.GetNewClosure())
    $S.ClearWhatIf = {
        if (@($S.WhatIf.Keys).Count -eq 0) { return }
        $S.WhatIf = @{}
        $S.Sync = $true
        try { $wiRes.SelectedIndex = 0; $wiScale.SelectedIndex = 0; $wiFps.SelectedIndex = 0; $wiAssist.SelectedIndex = 0 } finally { $S.Sync = $false }
    }.GetNewClosure()
    $win.FindName('BtnWhatIfClear').Add_Click({
            $S.Sync = $true
            try { $S.WhatIf = @{}; $wiRes.SelectedIndex = 0; $wiScale.SelectedIndex = 0; $wiFps.SelectedIndex = 0; $wiAssist.SelectedIndex = 0 } finally { $S.Sync = $false }
            & $updatePlan @{}
        }.GetNewClosure())

    # ---------------- live machine status: sampled in a background runspace; UI only applies the result
    $applyBudget = {
        param($snap)
        if ($null -eq $snap -or -not ($snap -is [hashtable]) -or -not $snap.ContainsKey('CpuPct')) { $snap = $S.Last }
        $txt = Get-LnwBudgetTexts $snap ((Get-LnwLanguage) -eq 'th')
        $errTxt = ''
        if ($snap) { try { if (@($snap.Errors).Count -gt 0) { $errTxt = ($snap.Errors -join '; ') } } catch { } }
        $win.FindName('TxtHomeCpu').Text = $txt.Cpu
        $win.FindName('TxtHomeRam').Text = if ($snap -and $null -ne $snap.RamUsedGB -and $snap.RamTotalGB) { '{0} ({1}%)' -f $txt.Ram, [int]$txt.RamPct } else { $txt.Ram }
        $win.FindName('TxtHomeVram').Text = if ($snap -and $null -ne $snap.VramUsedGB -and $snap.VramTotalGB) { '{0} ({1}%)' -f $txt.Vram, [int]$txt.VramPct } else { $txt.Vram }
        $win.FindName('BarHomeCpu').Value = [double]$txt.CpuPct
        $win.FindName('BarHomeRam').Value = [double]$txt.RamPct
        $win.FindName('BarHomeVram').Value = [double]$txt.VramPct
        $win.FindName('TxtBudCpu').Text = if ($snap -and $null -ne $txt.CpuPct -and $null -ne $snap.CpuPct) { '{0}%' -f [int]$txt.CpuPct } else { '-' }
        $win.FindName('TxtBudCpuSub').Text = if ($snap -and $null -ne $snap.CpuPct) { ($txt.Cpu -replace '^\d+%\s*(•\s*)?', '') } elseif ($S.LastError) { 'อ่านค่า CPU ไม่ได้: ' + $S.LastError } else { if ((Get-LnwLanguage) -eq 'th') { 'กำลังอ่านค่าจากระบบ...' } else { 'reading...' } }
        $win.FindName('BarBudCpu').Value = [double]$txt.CpuPct
        $win.FindName('TxtBudRam').Text = $txt.Ram
        $win.FindName('TxtBudRamSub').Text = $txt.RamSub
        $win.FindName('BarBudRam').Value = [double]$txt.RamPct
        $win.FindName('TxtBudVram').Text = $txt.Vram
        $win.FindName('TxtBudVramSub').Text = $txt.VramSub
        $win.FindName('BarBudVram').Value = [double]$txt.VramPct
        $win.FindName('TxtHomeCpu').ToolTip = $txt.Cpu
        $win.FindName('TxtHomeRam').ToolTip = $txt.Ram
        $win.FindName('TxtHomeVram').ToolTip = $txt.Vram
        try {
            $note = ''
            if ($snap -and (Get-LnwLanguage) -eq 'th') {
                $src = @()
                if ($snap.CpuSource) { $src += ('CPU: ' + $snap.CpuSource) }
                if ($snap.VramSource) { $src += ('VRAM: ' + $snap.VramSource) }
                $note = 'อัปเดตล่าสุด ' + [string]$snap.Time + $(if ($src.Count) { '  •  ' + ($src -join '  •  ') } else { '' })
                if ($errTxt) { $note += "`n" + 'แหล่งข้อมูลสำรองที่ใช้ไม่ได้: ' + $errTxt }
            }
            $bn = $win.FindName('TxtBudgetNote')
            if ($bn) { $bn.Text = $note }
        } catch { }
    }.GetNewClosure()

    $startSample = {
        if ($S.Async) {
            # A previous sample that never finished: drop it and try again.
            try { if ($S.AsyncStart -and ((Get-Date) - $S.AsyncStart).TotalSeconds -gt 8) { $S.Async.Dispose() } else { return } } catch { }
            $S.Async = $null; $S.AsyncPower = $null
        }
        try {
            $ps = [powershell]::Create()
            [void]$ps.AddScript($S.LiveScript).AddArgument($gpu).AddArgument($cpuInfo)
            $S.Async = $ps
            $S.AsyncStart = Get-Date
            $S.AsyncPower = $ps.BeginInvoke()
        } catch {
            $S.Async = $null; $S.AsyncPower = $null
            $S.LastError = $_.Exception.Message
            try { if (Get-Command Write-LnwLiveLog -ErrorAction SilentlyContinue) { Write-LnwLiveLog ('background sampler start failed: ' + $_.Exception.Message) } } catch { }
        }
    }.GetNewClosure()

    $safetyPath = (Join-Path $liveRoot 'LnwZaTH-Safety.ps1').Replace("'", "''")
    $livePath = (Join-Path $liveRoot 'LnwZaTH-Live.ps1').Replace("'", "''")
    $S.LiveScript = "param(`$g, `$c); . '$safetyPath'; . '$livePath'; Get-LnwLiveMachineSnapshot `$g `$c -Log"

    # First value synchronously (so the window opens with real numbers), then poll in the background.
    try {
        if (Get-Command Get-LnwLiveMachineSnapshot -ErrorAction SilentlyContinue) {
            $first = Get-LnwLiveMachineSnapshot $gpu $cpuInfo -Log
            if ($first) { $S.Last = $first; if (-not $first.Ok) { $S.LastError = (@($first.Errors) -join '; ') } }
        }
    } catch {
        $S.LastError = $_.Exception.Message
        try { if (Get-Command Write-LnwLiveLog -ErrorAction SilentlyContinue) { Write-LnwLiveLog ('first sample failed: ' + $_.Exception.Message) } } catch { }
    }
    if ($null -eq $S.Last) {
        $S.Last = @{ CpuPct = $null; Cores = $(if ($cpuInfo) { [int]$cpuInfo.Cores } else { 0 }); CpuGHz = $null; RamUsedGB = $null; RamTotalGB = $(if ($cpuInfo) { [double]$cpuInfo.RamGB } else { $null }); VramUsedGB = $null; VramTotalGB = $(if ($gpu) { [double]$gpu.VramGB } else { $null }); CpuSource = ''; VramSource = ''; Errors = @(); Ok = $false; Time = (Get-Date).ToString('s') }
    }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({
            try {
                if ($S.Async) {
                    $done = $false; $timedOut = $false
                    try { $done = $S.AsyncPower.IsCompleted } catch { $timedOut = $true }
                    if (-not $done -and $S.AsyncStart -and ((Get-Date) - $S.AsyncStart).TotalSeconds -gt 8) { $timedOut = $true }
                    if ($done) {
                        try {
                            $res = $S.Async.EndInvoke($S.AsyncPower)
                            if ($res -and $res[0] -and ($res[0] -is [hashtable]) -and $res[0].ContainsKey('CpuPct')) {
                                $S.Last = $res[0]; $S.LastError = ''
                                & $applyBudget $S.Last
                            }
                        } catch { $S.LastError = $_.Exception.Message; try { if (Get-Command Write-LnwLiveLog -ErrorAction SilentlyContinue) { Write-LnwLiveLog ('background sample failed: ' + $_.Exception.Message) } } catch { } }
                        finally { try { $S.Async.Dispose() } catch { }; $S.Async = $null; $S.AsyncPower = $null }
                    } elseif ($timedOut) {
                        try { $S.Async.Dispose() } catch { }
                        $S.Async = $null; $S.AsyncPower = $null
                    }
                }
                if (-not $S.Async -and $S.LiveScript) { & $startSample }
            } catch { }
        }.GetNewClosure())
    $win.Add_Closed({
            try { $timer.Stop() } catch { }
            try { if ($S.Async) { $S.Async.Dispose() } } catch { }
            $S.Async = $null; $S.AsyncPower = $null
        }.GetNewClosure())
    $win.FindName('BtnPlay').Add_PreviewMouseLeftButtonDown({ try { $timer.Stop() } catch { } }.GetNewClosure())
    try { & $applyBudget $S.Last } catch { }
    $timer.Start()
    & $startSample
    & $updatePlan @{}

    # ---------------- CPU assist toggle (budget page)
    $assist = $win.FindName('TogCpuAssist')
    $assist.IsChecked = ((Get-CpuAssist $cfg $cpuInfo $gpu).Active)
    $assist.Add_Click({
            $cfg['cpu_assist'] = if ($assist.IsChecked) { 'on' } else { 'off' }
            $cfg['experience'] = 'custom'
            try { Save-Ini $cfg } catch { }
            & $refreshMain
            & $updatePlan @{}
        }.GetNewClosure())

    # ---------------- Pro Mode [perf] controls
    $panel = $win.FindName('PerfPanel')
    $updateNotes = {
        try {
            $rp = Resolve-LnwPerfConfig $cfg @()
            $pace = Get-LnwFramePacingOwner $rp.Perf $cfg $gpu
            $note = 'Frame pacing owner: ' + $pace.Owner
            if (@($pace.Notes).Count -gt 0) { $note += '  |  คำเตือน: ' + (@($pace.Notes) -join '; ') }
            $tn = $win.FindName('TxtPacingNote')
            if ($tn) {
                $tn.Text = $note
                $tn.Foreground = New-WpfBrush $(if (@($pace.Notes).Count -gt 0) { '#FBBF24' } else { '#10B981' })
            }
            $cl = @(Get-LnwPerfChecklistLines $rp.Perf $gpu)
            $tc = $win.FindName('TxtPerfChecklist')
            if ($tc) {
                if ($cl.Count -gt 0) { $tc.Text = (($cl | ForEach-Object { '• ' + $_.Text }) -join "`n") } else { $tc.Text = '' }
            }
        } catch { }
    }.GetNewClosure()
    $S.UpdateNotes = $updateNotes

    $savePerf = {
        param([string]$key, [string]$value)
        if ($S.Sync) { return }
        $cfg[$key] = $value
        try { Save-Ini $cfg } catch { }
        & $updateNotes
        & $updatePlan @{}
    }.GetNewClosure()
    $addToggle = {
        param([string]$title, [string]$note, [string]$key, [string]$onValue, [string]$offValue)
        $sw = New-Object System.Windows.Controls.CheckBox
        $sw.Style = $win.FindResource('Switch')
        $sw.IsChecked = ([string]$cfg[$key] -eq $onValue)
        $sw.Tag = $key
        $S.Controls[$key] = $sw
        $sw.Add_Click({
                $val = if ($sw.IsChecked) { $onValue } else { $offValue }
                & $savePerf $key $val
                # Turning Game DVR back to unchanged restores the registry values right away (also restored at game exit).
                if ($key -eq 'game_dvr' -and $val -eq 'unchanged') {
                    try { [void](Restore-LnwPerfChanges -OnlyGameExit -why 'ui-game-dvr-off') } catch { }
                }
            }.GetNewClosure())
        [void]$panel.Children.Add((New-LnwPerfRow $title $note $sw))
        return $sw
    }.GetNewClosure()
    $addCombo = {
        param([string]$title, [string]$note, [string]$key, [string[]]$values)
        $combo = New-LnwCombo $values
        $cur = [string]$cfg[$key]
        if ($cur -in $values) { $combo.SelectedItem = $cur } else { $combo.SelectedIndex = 0 }
        $combo.Tag = $key
        $S.Controls[$key] = $combo
        $combo.Add_SelectionChanged({
                if ($null -ne $combo.SelectedItem) { & $savePerf $key ([string]$combo.SelectedItem) }
            }.GetNewClosure())
        [void]$panel.Children.Add((New-LnwPerfRow $title $note $combo))
        return $combo
    }.GetNewClosure()

    if ($thai) {
        [void](& $addCombo 'CPU Affinity & Priority' 'เลือกคอร์ให้เกม (off = ไม่แตะ)' 'affinity_mode' @('off', 'auto', 'pcore_main', 'x3d_ccd'))
        [void](& $addCombo 'ลำดับความสำคัญของโปรเซส (cpu_priority)' 'ปกติใช้ normal ก็พอ ตั้งสูงไปเธรดอาจแย่งกันเอง' 'cpu_priority' @('normal', 'abovenormal', 'high'))
        $dgpuSw = (& $addToggle 'บังคับการ์ดจอแยก (dGPU)' 'บังคับใช้การ์ดจอแยกสำหรับเกม (ช่วยโน้ตบุ๊กสองการ์ด)' 'dgpu_preference' 'force' 'unchanged')
        [void](& $addToggle 'สลับ Power Plan อัตโนมัติ' 'ระหว่างเล่นใช้ High performance แล้วคืนค่าเดิม กันเครื่องลดคล็อก' 'power_plan_mode' 'high_performance' 'unchanged')
        [void](& $addCombo 'คุม Frame Pacing' 'ให้มีตัวคุมจังหวะเฟรมแค่ตัวเดียว จะได้ไม่กระตุก' 'frame_pacing_owner' @('auto', 'vsync', 'reflex', 'cap'))
        [void](& $addToggle 'ปิด Game DVR' 'ลดงานเบื้องหลังจาก Game Bar ระหว่างเล่น แล้วคืนค่าเดิมตอนจบเกม/ปิดสวิตช์' 'game_dvr' 'off' 'unchanged')
        [void](& $addToggle 'แคช SHA-256' 'ใช้ผลตรวจไฟล์เดิมเมื่อไฟล์ไม่เปลี่ยน (เปิด launcher เร็วขึ้น)' 'sha_cache_enabled' 'on' 'off')
        [void](& $addToggle 'โหมดทดสอบ A/B (perf_ab)' 'ปิด = ฝั่ง A ของการทดสอบ ใช้ค่าเริ่มต้นทั้งหมด' 'perf_ab' 'on' 'off')
        [void](& $addToggle 'ปิด Power Throttling ของเกม' 'ไม่ให้ Windows หน่วงโปรเซสเกม เฟรมจะได้ไม่ตก' 'power_throttling' 'off' 'unchanged')
        [void](& $addCombo 'บันทึกตอนเปิดเกม (launch_log)' 'quiet = เขียน log น้อยลงตอนเริ่ม' 'launch_log' @('normal', 'quiet'))
        [void](& $addCombo 'โหมดประสิทธิภาพ (perf_profile)' 'low = เป้าทรัพยากรต่ำ + log เงียบ | balanced/high = เป้างบประมาณสูงขึ้น' 'perf_profile' @('auto', 'low', 'balanced', 'high'))
        [void](& $addCombo 'DLSS รุ่นโมเดล (dlss_preset)' 'auto = ค่าเริ่มต้นเอนจิน (M) | K/L/M/J = DLSS 4.5 transformer (K = แนะนำสำหรับ Quality/Balanced, M = Performance, L = Ultra Performance)' 'dlss_preset' @('auto', 'J', 'K', 'L', 'M'))
        [void](& $addCombo 'Frame Gen (frame_generation)' 'off | 2x | 3x | 4x | 5x | 6x — 3x ขึ้นไปต้องใช้ MFG Unlocker (RTX 40/50); ยิ่งคูณมาก latency ยิ่งสูง (คำเตือน)' 'frame_generation' @('off', 'auto', '2x', '3x', '4x', '5x', '6x'))
        [void](& $addCombo 'MFG Unlocker (mfg_unlocker)' 'auto = เปิดเองเมื่อเลือก DLSS 3x-6x บน RTX 40 | on = เปิดตลอด (F10 เห็น 3x-6x) | off = ปิด (DLSS สูงสุด 2x)' 'mfg_unlocker' @('auto', 'on', 'off'))
        [void](& $addCombo 'NVIDIA Reflex (reflex)' 'boost = ลด latency + ล็อกคล็อกการ์ด (แนะนำเมื่อเปิด Frame Gen) | on | off — อย่าเปิด VSync ซ้อน' 'reflex' @('boost', 'on', 'off'))
        [void](& $addToggle 'PS5: เปิดคีย์ untested (เสี่ยง)' 'ปิดไว้ = ภาพสวยระดับ PS5 ใช้เฉพาะคีย์ที่ tested (แนะนำ) | เปิด = เขียนคีย์ high/ultra ที่ untested เพิ่ม อาจทำให้พื้นผิวโหลดไม่ทัน เป็นบล็อกเทา/ดำ และ FPS ตกหนัก' 'ps5_fidelity_untested' 'on' 'off')
    } else {
        [void](& $addCombo 'CPU Affinity & Priority' 'Choose cores for the engine (affinity_mode: off = unchanged)' 'affinity_mode' @('off', 'auto', 'pcore_main', 'x3d_ccd'))
        [void](& $addCombo 'Process priority (cpu_priority)' 'Keep normal; higher can make workers compete' 'cpu_priority' @('normal', 'abovenormal', 'high'))
        $dgpuSw = (& $addToggle 'Force discrete GPU (dGPU)' 'Use the faster GPU for the game (helps dual-GPU laptops)' 'dgpu_preference' 'force' 'unchanged')
        [void](& $addToggle 'Auto Power Plan' 'High performance while playing, restored after (fewer clock drops)' 'power_plan_mode' 'high_performance' 'unchanged')
        [void](& $addCombo 'Frame Pacing owner' 'One owner of frame pacing (fewer judders)' 'frame_pacing_owner' @('auto', 'vsync', 'reflex', 'cap'))
        [void](& $addToggle 'Turn off Game DVR' 'Less Game Bar background work while playing; restored at game exit or when turned off' 'game_dvr' 'off' 'unchanged')
        [void](& $addToggle 'SHA-256 cache' 'Reuse file checks while files are unchanged (faster launcher start)' 'sha_cache_enabled' 'on' 'off')
        [void](& $addToggle 'A/B test mode (perf_ab)' 'Off = side A of the test, all defaults' 'perf_ab' 'on' 'off')
        [void](& $addToggle 'Disable power throttling for the game' 'Stops Windows slowing the game process (fewer slow frames)' 'power_throttling' 'off' 'unchanged')
        [void](& $addCombo 'Launch log (launch_log)' 'quiet = fewer log lines at start' 'launch_log' @('normal', 'quiet'))
        [void](& $addCombo 'Performance profile (perf_profile)' 'low = lower budget target + quiet log | balanced/high = higher budget target' 'perf_profile' @('auto', 'low', 'balanced', 'high'))
        [void](& $addCombo 'DLSS model preset (dlss_preset)' 'auto = engine default (M) | K/L/M/J = DLSS 4.5 transformer (K recommended for Quality/Balanced, M for Performance, L for Ultra Performance)' 'dlss_preset' @('auto', 'J', 'K', 'L', 'M'))
        [void](& $addCombo 'Frame Gen (frame_generation)' 'off | 2x | 3x | 4x | 5x | 6x — 3x+ needs the MFG Unlocker on RTX 40/50; higher multipliers add latency (warning)' 'frame_generation' @('off', 'auto', '2x', '3x', '4x', '5x', '6x'))
        [void](& $addCombo 'MFG Unlocker (mfg_unlocker)' 'auto = on when a DLSS 3x-6x plan asks for it on RTX 40 | on = always on (F10 offers 3x-6x) | off = never (DLSS max 2x)' 'mfg_unlocker' @('auto', 'on', 'off'))
        [void](& $addCombo 'NVIDIA Reflex (reflex)' 'boost = lowest latency + holds the card clock (recommended with Frame Gen) | on | off — do not stack VSync' 'reflex' @('boost', 'on', 'off'))
        [void](& $addToggle 'PS5: enable untested keys (risky)' 'Off = PS5 fidelity uses tested picture keys only (recommended) | On = also writes high/ultra untested keys; textures may fail to stream (grey/black blocks) and FPS drops hard' 'ps5_fidelity_untested' 'on' 'off')
    }
    if ($dgpuSw) {
        $dgpuSw.IsChecked = (([string]$cfg['dgpu_preference'] -eq 'force') -or ([string]$cfg['set_gpu_preference'] -eq '1'))
        $dgpuSw.Add_Click({
                $cfg['set_gpu_preference'] = if ($dgpuSw.IsChecked) { '1' } else { '0' }
                try { Save-Ini $cfg } catch { }
                & $updateNotes
                & $updatePlan @{}
            }.GetNewClosure())
    }
    # FPS cap slider + number: save once after the user stops dragging (debounce), never on every tick.
    $capPanel = New-Object System.Windows.Controls.StackPanel
    $capPanel.Orientation = 'Horizontal'
    $slider = New-Object System.Windows.Controls.Slider
    $slider.Minimum = 0; $slider.Maximum = 240; $slider.TickFrequency = 1; $slider.IsSnapToTickEnabled = $true
    $slider.Width = 130; $slider.VerticalAlignment = 'Center'
    $capNow = 0; [void][int]::TryParse([string]$cfg['fps_cap'], [ref]$capNow)
    $slider.Value = [math]::Min(240, [math]::Max(0, $capNow))
    $slider.Tag = 'fps_cap'
    $capLbl = New-Object System.Windows.Controls.TextBlock
    $capLbl.Text = [string][int]$slider.Value; $capLbl.Width = 34; $capLbl.Foreground = New-WpfBrush '#FFF7ED'
    $capLbl.VerticalAlignment = 'Center'; $capLbl.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    [void]$capPanel.Children.Add($slider); [void]$capPanel.Children.Add($capLbl)
    $S.Controls['fps_cap'] = $slider
    $capSaveTimer = New-Object System.Windows.Threading.DispatcherTimer
    $capSaveTimer.Interval = [TimeSpan]::FromMilliseconds(500)
    $capSaveTimer.Add_Tick({
            $capSaveTimer.Stop()
            if ($S.Sync) { return }
            $newVal = [string][int]$slider.Value
            if ([string]$cfg['fps_cap'] -ne $newVal) {
                $cfg['fps_cap'] = $newVal
                try { Save-Ini $cfg } catch { }
            }
            & $updateNotes
            & $updatePlan @{}
        }.GetNewClosure())
    $slider.Add_ValueChanged({
            $capLbl.Text = [string][int]$slider.Value
            # Live preview in the budget card while dragging; the ini is written by the debounce timer.
            & $updatePlan @{ fps_cap = [string][int]$slider.Value }
            $capSaveTimer.Stop(); $capSaveTimer.Start()
        }.GetNewClosure())
    if ($thai) { [void]$panel.Children.Add((New-LnwPerfRow 'จำกัด FPS (fps_cap)' '0 = ไม่ล็อก FPS ใช้เมื่อ launcher เป็นตัวคุมจังหวะเฟรม' $capPanel)) }
    else { [void]$panel.Children.Add((New-LnwPerfRow 'FPS cap (fps_cap)' '0 = no launcher cap; used when the launcher owns pacing' $capPanel)) }
    & $updateNotes

    # ---------------- reset [perf] keys / re-check checklist
    $win.FindName('BtnPerfReset').Add_Click({
            if ($S.Sync) { return }
            $changed = @(Reset-LnwPerfKeys $cfg)
            try { Save-Ini $cfg } catch { }
            $S.Sync = $true
            try {
                foreach ($k in @($S.Controls.Keys)) {
                    $ctl = $S.Controls[$k]
                    $val = [string]$cfg[$k]
                    if ($ctl -is [System.Windows.Controls.CheckBox]) {
                        $onVal = $null
                        foreach ($pair in @(@('dgpu_preference', 'force'), @('power_plan_mode', 'high_performance'), @('game_dvr', 'off'), @('sha_cache_enabled', 'on'), @('perf_ab', 'on'), @('power_throttling', 'off'), @('ps5_fidelity_untested', 'on'))) {
                            if ($pair[0] -eq $k) { $onVal = $pair[1] }
                        }
                        if ($null -eq $onVal -and $changed -contains $k) { $onVal = '?' }
                        if ($onVal -ne '?') { $ctl.IsChecked = ($null -ne $onVal -and $val -eq $onVal) }
                    } elseif ($ctl -is [System.Windows.Controls.ComboBox]) {
                        $ctl.SelectedItem = $val
                    } elseif ($ctl -is [System.Windows.Controls.Slider]) {
                        $n = 0; [void][int]::TryParse($val, [ref]$n); $ctl.Value = $n
                    }
                }
            } finally { $S.Sync = $false }
            & $updateNotes
            & $updatePlan @{}
            $win.FindName('TxtSafeStatus').Text = if ($thai) { 'Reset ค่า [perf] เป็นค่าเริ่มต้นแล้ว (' + $changed.Count + ' คีย์)' } else { 'Reset [perf] keys to defaults (' + $changed.Count + ' key(s))' }
        }.GetNewClosure())
    $win.FindName('BtnRecheck').Add_Click({ & $updateNotes }.GetNewClosure())
    $win.FindName('BtnBudgetReset').Add_Click({
            if ($S.Sync) { return }
            [void](Reset-LnwPerfKeys $cfg)
            try { Save-Ini $cfg } catch { }
            & $updatePlan @{}
        }.GetNewClosure())
    $win.FindName('BtnCalibrate').Add_Click({
            $csv = Join-Path $Root 'docs\perf\raw\frames-summary.csv'
            if (-not (Test-Path -LiteralPath $csv)) {
                $alt = @(Get-ChildItem -LiteralPath (Join-Path $Root 'docs\perf\raw') -Filter '*frames-summary*.csv' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
                if ($alt.Count -gt 0) { $csv = $alt[0].FullName } else { $csv = '' }
            }
            if (-not $csv) {
                $win.FindName('TxtPlanStatus').Text = if ($thai) { 'ยังไม่มีไฟล์ผล benchmark: รัน tools\perf\Measure-LnwZaTH-Frames.ps1 ก่อน' } else { 'No benchmark summary yet: run tools\perf\Measure-LnwZaTH-Frames.ps1 first' }
            } else {
                $cv = Set-LnwBudgetCalibration $csv $cfg $gpu $cpuInfo
                $win.FindName('TxtPlanStatus').Text = if ($cv.Ok) { 'Calibrate แล้ว: ' + $cv.Summary } else { 'Calibrate ไม่สำเร็จ: ' + $cv.Why }
                & $updatePlan @{}
            }
        }.GetNewClosure())

    $win.FindName('BtnOpenAdv').Add_Click({
            $win.Cursor = [System.Windows.Input.Cursors]::Wait
            try { Show-Advanced $cfg $gpu $null } finally { $win.Cursor = [System.Windows.Input.Cursors]::Arrow }
            & $refreshMain
            & $updatePlan @{}
        }.GetNewClosure())

    # ---------------- safety page
    $crashSw = $win.FindName('TogCrashGuard')
    $list = $win.FindName('LstBackups')
    $status = $win.FindName('TxtSafeStatus')
    $refreshSafe = {
        $gs = Read-LnwCrashGuard
        $badge = $win.FindName('TxtCrashBadge')
        $reset = $win.FindName('BtnResetSafe')
        $reason = $win.FindName('TxtSafeReason')
        if ($gs['safe_mode']) {
            $badge.Text = if ($thai) { 'Crash Guard: Safe Mode' } else { 'Crash Guard: safe mode' }
            $reset.Visibility = 'Visible'
            $reason.Text = if ($thai) { 'สาเหตุ: ' + [string]$gs['reason'] + ' | ครั้งล่าสุด: ' + [string]$gs['last'] } else { 'Reason: ' + [string]$gs['reason'] + ' | last: ' + [string]$gs['last'] }
            $win.FindName('TxtFootSafe').Text = 'Safe Mode'
            $win.FindName('TxtFootSafeSub').Text = if ($thai) { 'เปิดเพราะเกมหลุดซ้ำ — ดูเหตุผลในแท็บสำรอง' } else { 'on after repeated crashes' }
        } else {
            $on = ([string]$cfg['crash_guard'] -ne 'off')
            $badge.Text = if ($thai) { if ($on) { 'Crash Guard: พร้อม' } else { 'Crash Guard: ปิด' } } else { if ($on) { 'Crash Guard: ready' } else { 'Crash Guard: off' } }
            $reset.Visibility = 'Collapsed'
            $reason.Text = ''
            $win.FindName('TxtFootSafe').Text = 'Safe Mode'
            $win.FindName('TxtFootSafeSub').Text = if ($thai) { if ($on) { 'สำรองและกู้คืนเปิดอยู่' } else { 'Crash Guard ปิดอยู่' } } else { if ($on) { 'Backup & Restore on' } else { 'Crash Guard off' } }
        }
        $crashSw.IsChecked = ([string]$cfg['crash_guard'] -ne 'off')
        $list.Items.Clear()
        foreach ($bk in @(Get-LnwIniBackups)) { [void]$list.Items.Add($bk.Name) }
        if ($list.Items.Count -eq 0) { [void]$list.Items.Add($(if ($thai) { '(ยังไม่มีไฟล์สำรอง)' } else { '(no backups yet)' })) }
        $pending = @(Get-LnwPendingChanges).Count
        if (-not $status.Text) { $status.Text = if ($thai) { 'รายการที่ยังไม่ได้คืนค่า: {0}' -f $pending } else { 'System changes waiting to be restored: {0}' -f $pending } }
    }.GetNewClosure()
    $S.RefreshSafe = $refreshSafe
    $crashSw.Add_Click({
            $cfg['crash_guard'] = if ($crashSw.IsChecked) { 'on' } else { 'off' }
            try { Save-Ini $cfg } catch { }
            $status.Text = ''
            & $S.RefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnResetSafe').Add_Click({
            [void](Reset-LnwCrashGuard)
            $status.Text = if ($thai) { 'ออกจาก Safe Mode แล้ว — ลองเปิดเกมอีกครั้งได้เลย' } else { 'Left safe mode - try launching again' }
            & $S.RefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnBackupNow').Add_Click({
            try { Save-Ini $cfg } catch { }
            $bk = Backup-LnwIni (Join-Path $Root 'LnwZaTH.ini') 20 'ui-manual'
            $status.Text = if ($bk) { if ($thai) { 'สำรองแล้ว: ' + (Split-Path -Leaf $bk) } else { 'Backup: ' + (Split-Path -Leaf $bk) } } else { if ($thai) { 'ยังไม่มี LnwZaTH.ini ให้สำรอง' } else { 'No LnwZaTH.ini to back up yet' } }
            & $S.RefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnRestoreSel').Add_Click({
            $name = [string]$list.SelectedItem
            if (-not $name -or $name -notlike 'LnwZaTH-*.ini') {
                $status.Text = if ($thai) { 'เลือกไฟล์สำรองก่อน' } else { 'Select a backup first' }
                return
            }
            $rs = Restore-LnwIni (Join-Path $Root 'LnwZaTH.ini') $name
            if ($rs.Ok) {
                $fresh = Read-Ini
                foreach ($key in @($cfg.Keys)) { if ($key -notin $fresh.Keys) { $cfg.Remove($key) } }
                foreach ($key in @($fresh.Keys)) { $cfg[$key] = $fresh[$key] }
                $status.Text = if ($thai) { 'กู้คืน INI จาก ' + $name } else { 'INI restored from ' + $name }
                & $refreshMain
                & $updatePlan @{}
            } else {
                $status.Text = if ($thai) { 'กู้คืนไม่สำเร็จ: ' + $rs.Why } else { 'Restore failed: ' + $rs.Why }
            }
            & $S.RefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnRollbackNow').Add_Click({
            $rb = Invoke-LnwZaTHPerfRollback
            $status.Text = if ($thai) { 'Rollback: คืนค่า {0}, ไม่สำเร็จ {1}, เหลือ {2}' -f $rb.Restored, $rb.Failed, $rb.Left } else { 'Rollback: restored {0}, failed {1}, left {2}' -f $rb.Restored, $rb.Failed, $rb.Left }
            & $S.RefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnSysChecklistNow').Add_Click({
            try { $status.Text = ((Get-LnwSystemChecklist $cfg $gpu) -join "`r`n") } catch { $status.Text = 'checklist failed: ' + $_.Exception.Message }
        }.GetNewClosure())

    # ---------------- P5 guide (checklist bound to guide_* ini keys; nothing changes the system)
    $guidePanel = $win.FindName('GuidePanel')
    foreach ($gi in @(Get-LnwGuideItems)) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Content = ($gi.Title + ' — ' + $gi.Detail + '  [ความเสี่ยง: ' + $gi.Risk + ']')
        $cb.Foreground = New-WpfBrush '#FFF7ED'
        $cb.FontSize = 12
        $cb.Margin = New-Object System.Windows.Thickness(0, 3, 0, 3)
        $cb.IsChecked = ([string]$cfg[$gi.Key] -eq '1')
        $gkey = [string]$gi.Key
        $cb.Add_Click({
                $cfg[$gkey] = if ($cb.IsChecked) { '1' } else { '0' }
                try { Save-Ini $cfg } catch { }
            }.GetNewClosure())
        [void]$guidePanel.Children.Add($cb)
    }
    $win.FindName('BtnExportDiag').Add_Click({
            try {
                $dg = Export-LnwDiagnostics '' $cfg $gpu $cpuInfo
                $win.FindName('TxtGuideNote').Text = if ($thai) { 'ส่งออกแล้ว: ' + $dg.Path } else { 'Exported: ' + $dg.Path }
            } catch { $win.FindName('TxtGuideNote').Text = 'diagnostics failed: ' + $_.Exception.Message }
        }.GetNewClosure())
    $win.FindName('BtnMinReq').Add_Click({
            try {
                $mr = Test-LnwMinRequirements $gpu $cpuInfo $cfg
                $txt = ($mr.Rows | ForEach-Object { '{0}: {1} ({2}) {3}' -f $_.Item, $_.State, $_.Detail, $_.Advice }) -join "`r`n"
                $win.FindName('TxtGuideNote').Text = ('สรุปขั้นต่ำ: ' + $mr.Overall + "`r`n" + $txt)
                $win.FindName('TxtPlanMinReq').Text = ('ขั้นต่ำของเครื่อง: ' + $mr.Overall + ' | ' + (($mr.Rows | ForEach-Object { $_.Item + '=' + $_.State }) -join ', '))
            } catch { $win.FindName('TxtGuideNote').Text = 'min requirements failed: ' + $_.Exception.Message }
        }.GetNewClosure())
    try { & $S.RefreshSafe } catch { }
    & $updatePlan @{}
}
