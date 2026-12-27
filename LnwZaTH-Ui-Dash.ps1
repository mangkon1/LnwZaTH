<#
  LnwZaTH dashboard shell (mockup redesign): sidebar tabs, hardware budget
  readings, Pro Mode [perf] controls and the backup / rollback page.
  Dot-sourced by LnwZaTH.ps1 after LnwZaTH-Ui.ps1. Called once from
  Show-WpfLauncher with the loaded window and its refresh scriptblock.

  Budget readings are real system reads (CIM + performance counters). When a
  counter is not available the value shows "-" instead of a guess. Memory is
  always shown in GB. The refresh timer runs only while the window is open.
#>

function Format-LnwGb([double]$gb) {
    return ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', $gb))
}

function Get-LnwBudgetSnapshot($gpu, $cpuInfo) {
    $snap = @{ CpuPct = $null; RamUsedGB = $null; RamTotalGB = $null; VramUsedGB = $null; VramTotalGB = $null; CpuGHz = $null; Cores = 0 }
    if ($cpuInfo) { $snap.Cores = [int]$cpuInfo.Cores }
    # CPU load
    try {
        $load = (Get-CimInstance Win32_Processor -ErrorAction Stop | Measure-Object -Property LoadPercentage -Average).Average
        if ($null -ne $load) { $snap.CpuPct = [math]::Round([double]$load) }
    } catch { }
    if ($null -eq $snap.CpuPct) {
        try {
            $pc = New-Object System.Diagnostics.PerformanceCounter('Processor', '% Processor Time', '_Total')
            [void]$pc.NextValue(); Start-Sleep -Milliseconds 120
            $snap.CpuPct = [math]::Round([double]$pc.NextValue()); $pc.Dispose()
        } catch { }
    }
    try {
        $mhz = (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).CurrentClockSpeed
        if ($mhz) { $snap.CpuGHz = [math]::Round([double]$mhz / 1000.0, 1) }
    } catch { }
    # RAM (KB from CIM -> GB)
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $totalKb = [double]$os.TotalVisibleMemorySize; $freeKb = [double]$os.FreePhysicalMemory
        if ($totalKb -gt 0) {
            $snap.RamTotalGB = $totalKb / 1MB
            $snap.RamUsedGB = ($totalKb - $freeKb) / 1MB
        }
    } catch { }
    if ($null -eq $snap.RamTotalGB -and $cpuInfo -and $cpuInfo.RamGB) { $snap.RamTotalGB = [double]$cpuInfo.RamGB }
    # VRAM: dedicated usage summed over adapters (bytes -> GB)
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
    if ($null -ne $snap.CpuPct) {
        $out.CpuPct = [double]$snap.CpuPct
        $ctx = @()
        if ($snap.Cores) { $ctx += ('{0} {1}' -f $snap.Cores, $coreWord) }
        if ($snap.CpuGHz) { $ctx += ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0} GHz', [double]$snap.CpuGHz)) }
        $out.Cpu = ('{0}%' -f [int]$snap.CpuPct) + $(if ($ctx.Count) { ' • ' + ($ctx -join ' • ') } else { '' })
        $out.CpuSub = if ($thai) { 'การใช้งาน CPU ตอนนี้' } else { 'CPU load now' }
    }
    if ($null -ne $snap.RamUsedGB -and $snap.RamTotalGB) {
        $pct = [math]::Round(100.0 * $snap.RamUsedGB / $snap.RamTotalGB)
        $out.RamPct = $pct
        $out.Ram = ('{0} / {1} GB' -f (Format-LnwGb $snap.RamUsedGB), (Format-LnwGb $snap.RamTotalGB))
        $out.RamSub = if ($thai) { 'ใช้งาน: {0}%' -f $pct } else { 'used: {0}%' -f $pct }
    } elseif ($snap.RamTotalGB) {
        $out.Ram = ('{0} GB' -f (Format-LnwGb $snap.RamTotalGB))
    }
    if ($null -ne $snap.VramUsedGB -and $snap.VramTotalGB) {
        $pct = [math]::Round(100.0 * $snap.VramUsedGB / $snap.VramTotalGB)
        $out.VramPct = $pct
        $out.Vram = ('{0} / {1} GB' -f (Format-LnwGb $snap.VramUsedGB), (Format-LnwGb $snap.VramTotalGB))
        $out.VramSub = if ($thai) { 'ใช้งาน: {0}%' -f $pct } else { 'used: {0}%' -f $pct }
    } elseif ($snap.VramTotalGB) {
        $out.Vram = ('{0} GB' -f (Format-LnwGb $snap.VramTotalGB))
        $out.VramSub = if ($thai) { 'ขนาดการ์ด (อ่านการใช้งานไม่ได้)' } else { 'card size (usage not readable)' }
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
    $script:LnwDashPage = 'home'
    $showPage = {
        param([string]$page)
        $script:LnwDashPage = $page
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
        if ($page -eq 'safe') { & $script:LnwDashRefreshSafe }
        # Home shows its own poster Play button, so hide the duplicate footer Play there.
        $ctaBar = $win.FindName('CtaBar')
        if ($ctaBar) { $ctaBar.Visibility = if ($page -eq 'home') { 'Collapsed' } else { 'Visible' } }
    }.GetNewClosure()
    $navs.home.Add_Click({ & $showPage 'home' }.GetNewClosure())
    $navs.budget.Add_Click({ & $showPage 'budget' }.GetNewClosure())
    $navs.adv.Add_Click({ & $showPage 'adv' }.GetNewClosure())
    $navs.safe.Add_Click({ & $showPage 'safe' }.GetNewClosure())
    $win.FindName('FootSafeBadge').Add_MouseLeftButtonUp({ & $showPage 'safe' }.GetNewClosure())
    & $showPage 'home'
    $script:LnwDashShowPage = $showPage

    # ---------------- budget readings + timer (stopped when the window closes)
    $updateBudget = {
        $snap = Get-LnwBudgetSnapshot $gpu $Cpu
        $txt = Get-LnwBudgetTexts $snap ((Get-LnwLanguage) -eq 'th')
        $win.FindName('TxtHomeCpu').Text = $txt.Cpu
        # Compact home bars: GB plus used percent, e.g. 11.4 / 32.0 GB (36%)
        $win.FindName('TxtHomeRam').Text = if ($null -ne $snap.RamUsedGB -and $snap.RamTotalGB) { '{0} ({1}%)' -f $txt.Ram, [int]$txt.RamPct } else { $txt.Ram }
        $win.FindName('TxtHomeVram').Text = if ($null -ne $snap.VramUsedGB -and $snap.VramTotalGB) { '{0} ({1}%)' -f $txt.Vram, [int]$txt.VramPct } else { $txt.Vram }
        $win.FindName('BarHomeCpu').Value = [double]$txt.CpuPct
        $win.FindName('BarHomeRam').Value = [double]$txt.RamPct
        $win.FindName('BarHomeVram').Value = [double]$txt.VramPct
        $win.FindName('TxtBudCpu').Text = if ($null -ne $snap.CpuPct) { '{0}%' -f [int]$snap.CpuPct } else { '-' }
        $win.FindName('TxtBudCpuSub').Text = ($txt.Cpu -replace '^\d+%\s*(•\s*)?', '')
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
    }.GetNewClosure()
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(3)
    $timer.Add_Tick({ try { & $updateBudget } catch { } }.GetNewClosure())
    try { & $updateBudget } catch { }
    $timer.Start()
    $win.Add_Closed({ try { $timer.Stop() } catch { } }.GetNewClosure())
    $win.FindName('BtnPlay').Add_PreviewMouseLeftButtonDown({ try { $timer.Stop() } catch { } }.GetNewClosure())

    # ---------------- CPU assist toggle (budget page)
    $assist = $win.FindName('TogCpuAssist')
    $assist.IsChecked = ((Get-CpuAssist $cfg $Cpu $gpu).Active)
    $assist.Add_Click({
            $cfg['cpu_assist'] = if ($assist.IsChecked) { 'on' } else { 'off' }
            $cfg['experience'] = 'custom'
            try { Save-Ini $cfg } catch { }
            & $refreshMain
        }.GetNewClosure())

    # ---------------- Pro Mode [perf] controls
    $panel = $win.FindName('PerfPanel')
    $script:LnwDashSync = $false
    $savePerf = {
        param([string]$key, [string]$value)
        if ($script:LnwDashSync) { return }
        $cfg[$key] = $value
        try { Save-Ini $cfg } catch { }
    }
    $addToggle = {
        param([string]$title, [string]$note, [string]$key, [string]$onValue, [string]$offValue)
        $sw = New-Object System.Windows.Controls.CheckBox
        $sw.Style = $win.FindResource('Switch')
        $sw.IsChecked = ([string]$cfg[$key] -eq $onValue)
        $sw.Add_Click({
                $val = if ($sw.IsChecked) { $onValue } else { $offValue }
                & $savePerf $key $val
            }.GetNewClosure())
        [void]$panel.Children.Add((New-LnwPerfRow $title $note $sw))
        return $sw
    }
    $addCombo = {
        param([string]$title, [string]$note, [string]$key, [string[]]$values)
        $combo = New-LnwCombo $values
        $cur = [string]$cfg[$key]
        if ($cur -in $values) { $combo.SelectedItem = $cur } else { $combo.SelectedIndex = 0 }
        $combo.Add_SelectionChanged({
                if ($null -ne $combo.SelectedItem) { & $savePerf $key ([string]$combo.SelectedItem) }
            }.GetNewClosure())
        [void]$panel.Children.Add((New-LnwPerfRow $title $note $combo))
        return $combo
    }

    if ($thai) {
        [void](& $addCombo 'CPU Affinity & Priority' 'กำหนดคอร์และลำดับความสำคัญของ CPU (affinity_mode: off = ไม่แตะ)' 'affinity_mode' @('off', 'auto', 'pcore_main', 'x3d_ccd'))
        [void](& $addCombo 'ลำดับความสำคัญของโปรเซส (cpu_priority)' 'ปกติควรใช้ normal; สูงขึ้นอาจทำให้ worker แย่งกัน' 'cpu_priority' @('normal', 'abovenormal', 'high'))
        $dgpuSw = (& $addToggle 'บังคับการ์ดจอแยก (dGPU)' 'บังคับใช้การ์ดจอแยกสำหรับเกม (ช่วยโน้ตบุ๊กสองการ์ด)' 'dgpu_preference' 'force' 'unchanged')
        [void](& $addToggle 'สลับ Power Plan อัตโนมัติ' 'เปลี่ยนเป็น High performance ระหว่างเล่นแล้วคืนค่าเดิม (ลดการลดความเร็ว)' 'power_plan_mode' 'high_performance' 'unchanged')
        [void](& $addCombo 'คุม Frame Pacing' 'เลือกผู้ควบคุมจังหวะเฟรมเพียงตัวเดียว (ลดอาการกระตุก)' 'frame_pacing_owner' @('auto', 'vsync', 'reflex', 'cap'))
        [void](& $addToggle 'ปิด Game DVR' 'ลดงานเบื้องหลังจาก Game Bar (อัดคลิปด้วย Game Bar ไม่ได้จนกว่าจะคืนค่า)' 'game_dvr' 'off' 'unchanged')
        [void](& $addToggle 'แคช SHA-256' 'ใช้ผลตรวจไฟล์เดิมเมื่อไฟล์ไม่เปลี่ยน (เปิด launcher เร็วขึ้น)' 'sha_cache_enabled' 'on' 'off')
        [void](& $addToggle 'โหมดทดสอบ A/B (perf_ab)' 'ปิด = ฝั่ง A ของการทดสอบ ใช้ค่าเริ่มต้นทั้งหมด' 'perf_ab' 'on' 'off')
        [void](& $addToggle 'ปิด Power Throttling ของเกม' 'ไม่ให้ Windows ลดความเร็วโปรเซสเกม (ลดเฟรมที่ช้า)' 'power_throttling' 'off' 'unchanged')
        [void](& $addCombo 'บันทึกตอนเปิดเกม (launch_log)' 'quiet = เขียน log น้อยลงตอนเริ่ม' 'launch_log' @('normal', 'quiet'))
        [void](& $addCombo 'โปรไฟล์ประสิทธิภาพ (perf_profile)' 'low = ลดรายละเอียด log ตอนเปิด' 'perf_profile' @('auto', 'low', 'balanced', 'high'))
    } else {
        [void](& $addCombo 'CPU Affinity & Priority' 'Choose cores for the engine (affinity_mode: off = unchanged)' 'affinity_mode' @('off', 'auto', 'pcore_main', 'x3d_ccd'))
        [void](& $addCombo 'Process priority (cpu_priority)' 'Keep normal; higher can make workers compete' 'cpu_priority' @('normal', 'abovenormal', 'high'))
        $dgpuSw = (& $addToggle 'Force discrete GPU (dGPU)' 'Use the faster GPU for the game (helps dual-GPU laptops)' 'dgpu_preference' 'force' 'unchanged')
        [void](& $addToggle 'Auto Power Plan' 'High performance while playing, restored after (fewer clock drops)' 'power_plan_mode' 'high_performance' 'unchanged')
        [void](& $addCombo 'Frame Pacing owner' 'One owner of frame pacing (fewer judders)' 'frame_pacing_owner' @('auto', 'vsync', 'reflex', 'cap'))
        [void](& $addToggle 'Turn off Game DVR' 'Less Game Bar background work (Game Bar recording stops until restored)' 'game_dvr' 'off' 'unchanged')
        [void](& $addToggle 'SHA-256 cache' 'Reuse file checks while files are unchanged (faster launcher start)' 'sha_cache_enabled' 'on' 'off')
        [void](& $addToggle 'A/B test mode (perf_ab)' 'Off = side A of the test, all defaults' 'perf_ab' 'on' 'off')
        [void](& $addToggle 'Disable power throttling for the game' 'Stops Windows slowing the game process (fewer slow frames)' 'power_throttling' 'off' 'unchanged')
        [void](& $addCombo 'Launch log (launch_log)' 'quiet = fewer log lines at start' 'launch_log' @('normal', 'quiet'))
        [void](& $addCombo 'Performance profile (perf_profile)' 'low = quieter launch log' 'perf_profile' @('auto', 'low', 'balanced', 'high'))
    }
    # The launcher already sets GpuPreference=2 when set_gpu_preference=1 (default).
    # Keep that key in step with the dGPU switch so turning it off really stops the preference.
    if ($dgpuSw) {
        $dgpuSw.IsChecked = (([string]$cfg['dgpu_preference'] -eq 'force') -or ([string]$cfg['set_gpu_preference'] -eq '1'))
        $dgpuSw.Add_Click({
                $cfg['set_gpu_preference'] = if ($dgpuSw.IsChecked) { '1' } else { '0' }
                try { Save-Ini $cfg } catch { }
            }.GetNewClosure())
    }
    # FPS cap slider + number
    $capPanel = New-Object System.Windows.Controls.StackPanel
    $capPanel.Orientation = 'Horizontal'
    $slider = New-Object System.Windows.Controls.Slider
    $slider.Minimum = 0; $slider.Maximum = 240; $slider.TickFrequency = 1; $slider.IsSnapToTickEnabled = $true
    $slider.Width = 130; $slider.VerticalAlignment = 'Center'
    $capNow = 0; [void][int]::TryParse([string]$cfg['fps_cap'], [ref]$capNow)
    $slider.Value = [math]::Min(240, [math]::Max(0, $capNow))
    $capLbl = New-Object System.Windows.Controls.TextBlock
    $capLbl.Text = [string][int]$slider.Value; $capLbl.Width = 34; $capLbl.Foreground = New-WpfBrush '#FFF7ED'
    $capLbl.VerticalAlignment = 'Center'; $capLbl.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    [void]$capPanel.Children.Add($slider); [void]$capPanel.Children.Add($capLbl)
    $slider.Add_ValueChanged({
            $capLbl.Text = [string][int]$slider.Value
            & $savePerf 'fps_cap' ([string][int]$slider.Value)
        }.GetNewClosure())
    if ($thai) { [void]$panel.Children.Add((New-LnwPerfRow 'แคช FPS Cap (fps_cap)' '0 = ไม่จำกัดจาก launcher; ใช้เมื่อ launcher เป็นผู้คุมจังหวะเฟรม' $capPanel)) }
    else { [void]$panel.Children.Add((New-LnwPerfRow 'FPS cap (fps_cap)' '0 = no launcher cap; used when the launcher owns pacing' $capPanel)) }

    $win.FindName('BtnOpenAdv').Add_Click({
            $win.Cursor = [System.Windows.Input.Cursors]::Wait
            try { Show-Advanced $cfg $gpu $null } finally { $win.Cursor = [System.Windows.Input.Cursors]::Arrow }
            & $refreshMain
        }.GetNewClosure())

    # ---------------- safety page
    $crashSw = $win.FindName('TogCrashGuard')
    $list = $win.FindName('LstBackups')
    $status = $win.FindName('TxtSafeStatus')
    $script:LnwDashRefreshSafe = {
        $gs = Read-LnwCrashGuard
        $badge = $win.FindName('TxtCrashBadge')
        $reset = $win.FindName('BtnResetSafe')
        if ($gs['safe_mode']) {
            $badge.Text = if ($thai) { 'Crash Guard: Safe Mode' } else { 'Crash Guard: safe mode' }
            $reset.Visibility = 'Visible'
            $win.FindName('TxtFootSafe').Text = 'Safe Mode'
            $win.FindName('TxtFootSafeSub').Text = if ($thai) { 'เปิดอยู่หลัง crash ซ้ำ' } else { 'on after repeated crashes' }
        } else {
            $on = ([string]$cfg['crash_guard'] -ne 'off')
            $badge.Text = if ($thai) { if ($on) { 'Crash Guard: พร้อม' } else { 'Crash Guard: ปิด' } } else { if ($on) { 'Crash Guard: ready' } else { 'Crash Guard: off' } }
            $reset.Visibility = 'Collapsed'
            $win.FindName('TxtFootSafe').Text = 'Safe Mode'
            $win.FindName('TxtFootSafeSub').Text = if ($thai) { if ($on) { 'Backup & Restore เปิดใช้งาน' } else { 'Crash Guard ปิดอยู่' } } else { if ($on) { 'Backup & Restore on' } else { 'Crash Guard off' } }
        }
        $crashSw.IsChecked = ([string]$cfg['crash_guard'] -ne 'off')
        $sel = $list.SelectedItem
        $list.Items.Clear()
        foreach ($bk in @(Get-LnwIniBackups)) { [void]$list.Items.Add($bk.Name) }
        if ($list.Items.Count -eq 0) { [void]$list.Items.Add($(if ($thai) { '(ยังไม่มีไฟล์สำรอง)' } else { '(no backups yet)' })) }
        $pending = @(Get-LnwPendingChanges).Count
        if (-not $status.Text) { $status.Text = if ($thai) { 'การเปลี่ยนแปลงระบบที่รอคืนค่า: {0}' -f $pending } else { 'System changes waiting to be restored: {0}' -f $pending } }
    }.GetNewClosure()
    $crashSw.Add_Click({
            $cfg['crash_guard'] = if ($crashSw.IsChecked) { 'on' } else { 'off' }
            try { Save-Ini $cfg } catch { }
            $status.Text = ''
            & $script:LnwDashRefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnResetSafe').Add_Click({
            [void](Reset-LnwCrashGuard)
            $status.Text = if ($thai) { 'ออกจาก Safe Mode แล้ว' } else { 'Left safe mode' }
            & $script:LnwDashRefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnBackupNow').Add_Click({
            try { Save-Ini $cfg } catch { }
            $bk = Backup-LnwIni (Join-Path $Root 'LnwZaTH.ini') 20 'ui-manual'
            $status.Text = if ($bk) { if ($thai) { 'สำรองแล้ว: ' + (Split-Path -Leaf $bk) } else { 'Backup: ' + (Split-Path -Leaf $bk) } } else { if ($thai) { 'ยังไม่มี LnwZaTH.ini ให้สำรอง' } else { 'No LnwZaTH.ini to back up yet' } }
            & $script:LnwDashRefreshSafe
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
            } else {
                $status.Text = if ($thai) { 'กู้คืนไม่สำเร็จ: ' + $rs.Why } else { 'Restore failed: ' + $rs.Why }
            }
            & $script:LnwDashRefreshSafe
        }.GetNewClosure())
    $win.FindName('BtnRollbackNow').Add_Click({
            $rb = Invoke-LnwZaTHPerfRollback
            $status.Text = if ($thai) { 'Rollback: คืนค่า {0}, ไม่สำเร็จ {1}, เหลือ {2}' -f $rb.Restored, $rb.Failed, $rb.Left } else { 'Rollback: restored {0}, failed {1}, left {2}' -f $rb.Restored, $rb.Failed, $rb.Left }
            & $script:LnwDashRefreshSafe
        }.GetNewClosure())
    & $script:LnwDashRefreshSafe
}
