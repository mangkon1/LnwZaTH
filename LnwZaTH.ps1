<#
  LnwZaTH launcher (Windows PowerShell 5.1+).
  Window mode (default) or console mode (-NoGui). Remembers the game folder and
  choices in LnwZaTH.ini next to this script, then starts LnwZaTH.exe with
  settings tuned for an AMD Radeon RX 9060 XT 16 GB.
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
    [ValidateSet('off', '2x', '3x', '4x')]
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

# ---------------------------------------------------------------- presets
# profile: console profile passed to --console; scale: LARP_UPSCALER_SCALE.
$Presets = [ordered]@{
    'rx9060xt16-quality'     = @{ Label = 'RX 9060 XT 16GB - Quality';     Profile = 'series-x'; Scale = 'quality';     Stream = '' }
    'rx9060xt16-balanced'    = @{ Label = 'RX 9060 XT 16GB - Balanced';    Profile = 'series-x'; Scale = 'balanced';    Stream = '' }
    'rx9060xt16-performance' = @{ Label = 'RX 9060 XT 16GB - Performance'; Profile = 'series-x'; Scale = 'performance'; Stream = '' }
    'lowvram-8gb'            = @{ Label = '8 GB card (Series S profile)';  Profile = 'series-s'; Scale = 'balanced';    Stream = '2500' }
}
$Resolutions = @('1080p', '1440p', '4k')
$FrameGens = @('off', '2x', '3x', '4x')

# ---------------------------------------------------------------- ini
function Read-Ini {
    $map = [ordered]@{}
    $src = if (Test-Path -LiteralPath $IniPath) { $IniPath } elseif (Test-Path -LiteralPath $DefaultIni) { $DefaultIni } else { $null }
    if ($src) {
        foreach ($line in [IO.File]::ReadAllLines($src, $Utf8)) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith(';') -or $t.StartsWith('#')) { continue }
            $i = $t.IndexOf('=')
            if ($i -lt 1) { continue }
            $map[$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
        }
    }
    foreach ($k in @('game_dir', 'preset', 'resolution', 'frame_generation', 'controls', 'display_mode',
            'stream_budget', 'card_budget', 'pipeline_wait_ms', 'clear_cache_on_change', 'set_gpu_preference')) {
        if (-not $map.Contains($k)) { $map[$k] = '' }
    }
    if (-not $map['preset']) { $map['preset'] = 'rx9060xt16-quality' }
    if (-not $map['resolution']) { $map['resolution'] = '1440p' }
    if (-not $map['frame_generation']) { $map['frame_generation'] = 'off' }
    if (-not $map['controls']) { $map['controls'] = 'auto' }
    if (-not $map['display_mode']) { $map['display_mode'] = 'borderless' }
    if ($map['clear_cache_on_change'] -eq '') { $map['clear_cache_on_change'] = '1' }
    if ($map['set_gpu_preference'] -eq '') { $map['set_gpu_preference'] = '1' }
    return $map
}

function Save-Ini($cfg) {
    $lines = @('; LnwZaTH launcher settings for this PC (written by LnwZaTH.ps1).',
        '; See LnwZaTH.default.ini for what each key means.')
    foreach ($k in $cfg.Keys) { $lines += ('{0}={1}' -f $k, $cfg[$k]) }
    [IO.File]::WriteAllText($IniPath, (($lines -join "`r`n") + "`r`n"), $Utf8)
}

# ---------------------------------------------------------------- checks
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

