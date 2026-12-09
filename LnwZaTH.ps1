<#
  LnwZaTH launcher (Windows PowerShell 5.1+).
  Window mode (default) or console mode (-NoGui). Remembers every choice in
  LnwZaTH.ini next to this script, then starts LnwZaTH.exe tuned for an
  AMD Radeon RX 9060 XT 16 GB, with a selectable maximum frame rate.
#>
[CmdletBinding()]
param(
    [switch]$NoGui,
    [switch]$ChangeFolder,
    [string]$GameDir,
    [ValidateSet('rx9060xt16-quality', 'rx9060xt16-balanced', 'rx9060xt16-performance', 'lowvram-8gb')]
    [string]$Preset,
    [ValidateSet('1080p', '1440p', '4k')]
    [string]$Resolution,
    [ValidateSet('30', '60', '90', '120', '144', 'unlimited')]
    [string]$MaxFps,
    [ValidateSet('framegen', 'native')]
    [string]$FpsMode,
    [ValidateSet('auto', 'off', '2x', '3x', '4x')]
    [string]$FrameGen,
    [switch]$ClearCache,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$IniPath = Join-Path $Root 'LnwZaTH.ini'
$DefaultIni = Join-Path $Root 'LnwZaTH.default.ini'
$GameExeName = 'game_scarlett_master.exe'
$Utf8 = New-Object System.Text.UTF8Encoding($false)

# ================================================================ presets
$Presets = [ordered]@{
    'rx9060xt16-quality'     = @{ Label = 'RX 9060 XT 16GB  -  Quality';     Short = 'FSR Quality';     Profile = 'series-x'; Scale = 'quality';     Stream = '' }
    'rx9060xt16-balanced'    = @{ Label = 'RX 9060 XT 16GB  -  Balanced';    Short = 'FSR Balanced';    Profile = 'series-x'; Scale = 'balanced';    Stream = '' }
    'rx9060xt16-performance' = @{ Label = 'RX 9060 XT 16GB  -  Performance'; Short = 'FSR Performance'; Profile = 'series-x'; Scale = 'performance'; Stream = '' }
    'lowvram-8gb'            = @{ Label = '8 GB card  (Series S profile)';    Short = 'FSR Balanced';    Profile = 'series-s'; Scale = 'balanced';    Stream = '2500' }
}
$Resolutions = @('1080p', '1440p', '4k')
$FpsChoices = @('30', '60', '90', '120', '144', 'unlimited')
$FrameGens = @('auto', 'off', '2x', '3x', '4x')
# The real (simulated) frame rate kept when frame generation reaches the target.
$SafeBaseFps = 60

# ================================================================ ini
$IniKeys = [ordered]@{
    game_dir = ''; preset = 'rx9060xt16-quality'; resolution = '1440p'
    max_fps = '120'; fps_mode = 'framegen'; frame_generation = 'auto'
    antilag2 = '1'; even_pacing = '1'; skip_intro = '0'; lift_30fps = '0'
    controls = 'auto'; display_mode = 'borderless'
    stream_budget = ''; card_budget = ''; pipeline_wait_ms = ''
    clear_cache_on_change = '1'; set_gpu_preference = '1'
}

function Read-Ini {
    $map = [ordered]@{}
    foreach ($k in $IniKeys.Keys) { $map[$k] = $IniKeys[$k] }
    foreach ($src in @($DefaultIni, $IniPath)) {
        if (-not (Test-Path -LiteralPath $src)) { continue }
        foreach ($line in [IO.File]::ReadAllLines($src, $Utf8)) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('#')) { continue }
            $i = $t.IndexOf('=')
            if ($i -lt 1) { continue }
            $k = $t.Substring(0, $i).Trim(); $v = $t.Substring($i + 1).Trim()
            if ($v -ne '' -or $k -eq 'game_dir' -or $k -like 'env.*' -or $k -like '*_budget' -or $k -eq 'pipeline_wait_ms') { $map[$k] = $v }
        }
    }
    if ($map['frame_generation'] -notin $FrameGens) { $map['frame_generation'] = 'auto' }
    if ($map['max_fps'] -notin $FpsChoices) { $map['max_fps'] = '120' }
    if ($map['fps_mode'] -notin @('framegen', 'native')) { $map['fps_mode'] = 'framegen' }
    if (-not $Presets.Contains($map['preset'])) { $map['preset'] = 'rx9060xt16-quality' }
    if ($map['resolution'] -notin $Resolutions) { $map['resolution'] = '1440p' }
    return $map
}

function Save-Ini($cfg) {
    $lines = @('; LnwZaTH launcher settings for this PC (written by LnwZaTH.ps1).',
        '; See LnwZaTH.default.ini for what each key means.')
    foreach ($k in $cfg.Keys) { $lines += ('{0}={1}' -f $k, $cfg[$k]) }
    [IO.File]::WriteAllText($IniPath, (($lines -join "`r`n") + "`r`n"), $Utf8)
}

# ================================================================ FPS plan
# How a "max FPS" choice becomes engine settings.
#  framegen (recommended): the game simulates at <= 60 FPS (its console rate) and
#     FSR frame generation multiplies the shown frames: 120 = 60 real x 2.
#  native (experimental): the game itself runs at the cap (LARP_FRAME_RATE);
#     game logic was tuned for 30/60 on console, so physics/animation may misbehave.
function Get-FpsPlan([string]$maxFps, [string]$mode, [string]$fg) {
    $unl = ($maxFps -eq 'unlimited')
    $max = if ($unl) { 1000 } else { [int]$maxFps }
    $plan = @{ FrameRate = ''; FrameGen = 'off'; Multiplier = 1; HighModes = $false; Summary = ''; Experimental = $false }
    if ($mode -eq 'native') {
        $plan.FrameRate = [string]$max
        if ($fg -match '^\dx$') { $plan.FrameGen = $fg; $plan.Multiplier = [int]$fg.Substring(0, 1) }
        $plan.HighModes = ($max -gt 60)
        $plan.Experimental = ($max -gt 60)
        $shown = if ($unl) { 'Unlimited' } else { "$max FPS" }
        $plan.Summary = if ($plan.Multiplier -gt 1) { "Native $shown x FG $($plan.FrameGen)" } else { "Native $shown" }
        if ($plan.Experimental) { $plan.Summary += '  (experimental)' }
        return $plan
    }
    # framegen mode
    if ($fg -eq 'off' -or (-not $unl -and $max -le $SafeBaseFps -and $fg -eq 'auto')) {
        $base = [math]::Min($max, $SafeBaseFps)
        $plan.FrameRate = [string]$base
        $plan.Summary = "$base FPS  (no frame generation needed)"
        return $plan
    }
    if ($fg -match '^\dx$') { $m = [int]$fg.Substring(0, 1) }
    elseif ($unl) { $m = 2 }
    else { $m = 2; while ($m -lt 4 -and [math]::Ceiling($max / $m) -gt $SafeBaseFps) { $m++ } }
    $base = if ($unl) { $SafeBaseFps } else { [int][math]::Min($SafeBaseFps, [math]::Round($max / $m)) }
    $plan.FrameRate = [string]$base
    $plan.FrameGen = "${m}x"; $plan.Multiplier = $m
    $plan.Summary = "{0} real FPS + FSR Frame Gen {1}x  =  {2} FPS" -f $base, $m, ($base * $m)
    return $plan
}

# ================================================================ checks
function Test-GameDir([string]$dir) {
    if (-not $dir) { return $false }
    return (Test-Path -LiteralPath (Join-Path $dir $GameExeName) -PathType Leaf)
}