function Get-RadeonInfo {
    $info = @{ Name = ''; Driver = ''; VramGB = 0; IsAmd = $false }
    try {
        $gpus = @(Get-CimInstance Win32_VideoController)
        $amd = @($gpus | Where-Object { $_.AdapterCompatibility -match 'Advanced Micro Devices|AMD' -or $_.Name -match 'Radeon' })
        # Prefer a discrete RX card over an integrated Radeon.
        $pick = @($amd | Where-Object { $_.Name -match 'RX' }) + $amd | Select-Object -First 1
        if (-not $pick) { $pick = $gpus | Select-Object -First 1 }
        if ($pick) {
            $info.Name = [string]$pick.Name
            $info.Driver = [string]$pick.DriverVersion
            $info.IsAmd = ($amd -contains $pick)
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

function Get-OsBuild {
    try { return [int](Get-CimInstance Win32_OperatingSystem).BuildNumber } catch { return 0 }
}

function Set-HighPerformanceGpu([string]$exe) {
    # Same setting as Windows Settings > System > Display > Graphics > High performance (per user).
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
        Write-Host 'Driver or LnwZaTH.exe changed: old cache moved to cache.prev\ (shaders will compile again once).' -ForegroundColor Yellow
    }
    [IO.File]::WriteAllText($stampFile, $stamp, $Utf8)
}

# ---------------------------------------------------------------- launch
function Start-Game($cfg, $gpu, [bool]$forceClear) {
    $exe = Find-Exe
    if (-not $exe) { throw 'LnwZaTH.exe not found in bin\ (run build-LnwZaTH.cmd, or put a release build in bin\).' }
    $gameDir = $cfg['game_dir']
    if (-not (Test-GameDir $gameDir)) { throw "$GameExeName not found in '$gameDir'. Use -ChangeFolder." }
    $preset = $Presets[$cfg['preset']]
    if (-not $preset) { $preset = $Presets['rx9060xt16-quality'] }

    foreach ($d in 'cache', 'data', 'logs', 'mods') {
        $p = Join-Path $Root $d; if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p | Out-Null }
    }
    $cacheDir = Join-Path $Root 'cache'
    Update-CacheStamp $cacheDir $exe $gpu.Driver ($cfg['clear_cache_on_change'] -eq '1') $forceClear
    if ($cfg['set_gpu_preference'] -eq '1') { Set-HighPerformanceGpu $exe }

    # Start from a clean slate: no inherited LARP_* variables.
    Get-ChildItem Env: | Where-Object { $_.Name -like 'LARP_*' } | ForEach-Object { Remove-Item -LiteralPath ("Env:" + $_.Name) }
    $bin = Split-Path -Parent $exe
    $envs = [ordered]@{
        LARP_GAME_DIR       = $gameDir
        LARP_CACHE_DIR      = $cacheDir
        LARP_DATA_DIR       = (Join-Path $Root 'data')
        LARP_FSR_PATH       = (Join-Path $Root 'bin\fsr')
        LARP_UPSCALER       = 'fsr'
        LARP_UPSCALER_SCALE = $preset.Scale
        LARP_RESOLUTION     = $cfg['resolution']
        LARP_DISPLAY_MODE   = $cfg['display_mode']
        LARP_CONTROLS       = $cfg['controls']
    }
    # Shader replacements: the release layout (bin\shader-replace) or a fresh source build.
    foreach ($sr in @((Join-Path $bin 'shader-replace'), (Join-Path $Root 'engine\target\shader-replace'))) {
        if (Test-Path -LiteralPath $sr) { $envs['LARP_SHADER_REPLACE'] = $sr; break }
    }
    $controlsIni = Join-Path $Root 'controls.ini'
    if (Test-Path -LiteralPath $controlsIni) { $envs['LARP_CONTROLS_INI'] = $controlsIni }
    if ($cfg['frame_generation'] -and $cfg['frame_generation'] -ne 'off') {
        $envs['LARP_FRAME_GENERATION'] = $cfg['frame_generation']
        $envs['LARP_FRAME_GENERATOR'] = 'fsr'
        $envs['LARP_ANTILAG2'] = '0'      # the engine turns Anti-Lag 2 off under frame generation anyway
    } else {
        $envs['LARP_FRAME_GENERATION'] = 'off'
        $envs['LARP_ANTILAG2'] = if ($gpu.IsAmd) { '1' } else { '0' }
    }
    if ($cfg['pipeline_wait_ms']) { $envs['LARP_PIPELINE_WAIT_MS'] = $cfg['pipeline_wait_ms'] }
    # NOTE: LARP_PRELOAD_THREADS is deliberately NOT set: unset, the engine caps
    # shader-compile workers at 8 on AMD (amdxc64.dll crashes under heavy parallel load).
    foreach ($k in $cfg.Keys) {
        if ($k -like 'env.LARP_*') { $envs[$k.Substring(4)] = $cfg[$k] }
    }
    foreach ($k in $envs.Keys) { Set-Item -LiteralPath ("Env:" + $k) -Value ([string]$envs[$k]) }

    $runArgs = @('run', (Join-Path $gameDir $GameExeName), '--console', $preset.Profile, '--execute')
    $stream = if ($cfg['stream_budget']) { $cfg['stream_budget'] } else { $preset.Stream }
    if ($stream) { $runArgs += @('--stream-budget', $stream) }
    if ($cfg['card_budget']) { $runArgs += @('--card-budget', $cfg['card_budget']) }

    if (-not (Test-Path -LiteralPath (Join-Path $Root 'bin\fsr\amd_fidelityfx_loader_dx12.dll'))) {
        Write-Host 'WARNING: bin\fsr\amd_fidelityfx_loader_dx12.dll is missing: FSR upscaling/frame generation will be off and the' -ForegroundColor Yellow
        Write-Host '         game falls back to its own upscaler (slower). Copy the AMD FSR runtime DLLs into bin\fsr\.' -ForegroundColor Yellow
    }
    $build = Get-OsBuild
    if ($build -gt 0 -and $build -lt 26100) {
        Write-Host "NOTE: Windows build $build. D3D12 GPU upload heaps need Windows 11 24H2 (26100+) and Smart Access Memory on." -ForegroundColor Yellow
    }

    Write-Host ''
    Write-Host '  LnwZaTH' -ForegroundColor Cyan
    Write-Host ("  GPU      : {0}  (driver {1}, {2} GB)" -f $gpu.Name, $gpu.Driver, $gpu.VramGB)
    Write-Host ("  Preset   : {0}  |  {1}  |  FG {2}" -f $preset.Label, $cfg['resolution'], $cfg['frame_generation'])
    Write-Host ("  Game     : {0}" -f $gameDir)
    Write-Host '  In-game  : F10 = settings, F9 = overlay'
    Write-Host ''
    if ($DryRun) {
        foreach ($k in $envs.Keys) { Write-Host ("  {0}={1}" -f $k, $envs[$k]) }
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

# ---------------------------------------------------------------- GUI
function Show-Launcher($cfg, $gpu) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $bg = [System.Drawing.Color]::FromArgb(24, 24, 28); $panel = [System.Drawing.Color]::FromArgb(36, 36, 42)
    $fg = [System.Drawing.Color]::FromArgb(235, 235, 240); $muted = [System.Drawing.Color]::FromArgb(150, 150, 160)
    $red = [System.Drawing.Color]::FromArgb(237, 28, 36)
    $font = New-Object System.Drawing.Font('Segoe UI', 10)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'LnwZaTH'; $form.ClientSize = New-Object System.Drawing.Size(560, 430)
    $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false
    $form.BackColor = $bg; $form.ForeColor = $fg; $form.Font = $font

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'LnwZaTH'; $title.Font = New-Object System.Drawing.Font('Segoe UI', 22, [System.Drawing.FontStyle]::Bold)
    $title.ForeColor = $red; $title.AutoSize = $true; $title.Location = New-Object System.Drawing.Point(20, 14)
    $form.Controls.Add($title)
    $sub = New-Object System.Windows.Forms.Label
    $vram = if ($gpu.VramGB) { "$($gpu.VramGB) GB" } else { '? GB' }
    $sub.Text = "{0}  |  driver {1}  |  {2}" -f $gpu.Name, $gpu.Driver, $vram
    $sub.ForeColor = $muted; $sub.AutoSize = $true; $sub.Location = New-Object System.Drawing.Point(23, 58)
    $form.Controls.Add($sub)

    function New-Label($text, $y, $x = 22) {
        $l = New-Object System.Windows.Forms.Label; $l.Text = $text; $l.ForeColor = $muted; $l.AutoSize = $true
        $l.Location = New-Object System.Drawing.Point($x, $y); $form.Controls.Add($l)
    }
    New-Label 'Game folder' 94
    $folder = New-Object System.Windows.Forms.TextBox
    $folder.Location = New-Object System.Drawing.Point(22, 116); $folder.Size = New-Object System.Drawing.Size(410, 26)
    $folder.ReadOnly = $true; $folder.BackColor = $panel; $folder.ForeColor = $fg; $folder.BorderStyle = 'FixedSingle'
    $folder.Text = $cfg['game_dir']; $form.Controls.Add($folder)
    $browse = New-Object System.Windows.Forms.Button
    $browse.Text = 'Browse...'; $browse.Location = New-Object System.Drawing.Point(442, 114); $browse.Size = New-Object System.Drawing.Size(96, 29)
    $browse.FlatStyle = 'Flat'; $browse.BackColor = $panel; $browse.ForeColor = $fg; $form.Controls.Add($browse)
    $status = New-Object System.Windows.Forms.Label
    $status.AutoSize = $true; $status.Location = New-Object System.Drawing.Point(22, 148); $form.Controls.Add($status)

    New-Label 'Preset' 182
    $preset = New-Object System.Windows.Forms.ComboBox
    $preset.DropDownStyle = 'DropDownList'; $preset.Location = New-Object System.Drawing.Point(22, 204); $preset.Size = New-Object System.Drawing.Size(516, 28)
    $preset.BackColor = $panel; $preset.ForeColor = $fg; $preset.FlatStyle = 'Flat'
    $keys = @($Presets.Keys)
    foreach ($k in $keys) { [void]$preset.Items.Add($Presets[$k].Label) }
    $preset.SelectedIndex = [math]::Max(0, [array]::IndexOf($keys, $cfg['preset'])); $form.Controls.Add($preset)

    New-Label 'Resolution' 244
    $res = New-Object System.Windows.Forms.ComboBox
    $res.DropDownStyle = 'DropDownList'; $res.Location = New-Object System.Drawing.Point(22, 266); $res.Size = New-Object System.Drawing.Size(250, 28)
    $res.BackColor = $panel; $res.ForeColor = $fg; $res.FlatStyle = 'Flat'
    foreach ($r in $Resolutions) { [void]$res.Items.Add($r) }
    $res.SelectedIndex = [math]::Max(0, [array]::IndexOf($Resolutions, $cfg['resolution'])); $form.Controls.Add($res)

    New-Label 'Frame Generation (FSR)' 244 288
    $fgBox = New-Object System.Windows.Forms.ComboBox
    $fgBox.DropDownStyle = 'DropDownList'; $fgBox.Location = New-Object System.Drawing.Point(288, 266); $fgBox.Size = New-Object System.Drawing.Size(250, 28)
    $fgBox.BackColor = $panel; $fgBox.ForeColor = $fg; $fgBox.FlatStyle = 'Flat'
    foreach ($f in @('Off  (Anti-Lag 2 on)', 'On 2x', 'On 3x', 'On 4x')) { [void]$fgBox.Items.Add($f) }
    $fgBox.SelectedIndex = [math]::Max(0, [array]::IndexOf($FrameGens, $cfg['frame_generation'])); $form.Controls.Add($fgBox)

    $play = New-Object System.Windows.Forms.Button
    $play.Text = 'PLAY'; $play.Font = New-Object System.Drawing.Font('Segoe UI', 16, [System.Drawing.FontStyle]::Bold)
    $play.Location = New-Object System.Drawing.Point(22, 320); $play.Size = New-Object System.Drawing.Size(516, 60)
    $play.FlatStyle = 'Flat'; $play.FlatAppearance.BorderSize = 0; $play.BackColor = $red; $play.ForeColor = [System.Drawing.Color]::White
    $form.Controls.Add($play); $form.AcceptButton = $play
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = 'Settings are saved to LnwZaTH.ini  |  F10 in game = settings'
    $hint.ForeColor = $muted; $hint.AutoSize = $true; $hint.Location = New-Object System.Drawing.Point(22, 396); $form.Controls.Add($hint)

    $refresh = {
        if (Test-GameDir $folder.Text) {
            $status.Text = [char]0x2714 + " $GameExeName found"; $status.ForeColor = [System.Drawing.Color]::FromArgb(80, 200, 120); $play.Enabled = $true
        } elseif ($folder.Text) {
            $status.Text = [char]0x2716 + " $GameExeName not found in this folder"; $status.ForeColor = [System.Drawing.Color]::FromArgb(255, 110, 110); $play.Enabled = $false
        } else {
            $status.Text = 'Choose the folder that contains ' + $GameExeName; $status.ForeColor = $muted; $play.Enabled = $false
        }
    }
    & $refresh
    $browse.Add_Click({ $s = Select-GameFolder $folder.Text; if ($s) { $folder.Text = $s; & $refresh } })
    $script:launch = $false
    $play.Add_Click({ $script:launch = $true; $form.Close() })
    $form.Add_Shown({ if (-not $folder.Text) { $browse.PerformClick() } })
    [void]$form.ShowDialog()

    $cfg['game_dir'] = $folder.Text
    $cfg['preset'] = $keys[$preset.SelectedIndex]
    $cfg['resolution'] = $Resolutions[$res.SelectedIndex]
    $cfg['frame_generation'] = $FrameGens[$fgBox.SelectedIndex]
    Save-Ini $cfg
    return $script:launch
}

# ---------------------------------------------------------------- main
$cfg = Read-Ini
$firstRun = -not (Test-Path -LiteralPath $IniPath)
$gpu = Get-RadeonInfo
if ($firstRun -and $gpu.VramGB -gt 0 -and $gpu.VramGB -lt 12) { $cfg['preset'] = 'lowvram-8gb' }
if ($GameDir) { $cfg['game_dir'] = $GameDir.TrimEnd('\') }
if ($Preset) { $cfg['preset'] = $Preset }
if ($Resolution) { $cfg['resolution'] = $Resolution }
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