function Select-GameFolder([string]$current) {
    Add-Type -AssemblyName System.Windows.Forms
    while ($true) {
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Select the game folder that contains $GameExeName"
        $dlg.ShowNewFolderButton = $false
        if ($current -and (Test-Path -LiteralPath $current)) { $dlg.SelectedPath = $current }
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        $sel = $dlg.SelectedPath.TrimEnd('\')
        if (Test-GameDir $sel) { return $sel }
        $r = [System.Windows.Forms.MessageBox]::Show("$GameExeName was not found in:`n$sel`n`nPick another folder?",
            'LnwZaTH', 'RetryCancel', 'Warning')
        if ($r -ne 'Retry') { return $null }
        $current = $sel
    }
}

function Find-Exe {
    foreach ($p in @((Join-Path $Root 'bin\LnwZaTH.exe'),
            (Join-Path $Root 'engine\target\release\LnwZaTH.exe'),
            (Join-Path $Root 'bin\larp.exe'))) {
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    return $null
}

function Test-FsrDlls { return (Test-Path -LiteralPath (Join-Path $Root 'bin\fsr\amd_fidelityfx_loader_dx12.dll')) }

function Get-RadeonInfo {
    $info = @{ Name = 'Unknown GPU'; Driver = '?'; VramGB = 0; IsAmd = $false; RefreshHz = 0 }
    try {
        $gpus = @(Get-CimInstance Win32_VideoController)
        $amd = @($gpus | Where-Object { $_.AdapterCompatibility -match 'Advanced Micro Devices|AMD' -or $_.Name -match 'Radeon' })
        $pick = @($amd | Where-Object { $_.Name -match 'RX' }) + $amd | Select-Object -First 1
        if (-not $pick) { $pick = $gpus | Select-Object -First 1 }
        if ($pick) {
            $info.Name = [string]$pick.Name
            $info.Driver = [string]$pick.DriverVersion
            $info.IsAmd = ($amd -contains $pick)
            $info.RefreshHz = [int]$pick.CurrentRefreshRate
            # Win32_VideoController.AdapterRAM is 32-bit (caps at 4 GB): read the 64-bit value from the driver key.
            $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
            foreach ($k in (Get-ChildItem -LiteralPath $class -ErrorAction SilentlyContinue)) {
                $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
                if ($p -and $p.DriverDesc -eq $info.Name -and $p.'HardwareInformation.qwMemorySize') {
                    $info.VramGB = [math]::Round([double]$p.'HardwareInformation.qwMemorySize' / 1GB)
                    break
                }
            }
        }
    } catch { }
    return $info
}

function Get-OsBuild { try { return [int](Get-CimInstance Win32_OperatingSystem).BuildNumber } catch { return 0 } }

function Set-HighPerformanceGpu([string]$exe) {
    try {
        $key = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        $cur = (Get-ItemProperty -Path $key -Name $exe -ErrorAction SilentlyContinue).$exe
        if ($cur -notmatch 'GpuPreference=2') { New-ItemProperty -Path $key -Name $exe -Value 'GpuPreference=2;' -PropertyType String -Force | Out-Null }
    } catch { Write-Host "Could not set the GPU preference: $($_.Exception.Message)" -ForegroundColor Yellow }
}

function Update-CacheStamp([string]$cacheDir, [string]$exe, [string]$driver, [bool]$enabled, [bool]$force) {
    $item = Get-Item -LiteralPath $exe
    $stamp = 'driver={0};exe={1}-{2}' -f $driver, $item.Length, $item.LastWriteTimeUtc.Ticks
    $stampFile = Join-Path $cacheDir '.lnwzath-stamp'
    $old = if (Test-Path -LiteralPath $stampFile) { [IO.File]::ReadAllText($stampFile).Trim() } else { $null }
    $hasData = @(Get-ChildItem -LiteralPath $cacheDir -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne '.lnwzath-stamp' }).Count -gt 0
    if ($hasData -and ($force -or ($enabled -and $old -and $old -ne $stamp))) {
        $prev = Join-Path $Root 'cache.prev'
        if (Test-Path -LiteralPath $prev) { Remove-Item -LiteralPath $prev -Recurse -Force }
        Rename-Item -LiteralPath $cacheDir -NewName 'cache.prev'
        New-Item -ItemType Directory -Path $cacheDir | Out-Null
        Write-Host 'Driver or LnwZaTH.exe changed: old cache moved to cache.prev\ (shaders compile again once).' -ForegroundColor Yellow
    }
    [IO.File]::WriteAllText($stampFile, $stamp, $Utf8)
}

# ================================================================ launch
function Start-Game($cfg, $gpu, [bool]$forceClear) {
    $exe = Find-Exe
    if (-not $exe) { throw 'LnwZaTH.exe not found in bin\ (run build-LnwZaTH.cmd, or put a build in bin\).' }
    $gameDir = $cfg['game_dir']
    if (-not (Test-GameDir $gameDir)) { throw "$GameExeName not found in '$gameDir'. Use -ChangeFolder." }
    $preset = $Presets[$cfg['preset']]
    $plan = Get-FpsPlan $cfg['max_fps'] $cfg['fps_mode'] $cfg['frame_generation']

    foreach ($d in 'cache', 'data', 'logs', 'mods') {
        $p = Join-Path $Root $d; if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p | Out-Null }
    }
    $cacheDir = Join-Path $Root 'cache'
    Update-CacheStamp $cacheDir $exe $gpu.Driver ($cfg['clear_cache_on_change'] -eq '1') $forceClear
    if ($cfg['set_gpu_preference'] -eq '1') { Set-HighPerformanceGpu $exe }

    Get-ChildItem Env: | Where-Object { $_.Name -like 'LARP_*' } | ForEach-Object { Remove-Item -LiteralPath ("Env:" + $_.Name) }
    $bin = Split-Path -Parent $exe
    $envs = [ordered]@{
        LARP_GAME_DIR         = $gameDir
        LARP_CACHE_DIR        = $cacheDir
        LARP_DATA_DIR         = (Join-Path $Root 'data')
        LARP_FSR_PATH         = (Join-Path $Root 'bin\fsr')
        LARP_UPSCALER         = 'fsr'
        LARP_UPSCALER_SCALE   = $preset.Scale
        LARP_RESOLUTION       = $cfg['resolution']
        LARP_DISPLAY_MODE     = $cfg['display_mode']
        LARP_CONTROLS         = $cfg['controls']
        LARP_FRAME_RATE       = $plan.FrameRate
        LARP_FRAME_GENERATION = $plan.FrameGen
    }
    if ($plan.FrameGen -ne 'off') {
        $envs['LARP_FRAME_GENERATOR'] = 'fsr'
        $envs['LARP_ANTILAG2'] = '0'   # the engine turns Anti-Lag 2 off under frame generation anyway
    } else {
        $envs['LARP_ANTILAG2'] = if ($gpu.IsAmd -and $cfg['antilag2'] -eq '1') { '1' } else { '0' }
    }
    if ($cfg['even_pacing'] -eq '1') { $envs['LARP_EVEN_PACING'] = '1' }
    if ($cfg['skip_intro'] -eq '1') { $envs['LARP_SKIP_INTRO'] = '1' }
    if ($plan.HighModes) { $envs['LARP_HIGH_REFRESH_MODES'] = '1' }
    if ($cfg['lift_30fps'] -eq '1' -and [int]$plan.FrameRate -gt 60) { $envs['LARP_FRAME_RATE_ALL'] = '1' }
    foreach ($sr in @((Join-Path $bin 'shader-replace'), (Join-Path $Root 'engine\target\shader-replace'))) {
        if (Test-Path -LiteralPath $sr) { $envs['LARP_SHADER_REPLACE'] = $sr; break }
    }
    $controlsIni = Join-Path $Root 'controls.ini'
    if (Test-Path -LiteralPath $controlsIni) { $envs['LARP_CONTROLS_INI'] = $controlsIni }
    if ($cfg['pipeline_wait_ms']) { $envs['LARP_PIPELINE_WAIT_MS'] = $cfg['pipeline_wait_ms'] }
    # LARP_PRELOAD_THREADS is deliberately NOT set: unset, the engine caps
    # shader-compile workers at 8 on AMD (amdxc64.dll crashes under heavy load).
    foreach ($k in @($cfg.Keys)) { if ($k -like 'env.LARP_*') { $envs[$k.Substring(4)] = $cfg[$k] } }
    foreach ($k in $envs.Keys) { if ([string]$envs[$k] -ne '') { Set-Item -LiteralPath ("Env:" + $k) -Value ([string]$envs[$k]) } }

    $runArgs = @('run', (Join-Path $gameDir $GameExeName), '--console', $preset.Profile, '--execute')
    $stream = if ($cfg['stream_budget']) { $cfg['stream_budget'] } else { $preset.Stream }
    if ($stream) { $runArgs += @('--stream-budget', $stream) }
    if ($cfg['card_budget']) { $runArgs += @('--card-budget', $cfg['card_budget']) }

    if (-not (Test-FsrDlls)) {
        Write-Host 'WARNING: bin\fsr\amd_fidelityfx_loader_dx12.dll is missing: FSR upscaling and FSR frame generation' -ForegroundColor Yellow
        Write-Host '         are off, so frame-gen FPS targets cannot be reached. Copy the AMD FSR runtime DLLs into bin\fsr\.' -ForegroundColor Yellow
    }
    $build = Get-OsBuild
    if ($build -gt 0 -and $build -lt 26100) {
        Write-Host "NOTE: Windows build $build. D3D12 GPU upload heaps need Windows 11 24H2 (26100+) and Smart Access Memory on." -ForegroundColor Yellow
    }
    if ($gpu.RefreshHz -gt 0 -and $plan.Multiplier * [int]$plan.FrameRate -gt $gpu.RefreshHz -and $cfg['max_fps'] -ne 'unlimited') {
        Write-Host "NOTE: target is above the monitor's $($gpu.RefreshHz) Hz; extra frames tear or are not shown (FreeSync helps)." -ForegroundColor Yellow
    }

    Write-Host ''
    Write-Host '  LnwZaTH' -ForegroundColor Red
    Write-Host ("  GPU      : {0}  (driver {1}, {2} GB)" -f $gpu.Name, $gpu.Driver, $gpu.VramGB)
    Write-Host ("  Target   : {0}" -f $plan.Summary)
    Write-Host ("  Preset   : {0}  |  {1}" -f $preset.Label, $cfg['resolution'])
    Write-Host ("  Game     : {0}" -f $gameDir)
    Write-Host '  In-game  : F10 = settings, F9 = overlay (shows FPS)'
    Write-Host ''
    if ($DryRun) {
        foreach ($k in $envs.Keys) { if ([string]$envs[$k] -ne '') { Write-Host ("  {0}={1}" -f $k, $envs[$k]) } }
        Write-Host ("  & `"{0}`" {1}" -f $exe, ($runArgs -join ' '))
        return 0
    }
    $log = Join-Path (Join-Path $Root 'logs') ('LnwZaTH-{0:yyyyMMdd-HHmmss}.log' -f (Get-Date))
    Push-Location $Root
    try {
        & $exe @runArgs 2>&1 | Tee-Object -LiteralPath $log | Out-Host
        $rc = $LASTEXITCODE
    } finally { Pop-Location }
    if ($rc -ne 0) {
        Write-Host "LnwZaTH ended with code $rc. Bundling logs:" -ForegroundColor Yellow
        & $exe zip-logs | Out-Host
        Read-Host 'Press Enter to close' | Out-Null
    }
    return $rc
}

# ================================================================ GUI
$DarkTitleBar = @'
using System;
using System.Runtime.InteropServices;
public static class LnwDwm {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
    public static void Dark(IntPtr h) { int on = 1; DwmSetWindowAttribute(h, 20, ref on, 4); }
}
'@

function Show-Launcher($cfg, $gpu) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    try { Add-Type -TypeDefinition $DarkTitleBar -ErrorAction SilentlyContinue } catch { }
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $C = @{
        Bg = [System.Drawing.Color]::FromArgb(14, 14, 18); Card = [System.Drawing.Color]::FromArgb(26, 26, 33)
        Field = [System.Drawing.Color]::FromArgb(36, 36, 46); Line = [System.Drawing.Color]::FromArgb(56, 56, 70)
        Fg = [System.Drawing.Color]::FromArgb(240, 240, 245); Muted = [System.Drawing.Color]::FromArgb(150, 150, 165)
        Accent = [System.Drawing.Color]::FromArgb(237, 28, 36); Accent2 = [System.Drawing.Color]::FromArgb(255, 122, 0)
        Ok = [System.Drawing.Color]::FromArgb(74, 222, 128); Bad = [System.Drawing.Color]::FromArgb(248, 113, 113)
        Warn = [System.Drawing.Color]::FromArgb(251, 191, 36); Status = [System.Drawing.Color]::FromArgb(10, 10, 13)
    }
    $F = @{
        Ui = New-Object System.Drawing.Font('Segoe UI', 9.75); Small = New-Object System.Drawing.Font('Segoe UI', 8.75)
        Cap = New-Object System.Drawing.Font('Segoe UI Semibold', 8.25); Seg = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
        Logo = New-Object System.Drawing.Font('Segoe UI Black', 30, [System.Drawing.FontStyle]::Italic)
        Tag = New-Object System.Drawing.Font('Segoe UI Semibold', 10); Play = New-Object System.Drawing.Font('Segoe UI Black', 20)
        PlaySub = New-Object System.Drawing.Font('Segoe UI', 9.5)
    }
    $P = { param($x, $y) New-Object System.Drawing.Point($x, $y) }
    $S = { param($w, $h) New-Object System.Drawing.Size($w, $h) }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'LnwZaTH'; $form.ClientSize = & $S 900 660; $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false; $form.BackColor = $C.Bg; $form.ForeColor = $C.Fg; $form.Font = $F.Ui
    $form.Add_HandleCreated({ try { [LnwDwm]::Dark($form.Handle) } catch { } })

    # ---------------- header (gradient)
    $header = New-Object System.Windows.Forms.Panel
    $header.Location = & $P 0 0; $header.Size = & $S 900 112
    $header.Add_Paint({
        param($s, $e)
        $r = $s.ClientRectangle
        $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, [System.Drawing.Color]::FromArgb(120, 10, 16), [System.Drawing.Color]::FromArgb(14, 14, 18), 0.0)
        $e.Graphics.FillRectangle($br, $r); $br.Dispose()
        $bar = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Rectangle(0, 108, 900, 4)), $C.Accent, $C.Accent2, 0.0)
        $e.Graphics.FillRectangle($bar, 0, 108, 900, 4); $bar.Dispose()
    })
    $form.Controls.Add($header)
    $logo = New-Object System.Windows.Forms.Label
    $logo.Text = 'LnwZaTH'; $logo.Font = $F.Logo; $logo.ForeColor = [System.Drawing.Color]::White; $logo.BackColor = [System.Drawing.Color]::Transparent
    $logo.AutoSize = $true; $logo.Location = & $P 22 14; $header.Controls.Add($logo)
    $tag = New-Object System.Windows.Forms.Label
    $tag.Text = 'RX 9060 XT 16GB EDITION   |   UP TO 120+ FPS'; $tag.Font = $F.Tag; $tag.ForeColor = $C.Accent2; $tag.BackColor = [System.Drawing.Color]::Transparent
    $tag.AutoSize = $true; $tag.Location = & $P 28 72; $header.Controls.Add($tag)

    $badge = New-Object System.Windows.Forms.Label
    $vram = if ($gpu.VramGB) { "$($gpu.VramGB) GB" } else { '? GB' }
    $hz = if ($gpu.RefreshHz) { "  |  $($gpu.RefreshHz) Hz" } else { '' }
    $badge.Text = "$($gpu.Name)`r`n$vram  |  driver $($gpu.Driver)$hz"
    $badge.Font = $F.Small; $badge.ForeColor = $C.Fg; $badge.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 38)
    $badge.TextAlign = 'MiddleCenter'; $badge.Location = & $P 548 30; $badge.Size = & $S 330 50
    if ($gpu.IsAmd) { $badge.ForeColor = $C.Fg } else { $badge.ForeColor = $C.Warn }
    $header.Controls.Add($badge)

    # ---------------- helpers
    function New-Card([string]$title, $x, $y, $w, $h) {
        $card = New-Object System.Windows.Forms.Panel
        $card.Location = & $P $x $y; $card.Size = & $S $w $h; $card.BackColor = $C.Card
        $card.Add_Paint({ param($s, $e)
                $pen = New-Object System.Drawing.Pen($C.Line); $e.Graphics.DrawRectangle($pen, 0, 0, $s.Width - 1, $s.Height - 1); $pen.Dispose()
                $e.Graphics.FillRectangle((New-Object System.Drawing.SolidBrush($C.Accent)), 0, 0, 3, $s.Height) })
        $t = New-Object System.Windows.Forms.Label
        $t.Text = $title; $t.Font = $F.Cap; $t.ForeColor = $C.Muted; $t.AutoSize = $true; $t.Location = & $P 16 12
        $card.Controls.Add($t); $form.Controls.Add($card)
        return $card
    }
    function New-Combo($parent, $x, $y, $w, $items, $index) {
        $cb = New-Object System.Windows.Forms.ComboBox
        $cb.DropDownStyle = 'DropDownList'; $cb.FlatStyle = 'Flat'; $cb.BackColor = $C.Field; $cb.ForeColor = $C.Fg
        $cb.Location = & $P $x $y; $cb.Size = & $S $w 28
        foreach ($i in $items) { [void]$cb.Items.Add($i) }
        $cb.SelectedIndex = [math]::Max(0, $index); $parent.Controls.Add($cb); return $cb
    }
    function New-Caption($parent, $text, $x, $y) {
        $l = New-Object System.Windows.Forms.Label; $l.Text = $text; $l.ForeColor = $C.Muted; $l.Font = $F.Small
        $l.AutoSize = $true; $l.Location = & $P $x $y; $parent.Controls.Add($l)
    }
    function New-Segments($parent, $x, $y, $w, $h, $labels) {
        $btns = @(); $bw = [math]::Floor(($w - ($labels.Count - 1) * 6) / $labels.Count)
        for ($i = 0; $i -lt $labels.Count; $i++) {
            $b = New-Object System.Windows.Forms.Button
            $b.Text = $labels[$i]; $b.Font = $F.Seg; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderColor = $C.Line
            $b.BackColor = $C.Field; $b.ForeColor = $C.Fg; $b.Location = & $P ($x + $i * ($bw + 6)) $y; $b.Size = & $S $bw $h
            $b.Tag = $i; $b.Cursor = 'Hand'; $parent.Controls.Add($b); $btns += $b
        }
        return , $btns
    }
    function Set-Segment($btns, [int]$index) {
        foreach ($b in $btns) {
            $on = ($b.Tag -eq $index)
            $b.BackColor = if ($on) { $C.Accent } else { $C.Field }
            $b.FlatAppearance.BorderColor = if ($on) { $C.Accent } else { $C.Line }
        }
    }
    function New-Toggle($parent, $text, $x, $y, [bool]$on) {
        $c = New-Object System.Windows.Forms.CheckBox
        $c.Text = $text; $c.Checked = $on; $c.ForeColor = $C.Fg; $c.FlatStyle = 'Flat'; $c.AutoSize = $true
        $c.Location = & $P $x $y; $parent.Controls.Add($c); return $c
    }

    # ---------------- card: game folder (left top)
    $cGame = New-Card 'GAME FOLDER' 24 132 420 150
    $folder = New-Object System.Windows.Forms.TextBox
    $folder.Location = & $P 16 40; $folder.Size = & $S 290 28; $folder.ReadOnly = $true
    $folder.BackColor = $C.Field; $folder.ForeColor = $C.Fg; $folder.BorderStyle = 'FixedSingle'; $folder.Text = $cfg['game_dir']
    $cGame.Controls.Add($folder)
    $browse = New-Object System.Windows.Forms.Button
    $browse.Text = 'Browse...'; $browse.FlatStyle = 'Flat'; $browse.BackColor = $C.Field; $browse.ForeColor = $C.Fg
    $browse.FlatAppearance.BorderColor = $C.Line; $browse.Location = & $P 314 39; $browse.Size = & $S 90 28; $browse.Cursor = 'Hand'
    $cGame.Controls.Add($browse)
    $gameStatus = New-Object System.Windows.Forms.Label
    $gameStatus.AutoSize = $true; $gameStatus.Location = & $P 16 76; $cGame.Controls.Add($gameStatus)
    $openLink = New-Object System.Windows.Forms.LinkLabel
    $openLink.Text = 'Open folder'; $openLink.LinkColor = $C.Accent2; $openLink.ActiveLinkColor = $C.Accent; $openLink.AutoSize = $true
    $openLink.Location = & $P 16 108; $cGame.Controls.Add($openLink)
    $fsrLabel = New-Object System.Windows.Forms.Label
    $fsrLabel.AutoSize = $true; $fsrLabel.Location = & $P 120 108; $fsrLabel.Font = $F.Small; $cGame.Controls.Add($fsrLabel)

    # ---------------- card: performance target (right top)
    $cFps = New-Card 'MAX FPS' 456 132 420 150
    $fpsLabels = @('30', '60', '90', '120', '144', [string][char]0x221E)
    $fpsBtns = New-Segments $cFps 16 36 388 36 $fpsLabels
    $modeBtns = New-Segments $cFps 16 80 388 28 @('Frame Gen  (recommended)', 'Native  (experimental)')
    foreach ($b in $modeBtns) { $b.Font = $F.Small }
    $planLabel = New-Object System.Windows.Forms.Label
    $planLabel.AutoSize = $false; $planLabel.Size = & $S 388 22; $planLabel.Location = & $P 16 118; $planLabel.Font = $F.Small
    $cFps.Controls.Add($planLabel)

    # ---------------- card: graphics (left bottom)
    $cGfx = New-Card 'GRAPHICS' 24 296 420 176
    $keys = @($Presets.Keys)
    New-Caption $cGfx 'Preset' 16 36
    $presetBox = New-Combo $cGfx 16 54 388 @($keys | ForEach-Object { $Presets[$_].Label }) ([array]::IndexOf($keys, $cfg['preset']))
    New-Caption $cGfx 'Resolution' 16 94
    $resBox = New-Combo $cGfx 16 112 186 @('1080p', '1440p  (recommended)', '4K') ([array]::IndexOf($Resolutions, $cfg['resolution']))
    New-Caption $cGfx 'Frame Generation (FSR)' 218 94
    $fgBox = New-Combo $cGfx 218 112 186 @('Auto (from Max FPS)', 'Off', '2x', '3x', '4x') ([array]::IndexOf($FrameGens, $cfg['frame_generation']))

    # ---------------- card: quick toggles (right bottom)
    $cTog = New-Card 'QUICK TOGGLES' 456 296 420 176
    $tAnti = New-Toggle $cTog 'Anti-Lag 2  (when Frame Gen is off)' 16 38 ($cfg['antilag2'] -eq '1')
    $tPace = New-Toggle $cTog 'Even frame pacing  (smoother Frame Gen)' 16 62 ($cfg['even_pacing'] -eq '1')
    $tIntro = New-Toggle $cTog 'Skip intro movie' 16 86 ($cfg['skip_intro'] -eq '1')
    $tBorder = New-Toggle $cTog 'Borderless fullscreen' 220 86 ($cfg['display_mode'] -eq 'borderless')
    $tCache = New-Toggle $cTog 'Reset shader cache when the driver changes' 16 110 ($cfg['clear_cache_on_change'] -eq '1')
    $tLift = New-Toggle $cTog 'Lift 30 FPS scenes  (experimental, Native only)' 16 134 ($cfg['lift_30fps'] -eq '1')
    $tLift.ForeColor = $C.Warn

    # ---------------- play button
    $play = New-Object System.Windows.Forms.Button
    $play.Location = & $P 24 488; $play.Size = & $S 852 84; $play.FlatStyle = 'Flat'; $play.FlatAppearance.BorderSize = 0
    $play.Cursor = 'Hand'; $play.Text = ''
    $play.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
        $c1 = if ($s.Enabled) { $C.Accent } else { [System.Drawing.Color]::FromArgb(70, 70, 80) }
        $c2 = if ($s.Enabled) { $C.Accent2 } else { [System.Drawing.Color]::FromArgb(90, 90, 100) }
        $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush($s.ClientRectangle, $c1, $c2, 0.0)
        $g.FillRectangle($br, $s.ClientRectangle); $br.Dispose()
        $sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'
        $g.DrawString(([string][char]0x25B6 + '  PLAY'), $F.Play, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF(0, 10, $s.Width, 40)), $sf)
        $g.DrawString($script:playSub, $F.PlaySub, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF(0, 52, $s.Width, 22)), $sf)
    })
    $form.Controls.Add($play); $form.AcceptButton = $play

    # ---------------- status bar
    $status = New-Object System.Windows.Forms.Panel
    $status.Location = & $P 0 590; $status.Size = & $S 900 70; $status.BackColor = $C.Status
    $form.Controls.Add($status)
    $statusText = New-Object System.Windows.Forms.Label
    $statusText.AutoSize = $false; $statusText.Location = & $P 24 14; $statusText.Size = & $S 640 40; $statusText.Font = $F.Small
    $statusText.ForeColor = $C.Muted; $status.Controls.Add($statusText)
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = 'Saved to LnwZaTH.ini' + "`r`n" + 'F10 = settings   F9 = FPS overlay'; $hint.TextAlign = 'TopRight'
    $hint.AutoSize = $false; $hint.Location = & $P 660 14; $hint.Size = & $S 216 40; $hint.Font = $F.Small; $hint.ForeColor = $C.Muted
    $status.Controls.Add($hint)

    # ---------------- state + refresh
    $script:fpsIndex = [math]::Max(0, [array]::IndexOf($FpsChoices, $cfg['max_fps']))
    $script:modeIndex = if ($cfg['fps_mode'] -eq 'native') { 1 } else { 0 }
    $script:playSub = ''
    $refresh = {
        $ok = Test-GameDir $folder.Text
        if ($ok) { $gameStatus.Text = [string][char]0x2714 + "  $GameExeName found"; $gameStatus.ForeColor = $C.Ok }
        elseif ($folder.Text) { $gameStatus.Text = [string][char]0x2716 + "  $GameExeName not found here"; $gameStatus.ForeColor = $C.Bad }
        else { $gameStatus.Text = "Choose the folder that contains $GameExeName"; $gameStatus.ForeColor = $C.Muted }
        $openLink.Enabled = [bool]$folder.Text
        $fsrOk = Test-FsrDlls
        $fsrLabel.Text = if ($fsrOk) { 'FSR runtime: ready' } else { 'FSR runtime: missing in bin\fsr\' }
        $fsrLabel.ForeColor = if ($fsrOk) { $C.Ok } else { $C.Warn }
        Set-Segment $fpsBtns $script:fpsIndex
        Set-Segment $modeBtns $script:modeIndex
        $mode = if ($script:modeIndex -eq 1) { 'native' } else { 'framegen' }
        $plan = Get-FpsPlan $FpsChoices[$script:fpsIndex] $mode $FrameGens[$fgBox.SelectedIndex]
        $planLabel.Text = [string][char]0x2192 + '  ' + $plan.Summary
        $planLabel.ForeColor = if ($plan.Experimental) { $C.Warn } else { $C.Ok }
        $tLift.Enabled = ($mode -eq 'native')
        $presetShort = $Presets[$keys[$presetBox.SelectedIndex]].Short
        $target = if ($FpsChoices[$script:fpsIndex] -eq 'unlimited') { 'Unlimited FPS' } else { "$($FpsChoices[$script:fpsIndex]) FPS" }
        $script:playSub = '{0}  |  {1}  |  {2}' -f $target, $Resolutions[$resBox.SelectedIndex], $presetShort
        $exe = Find-Exe
        $play.Enabled = $ok -and [bool]$exe
        $statusText.Text = if (-not $exe) { 'LnwZaTH.exe not found in bin\  -  run build-LnwZaTH.cmd first.' }
        elseif (-not $ok) { 'Pick the game folder to enable PLAY.' }
        else { 'Ready.  ' + $plan.Summary + "`r`nGame: " + $folder.Text }
        $statusText.ForeColor = if ($play.Enabled) { $C.Fg } else { $C.Warn }
        $play.Invalidate()
    }
    foreach ($b in $fpsBtns) { $b.Add_Click({ param($s) $script:fpsIndex = [int]$s.Tag; & $refresh }) }
    foreach ($b in $modeBtns) { $b.Add_Click({ param($s) $script:modeIndex = [int]$s.Tag; & $refresh }) }
    foreach ($cb in @($presetBox, $resBox, $fgBox)) { $cb.Add_SelectedIndexChanged({ & $refresh }) }
    $browse.Add_Click({ $sel = Select-GameFolder $folder.Text; if ($sel) { $folder.Text = $sel; & $refresh } })
    $openLink.Add_LinkClicked({ if (Test-Path -LiteralPath $folder.Text) { Start-Process explorer.exe -ArgumentList ('"' + $folder.Text + '"') } })
    $script:launch = $false
    $play.Add_Click({ $script:launch = $true; $form.Close() })
    $form.Add_Shown({ if (-not $folder.Text) { $browse.PerformClick() } })
    & $refresh
    [void]$form.ShowDialog()

    $cfg['game_dir'] = $folder.Text
    $cfg['preset'] = $keys[$presetBox.SelectedIndex]
    $cfg['resolution'] = $Resolutions[$resBox.SelectedIndex]
    $cfg['max_fps'] = $FpsChoices[$script:fpsIndex]
    $cfg['fps_mode'] = if ($script:modeIndex -eq 1) { 'native' } else { 'framegen' }
    $cfg['frame_generation'] = $FrameGens[$fgBox.SelectedIndex]
    $cfg['antilag2'] = if ($tAnti.Checked) { '1' } else { '0' }
    $cfg['even_pacing'] = if ($tPace.Checked) { '1' } else { '0' }
    $cfg['skip_intro'] = if ($tIntro.Checked) { '1' } else { '0' }
    $cfg['display_mode'] = if ($tBorder.Checked) { 'borderless' } else { 'windowed' }
    $cfg['clear_cache_on_change'] = if ($tCache.Checked) { '1' } else { '0' }
    $cfg['lift_30fps'] = if ($tLift.Checked) { '1' } else { '0' }
    Save-Ini $cfg
    return $script:launch
}

# ================================================================ main
$firstRun = -not (Test-Path -LiteralPath $IniPath)
$cfg = Read-Ini
$gpu = Get-RadeonInfo
if ($firstRun -and $gpu.VramGB -gt 0 -and $gpu.VramGB -lt 12) { $cfg['preset'] = 'lowvram-8gb' }
if ($GameDir) { $cfg['game_dir'] = $GameDir.TrimEnd('\') }
if ($Preset) { $cfg['preset'] = $Preset }
if ($Resolution) { $cfg['resolution'] = $Resolution }
if ($MaxFps) { $cfg['max_fps'] = $MaxFps }
if ($FpsMode) { $cfg['fps_mode'] = $FpsMode }
if ($FrameGen) { $cfg['frame_generation'] = $FrameGen }

try {
    if ($NoGui) {
        if ($ChangeFolder -or -not (Test-GameDir $cfg['game_dir'])) {
            $sel = $null
            try { $sel = Select-GameFolder $cfg['game_dir'] } catch { $sel = Read-Host "Full path of the folder with $GameExeName" }
            if (-not (Test-GameDir $sel)) { throw "$GameExeName not found in '$sel'." }
            $cfg['game_dir'] = $sel
        }
        Save-Ini $cfg
        exit (Start-Game $cfg $gpu $ClearCache.IsPresent)
    } else {
        if ($ChangeFolder) { $s = Select-GameFolder $cfg['game_dir']; if ($s) { $cfg['game_dir'] = $s } }
        if (Show-Launcher $cfg $gpu) { exit (Start-Game $cfg $gpu $ClearCache.IsPresent) }
        exit 0
    }
} catch {
    Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red
    Read-Host 'Press Enter to close' | Out-Null
    exit 1
}
