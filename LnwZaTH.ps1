<#
  LnwZaTH launcher (Windows PowerShell 5.1+).
  Window mode (default) or console mode (-NoGui). Remembers every choice in
  LnwZaTH.ini next to this script, then starts LnwZaTH.exe tuned for the card
  it finds: NVIDIA GeForce RTX 4070 12 GB by default (DLSS, DLSS frame generation),
  AMD Radeon cards (FSR, AMD-only rules), or a low-end preset on weak
  PCs, with a selectable maximum frame rate.
#>
[CmdletBinding()]
param(
    [switch]$NoGui,
    [switch]$ChangeFolder,
    [string]$GameDir,
    [ValidatePattern('^(?i)(auto|rtx4070-12-(quality|balanced|performance)|amd16-(quality|balanced|performance)|rx\d+xt16-(quality|balanced|performance)|lowvram-8gb|lowend)$')]
    [string]$Preset,
    [ValidateSet('1080p', '1440p', '4k')]
    [string]$Resolution,
    [ValidateSet('30', '60', '90', '120', '144', 'unlimited')]
    [string]$MaxFps,
    [ValidateSet('framegen', 'native')]
    [string]$FpsMode,
    [ValidateSet('auto', 'off', '2x', '3x', '4x', '5x', '6x')]
    [string]$FrameGen,
    [switch]$ClearCache,
    [ValidateSet('off', 'light', 'detailed')]
    [string]$PerfLog,
    [switch]$Analyze,
    [ValidateSet('auto', 'cpu-saver', 'balanced', 'gpu-max', 'ps5-fidelity')]
    [string]$PerfMode,
    [switch]$DryRun,
    [ValidateSet('th', 'en')]
    [string]$Language,
    # P0/P1 performance commands (see docs/PERF_RESULTS.md).
    [string[]]$PerfSet,
    [switch]$PerfStatus,
    [switch]$PerfBackup,
    [switch]$PerfRollback,
    [string]$PerfRestoreIni,
    [switch]$PerfResetSafeMode,
    [switch]$PerfBaseline,
    # Opt-in self-update (auto_update=on in the ini or -AutoUpdate). Off by default; -NoAutoUpdate always wins.
    [switch]$AutoUpdate,
    [switch]$NoAutoUpdate,
    # P2/P5 tools: settings export/import, diagnostics export, offline update package, budget/benchmark,
    # community presets, system checklist, read-only game scan, calibration.
    [string]$ExportSettings,
    [string]$ImportSettings,
    [string]$ExportDiagnostics,
    [string]$OfflineUpdate,
    [string]$OfflineUpdateSha256,
    [switch]$PerfBudget,
    [string]$PerfAnalyzeFrames,
    [switch]$PerfCommunity,
    [string]$PerfApplyCommunity,
    [string]$PerfCalibrate,
    [switch]$SysChecklist,
    [string]$ScanGame
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
# Self-update (opt-in, off by default): loaded here, called after the ini is read so auto_update=on decides.
$updFile = Join-Path $Root 'LnwZaTH-Updater.ps1'
if (Test-Path -LiteralPath $updFile) { try { . $updFile } catch { } }
$IniPath = Join-Path $Root 'LnwZaTH.ini'
$DefaultIni = Join-Path $Root 'LnwZaTH.default.ini'
$GameExeName = 'game_scarlett_master.exe'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
# settings.ini reading/writing, backups and restore (keeps every line as it is).
. (Join-Path $Root 'LnwZaTH-Settings.ps1')
. (Join-Path $Root 'lang\LnwZaTH-Lang.ps1')
# Language packs (menu / subtitle languages): catalog lookup, verified download, safe install/remove.
. (Join-Path $Root 'LnwZaTH-LangPack.ps1')
# "Import game": checks an existing game folder (files, title id, disk, path). Never downloads anything.
. (Join-Path $Root 'import-check.ps1')
# Pre-flight: checks the runtime components a launch needs and fetches missing ones from pinned HTTPS sources.
. (Join-Path $Root 'LnwZaTH-Runtimes.ps1')
# GPU vendor detection, low-end guard, PC check, NVIDIA shader heap, crash advice.
. (Join-Path $Root 'LnwZaTH-System.ps1')
# Optimization plan P0/P1: safety (backup, rollback, crash guard), [perf] settings, apply, benchmark.
. (Join-Path $Root 'LnwZaTH-Safety.ps1')
. (Join-Path $Root 'LnwZaTH-Perf.ps1')
. (Join-Path $Root 'LnwZaTH-Perf-Apply.ps1')
. (Join-Path $Root 'LnwZaTH-Perf-Detect.ps1')
. (Join-Path $Root 'LnwZaTH-Perf-Budget.ps1')
. (Join-Path $Root 'LnwZaTH-Perf-Game.ps1')
. (Join-Path $Root 'LnwZaTH-Live.ps1')
. (Join-Path $Root 'LnwZaTH-Benchmark.ps1')
. (Join-Path $Root 'LnwZaTH-Ui.ps1')
# Dashboard shell (mockup redesign): sidebar tabs, hardware budget, Pro Mode [perf] controls, backup / rollback page.
. (Join-Path $Root 'LnwZaTH-Ui-Dash.ps1')
$Catalog = Read-SettingsCatalog (Join-Path $Root 'LnwZaTH.settings-catalog.txt')
# Options of settings.ini the launcher's own controls choose.
# Performance modes. A setting cannot move the CPU's draw preparation to the GPU, so:
#  cpu-saver : options that cut draws / CPU work per frame (draw distance, grass, shadow
#              casters, reflections, ray-traced moving shadows), compile workers 4 if left on auto.
#              The process priority is no longer raised: the engine sets its own thread priorities.
#  gpu-light : (Auto only, when the last session was GPU-bound) the game's values except
#              rt_dynamic_shadows=off (ray-traced moving shadows: ~30% FPS in close-ups/driving
#              on RDNA4, larp-amd #522).
#  balanced  : the game's own values (keys a mode changed go back to the original file's).
#  gpu-max   : spend spare GPU time on picture (textures, volumetrics, soft and RT shadows);
#              meant for CPU-bound runs, where the FPS is set by the CPU anyway.
#  ps5-fidelity : the "PS5-class fidelity at 30 FPS" preset (safe redesign): tested picture-page keys
#              only (texture full, upscaler sharpening 0.2, crowd/traffic 50%), DLSS/FSR Quality
#              with the DLSS 4.5 transformer preset K, locked 30 FPS target.
#              The engine's "Untested" high/ultra keys are an explicit opt-in (ps5_fidelity_untested=on).
#  auto      : picks one of them from the last analysed session (analysis.json).
# Unless noted above, these keys are on the engine's "Untested" page: the title reads them, the effect is not verified.
$ModeNames = @('auto', 'cpu-saver', 'balanced', 'gpu-max', 'ps5-fidelity')
$ModeSettings = @{
    'cpu-saver' = [ordered]@{ object_detail_distance = '0.75'; grass_lod = '0.5'; shadow_grass_shadows = 'low'; shadow_long_shadows = 'off'; local_shadow_quality = 'medium'; reflection_quality = 'medium'; mirror_quality = 'medium'; vehicle_hd_count = '2'; rt_dynamic_shadows = 'off' }
    'gpu-light' = [ordered]@{ rt_dynamic_shadows = 'off' }
    # CPU assist (round 6): only the CPU-side load of a busy street. Draw/LOD distance and grass
    # draws, long and grass shadow casters (more draw calls per cascade), local shadow casters,
    # mirror/reflection passes (they draw the scene again on the CPU), HD vehicles, and the
    # crowd/traffic density (fewer peds and cars to simulate and draw; F10 rows, ported hooks).
    # Textures, resolution, volumetrics, RT and the upscaler stay as they are (GPU side).
    'cpu-assist' = [ordered]@{ object_detail_distance = '0.75'; grass_lod = '0.5'; shadow_grass_shadows = 'low'; shadow_long_shadows = 'off'; local_shadow_quality = 'medium'; reflection_quality = 'medium'; mirror_quality = 'medium'; vehicle_hd_count = '2'; particle_quality = 'medium'; crowd_density = '65%'; traffic_density = '75%' }
    'gpu-max'   = [ordered]@{ texture_detail = 'full'; texture_distance_all = '1.5'; volumetrics_quality = 'ultra'; volumetrics_lighting_quality = 'ultra'; shadow_soft_shadows = 'ultra'; rt_directional_shadows = 'high'; rt_local_shadows = 'high' }
    # PS5-class fidelity (experience card ps5_fidelity30): FPS cap unlocked, DLSS FG 2x + Reflex Boost,
    # picture set on the tested keys below (DLSS 4.5 preset K + sharpening 0.2). SAFE DEFAULT: only keys from the
    # engine's tested "picture" page (LnwZaTH.settings-catalog.txt). The earlier version wrote 27
    # "Untested" page keys (texture distances/streaming high, ultra shadows/volumetrics, RT shadows)
    # on top of a 3000 MB stream budget and starved texture streaming on the test PC (millions of
    # refused streamed-texture requests -> missing/grey blocks). Those keys now live in
    # $Ps5UntestedSettings and are written only when ps5_fidelity_untested=on.
    'ps5-fidelity' = [ordered]@{
        texture_detail = 'full'; upscaler_sharpening = '0.2'; crowd_density = '50%'; traffic_density = '50%'
    }
}
# Opt-in only (ini key ps5_fidelity_untested, default off): the high/ultra keys from the engine's
# "Untested" page. They are read by the title but their effect is not independently verified and the
# real-session test showed texture streaming starvation with a small stream budget.
$Ps5UntestedSettings = [ordered]@{
    texture_streaming_quality = 'high'
    texture_distance_all = '1.5'; texture_distance_buildings = '1.5'; texture_distance_objects = '1.5'; texture_distance_hd_models = '1.5'; texture_distance_distant = '2'
    directional_shadow_quality = 'high'; shadow_soft_shadows = 'ultra'; shadow_long_shadows = 'on'; shadow_grass_shadows = 'high'; shadow_alpha_shadow_quality = 'high'; local_shadow_quality = 'high'
    volumetrics_quality = 'ultra'; volumetrics_lighting_quality = 'ultra'
    global_illumination_quality = 'high'; reflection_quality = 'high'; mirror_quality = 'high'
    water_quality = 'high'; water_lighting_quality = 'high'; particle_quality = 'high'; decal_quality = 'high'; tree_quality = 'high'
    grass_lod = '1'; object_detail_distance = '1'
    rt_directional_shadows = 'high'; rt_local_shadows = 'high'
    vehicle_hd_count = '4'
}
$ManagedKeys = @('resolution', 'frame_rate', 'upscaler', 'upscaler_mode', 'frame_generation', 'frame_generator', 'antilag2')

# ================================================================ presets
# Upscaler: dlss | fsr | auto (DLSS on NVIDIA when bin\dlss has it, else FSR). Vendor: the card
# the preset is for ('' = any); a preset for the other vendor is swapped at start (Resolve-Preset).
# RTX 4070 12 GB (round 6): Series S is the most stable profile on 10-12 GB cards (engine
# docs/recommended-settings.md: Series S, 5 reports; 2 run Series X on a 4070; and the
# community's RTX 4070 reports), so Balanced is the default; Quality is Series X with the
# docs' 12 GB stream budget (3000 MB) and needs VRAM headroom; Performance trades picture.
# Older versions named the AMD presets after one card model. Map those saved or
# command-line names to the generic amd16-* names so old settings keep working.
function Convert-LegacyPreset([string]$key) {
    if ($key -and $key -match '^(?i)rx\d+xt16-(quality|balanced|performance)$') { return ('amd16-' + $Matches[1].ToLowerInvariant()) }
    return $key
}
$Presets = [ordered]@{
    'auto'                   = @{ Label = 'Auto (this PC)';                    Short = 'Auto';            Profile = '';         Scale = '';            Stream = ''; Upscaler = 'auto'; Vendor = '' }
    'rtx4070-12-quality'     = @{ Label = 'RTX 4070 12GB  -  Quality';          Short = 'DLSS Quality';    Profile = 'series-x'; Scale = 'quality';     Stream = '3000'; Upscaler = 'dlss'; Vendor = 'nvidia' }
    'rtx4070-12-balanced'    = @{ Label = 'RTX 4070 12GB  -  Balanced';         Short = 'DLSS Quality';    Profile = 'series-s'; Scale = 'quality';     Stream = ''; Upscaler = 'dlss'; Vendor = 'nvidia' }
    'rtx4070-12-performance' = @{ Label = 'RTX 4070 12GB  -  Performance';      Short = 'DLSS Balanced';   Profile = 'series-s'; Scale = 'balanced';    Stream = ''; Upscaler = 'dlss'; Vendor = 'nvidia' }
    'amd16-quality'          = @{ Label = 'AMD 16GB  -  Quality';     Short = 'FSR Quality';     Profile = 'series-x'; Scale = 'quality';     Stream = ''; Upscaler = 'fsr'; Vendor = 'amd' }
    'amd16-balanced'         = @{ Label = 'AMD 16GB  -  Balanced';    Short = 'FSR Balanced';    Profile = 'series-x'; Scale = 'balanced';    Stream = ''; Upscaler = 'fsr'; Vendor = 'amd' }
    'amd16-performance'      = @{ Label = 'AMD 16GB  -  Performance'; Short = 'FSR Performance'; Profile = 'series-x'; Scale = 'performance'; Stream = ''; Upscaler = 'fsr'; Vendor = 'amd' }
    'lowvram-8gb'            = @{ Label = '8 GB card  (Series S profile)';    Short = 'Balanced';        Profile = 'series-s'; Scale = 'balanced';    Stream = '2500'; Upscaler = 'auto'; Vendor = '' }
    'lowend'                 = @{ Label = 'Low-end PC / notebook';           Short = 'Performance';     Profile = 'series-s'; Scale = 'performance'; Stream = ''; Upscaler = 'auto'; Vendor = '' }
}
$Resolutions = @('1080p', '1440p', '4k')
$FpsChoices = @('30', '60', '90', '120', '144', 'unlimited')
$FrameGens = @('auto', 'off', '2x', '3x', '4x', '5x', '6x')
$PerfModes = @('off', 'light', 'detailed')
# frame_rate values the game's settings.ini accepts (any other value is ignored there).
$FrameRateSteps = @(30, 40, 60, 90, 120, 144, 240)
# Real (simulated) frame-rate caps used under frame generation.
$BaseSteps = @(30, 40, 60)
# Title id used for data\<id>\settings.ini when MicrosoftGame.config cannot be read.
$DefaultTitleId = '7952987A'
$ResolutionSizes = @{ '1080p' = '1920x1080'; '1440p' = '2560x1440'; '4k' = '3840x2160' }

# ================================================================ ini
$IniKeys = [ordered]@{
    game_dir = ''; preset = 'auto'; resolution = '1440p'
    max_fps = '120'; fps_mode = 'framegen'; frame_generation = 'auto'; cpu_assist = 'auto'
    antilag2 = '1'; reflex = 'on'; no_tearing = '0'; audio_mmcss = '0'; even_pacing = '1'; skip_intro = '0'; lift_30fps = '0'
    controls = 'auto'; display_mode = 'borderless'
    stream_budget = ''; card_budget = ''; pipeline_wait_ms = ''
    clear_cache_on_change = '1'; set_gpu_preference = '1'
    fg_engine = 'auto'; write_game_settings = '1'; title_id = ''
    perf_log = 'light'; perf_log_keep = '10'
    game_settings_policy = 'changed'; settings_backup_keep = '20'
    perf_mode = 'auto'; compile_workers = 'auto'; cpu_priority = 'normal'; cpu_cores = 'auto'; dstorage_workers = 'auto'; fast_first_compile = '0'
    play_workers = 'auto'; card_times = '0'; present_queue = '0'; unclean_exit_check = '1'
    kept_mips_mb = '256'; ownerless_views = '1048576'; disk_check = '1'
    language = ''; nv_heap_check = '1'; experience = ''
    gpu_vendor = ''   # round 8: nvidia | amd | common (asked once); empty = not asked yet
    precise_pacing = '1'   # round 9: with even_pacing, the engine's precise frame wait (LARP_PRECISE_PACING)
    # round 10 (CPU-bound PCs): engine CPU helpers and spare-GPU picture
    list_lock = 'auto'; view_cache = 'auto'; thread_qos = '1'
    gpu_headroom = 'auto'; headroom_step = '0'; headroom_max = '3'; headroom_session = ''; headroom_key = ''
    # round 14: pre-flight fetch of missing runtime files, DSP reverb (CPU) switch
    auto_runtimes = '1'; dsp_reverb = 'auto'
    # round 15: language packs (LnwZaTH-LangPack.ps1). menu_lang: auto | th | en;
    # sub_lang: original | th-l1 (Thai, L1 only);
    # lang_pack_source: empty = pinned HTTPS repository, or a local folder holding packs\index.json.
    menu_lang = 'auto'; sub_lang = 'original'; lang_pack_source = ''
    # P0/P1 [perf] keys (LnwZaTH-Perf.ps1). Safe defaults keep the behaviour from before P1.
    perf_profile = 'auto'; perf_ab = 'on'; affinity_mode = 'off'; power_throttling = 'unchanged'
    dgpu_preference = 'unchanged'; swap_effect_upgrade = 'off'; resizable_bar_check = 'on'; nvidia_profile = 'checklist'
    power_plan_mode = 'unchanged'; game_dvr = 'unchanged'; hags_preference = 'unchanged'; sha_cache_enabled = 'on'
    launch_log = 'normal'; frame_pacing_owner = 'auto'; fps_cap = '0'; crash_guard = 'on'; perf_safe_mode = 'auto'
    last_safe_hash = ''; last_benchmark_id = ''
    budget_model_version = '1'; timer_resolution = 'off'; io_priority = 'normal'; resolution_scale = 'auto'; upscaler = 'auto'
    texture_tier = 'auto'; shadow_tier = 'auto'; ray_tracing = 'auto'; crowd_density = 'auto'; streaming_budget_mb = 'auto'
    shader_warm = 'auto'; pause_fps_cap = '0'
    # P2/P5: opt-in self-update (off by default), game-version guard, in-launcher guide progress
    auto_update = 'off'; game_build = ''
    # PS5 fidelity card: on = also write the engine's "Untested" page keys (warning: caused texture
    # streaming starvation / missing textures on the test PC; default off, tested picture keys only)
    ps5_fidelity_untested = 'off'
    # DLSS upscaler model preset: auto = engine default (M); J/K/L/M = DLSS 4.5 transformer presets
    # (LARP_DLSS_PRESET). ps5_fidelity30 asks K: NVIDIA's recommended model for DLSS Quality/Balanced.
    dlss_preset = 'auto'
    # Built-in MFG Unlocker (LARP_MFG_UNLOCKER): auto = on only when a DLSS 3x-6x plan needs it on RTX 40/50;
    # on = always on for RTX 40/50 (F10 then offers 3x-6x with DLSS); off = never. Compatibility mod path:
    # 3x-6x adds latency and needs DLSS-G 310.1+ (310.9.16 is installed).
    mfg_unlocker = 'auto'
    # Home screen female lead picker: lucia (default; the game's female protagonist) | mandy (NPC).
    # mandy installs the community Mandy Love mod (mods\mandy-love\winmm.dll -> bin\winmm.dll,
    # protagonist-swap.ini mod=on, lucia=mandy); lucia leaves it off. The mod is not vendored in git.
    protagonist = 'lucia'
    guide_power_plan = '0'; guide_game_dvr = '0'; guide_graphics = '0'; guide_nvidia = '0'; guide_vrr = '0'
    guide_hags = '0'; guide_pagefile = '0'; guide_defender = '0'; guide_overlays = '0'
}
$CoreModes = @('auto', 'fast', 'free', 'pe', 'ccd', 'title')
$PlayWorkerChoices = @('auto', 'off', '2', '3', '4', '6')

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
    $map['preset'] = Convert-LegacyPreset $map['preset']
    if (-not $Presets.Contains($map['preset'])) { $map['preset'] = 'auto' }
    if ($map['resolution'] -notin $Resolutions) { $map['resolution'] = '1440p' }
    if ($map['fg_engine'] -notin @('auto', 'dlss', 'fsr', 'mvfg')) { $map['fg_engine'] = 'auto' }
    if ($map['perf_log'] -eq '1') { $map['perf_log'] = 'light' } elseif ($map['perf_log'] -eq '0') { $map['perf_log'] = 'off' }
    if ($map['perf_log'] -notin $PerfModes) { $map['perf_log'] = 'light' }
    if ($map['perf_log_keep'] -notmatch '^\d+$' -or [int]$map['perf_log_keep'] -lt 1) { $map['perf_log_keep'] = '10' }
    if ($map['settings_backup_keep'] -notmatch '^\d+$' -or [int]$map['settings_backup_keep'] -lt 1) { $map['settings_backup_keep'] = '20' }
    if ($map['game_settings_policy'] -notin @('changed', 'always', 'never')) { $map['game_settings_policy'] = 'changed' }
    if ($map['compile_workers'] -notin @('auto', '2', '4', '6', '8')) { $map['compile_workers'] = 'auto' }
    if ($map['perf_mode'] -notin $ModeNames) { $map['perf_mode'] = 'auto' }
    if ($map['cpu_priority'] -notin @('normal', 'abovenormal', 'high')) { $map['cpu_priority'] = 'normal' }
    if ($map['cpu_cores'] -notin $CoreModes) { $map['cpu_cores'] = 'auto' }
    if ($map['play_workers'] -notin $PlayWorkerChoices) { $map['play_workers'] = 'auto' }
    if ($map['list_lock'] -notin @('auto', 'light', 'std')) { $map['list_lock'] = 'auto' }
    if ($map['view_cache'] -notin @('auto', 'on', 'off')) { $map['view_cache'] = 'auto' }
    if ($map['gpu_headroom'] -notin @('auto', 'off')) { $map['gpu_headroom'] = 'auto' }
    foreach ($k in @('headroom_step', 'headroom_max')) { if ($map[$k] -notmatch '^[0-3]$') { $map[$k] = $IniKeys[$k] } }
    if ($map['reflex'] -notin @('on', 'boost', 'off')) { $map['reflex'] = 'on' }
    foreach ($k in @('card_times', 'present_queue', 'unclean_exit_check', 'disk_check', 'precise_pacing', 'thread_qos', 'no_tearing', 'audio_mmcss', 'auto_runtimes')) { if ($map[$k] -notin @('0', '1')) { $map[$k] = $IniKeys[$k] } }
    if ($map['dsp_reverb'] -notin @('auto', 'on', 'off')) { $map['dsp_reverb'] = 'auto' }
    if ($map['kept_mips_mb'] -notmatch '^(\d+|default)$') { $map['kept_mips_mb'] = '256' }
    if ($map['ownerless_views'] -notmatch '^(\d+|default)$') { $map['ownerless_views'] = '1048576' }
    if ($map['stream_budget'] -notmatch '^(\d+|auto|default)?$') { $map['stream_budget'] = '' }
    if ($map['dstorage_workers'] -notin @('auto', '4', '6', '8', '12')) { $map['dstorage_workers'] = 'auto' }
    if ($map['menu_lang'] -notin @('auto', 'th', 'en')) { $map['menu_lang'] = 'auto' }
    if ($map['ps5_fidelity_untested'] -notin @('off', 'on')) { $map['ps5_fidelity_untested'] = 'off' }
    if ($map['dlss_preset'] -notin @('auto', 'J', 'K', 'L', 'M')) { $map['dlss_preset'] = 'auto' }
    if ($map['mfg_unlocker'] -notin @('auto', 'off', 'on')) { $map['mfg_unlocker'] = 'auto' }
    if ($map['protagonist'] -notin @('lucia', 'mandy')) { $map['protagonist'] = 'lucia' }
    if ($map['sub_lang'] -in @('th-l2', 'th-l3')) { $map['sub_lang'] = 'th-l1' }
    elseif ($map['sub_lang'] -notin @('original', 'th-l1')) { $map['sub_lang'] = 'original' }
    $lps = ([string]$map['lang_pack_source']).Trim()
    if ($lps -and $lps -notmatch '^(?i)https://' -and -not (Test-Path -LiteralPath $lps -PathType Container)) { $lps = '' }
    $map['lang_pack_source'] = $lps
    return $map
}

function Save-Ini($cfg) {
    $lines = @('; LnwZaTH launcher settings for this PC (written by LnwZaTH.ps1).',
        '; See LnwZaTH.default.ini for what each key means.')
    foreach ($k in $cfg.Keys) { $lines += ('{0}={1}' -f $k, $cfg[$k]) }
    $text = (($lines -join "`r`n") + "`r`n")
    # P0: back up the previous ini (timestamp + SHA-256) and write atomically.
    if ((Get-Command Backup-LnwIni -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $IniPath)) {
        $prev = ''
        try { $prev = [IO.File]::ReadAllText($IniPath, $Utf8) } catch { }
        if ($prev -ne $text) { [void](Backup-LnwIni $IniPath 20 'save') }
    }
    if (Get-Command Write-LnwAtomicText -ErrorAction SilentlyContinue) { Write-LnwAtomicText $IniPath $text $false }
    else { [IO.File]::WriteAllText($IniPath, $text, $Utf8) }
}

# ================================================================ FPS plan
# How a "max FPS" choice becomes game settings (written to data\<title>\settings.ini,
# key frame_rate: the game's own frame-rate cap and game-clock step, 30 by default).
#  framegen (recommended): the game runs at a real cap of 30/40/60 FPS and frame
#     generation multiplies the shown frames. FSR frame generation makes ONE frame
#     between two (2x only); 3x/4x use the engine's own generator (MVFG, any card).
#     Real AMD card numbers: about 25-32 real FPS in the city at 1080p-1440p,
#     21-24 in scenes of 10-12k draws/frame (CPU-bound), so 120 is reached as
#     40 real x 3 or 60 real x 2 only where the real cap holds. Shown = real x N.
#  native (experimental): the game itself runs at the cap. Game logic was tuned
#     for 30/60 on console, so physics/animation may misbehave above 60.
function Get-Base([double]$want) {
    $b = $BaseSteps[0]; foreach ($x in $BaseSteps) { if ($x -le $want) { $b = $x } }; return $b
}
# Round 9 (steady FPS first): the real cap auto frame generation sits on is the one this PC
# HOLDS, not its peak. 30 unless the last analysed session ran at a cap of 40 or more and its slow
# seconds (5th percentile of real FPS) still kept ~40 with few stutters. The shown rate (cap x
# multiplier) must also fit the screen: never above the refresh rate, and on a screen under 100 Hz
# (often fixed refresh, no VRR) a whole divisor of it, so every picture stays on screen equally long.
# A higher cap stays one click away: Advanced, frame generation 2x (the plan then takes 40 x 2).
function Get-SteadyBase([double]$want, [int]$mult, [int]$hz) {
    if ($mult -lt 1) { $mult = 1 }
    if ($hz -le 0) { $hz = 60 }
    $base = 30
    $v = Get-LastVerdict
    if ($v -and $null -ne $v.real_fps_p5 -and [double]$v.real_fps_p5 -ge 38 -and ($null -eq $v.stutters_per_min -or [double]$v.stutters_per_min -le 6)) { $base = 40 }
    $shown = $base * $mult
    if ($base -gt 30 -and ($shown -gt $want -or $shown -gt $hz -or ($hz -lt 100 -and ($hz % $shown) -ne 0))) { $base = 30 }
    return $base
}
# Frame generators by card (round 6):
#  NVIDIA RTX 40 / 50 : DLSS frame generation for 2x when bin\dlss has nvngx_dlssg.dll, else FSR FG.
#                       RTX 40 has no hardware multi-frame generation: 3x/4x use MVFG (the layer's
#                       own, experimental). Auto stays at 2x (community RTX 4070 reports: more than 2x
#                       feels bad at a 25-40 FPS base).
#  NVIDIA RTX 20 / 30 : no DLSS FG; FSR FG 2x when asked; auto leaves FG off (engine docs).
#  AMD                : FSR FG for 2x, MVFG for 3x/4x (as before).
#  low-end preset     : auto leaves FG off (a base under 25 FPS makes generated frames worse).
function Test-DlssDll { return (Test-Path -LiteralPath (Join-Path $Root 'bin\dlss\nvngx_dlss.dll')) }
function Test-DlssFgDll { return (Test-Path -LiteralPath (Join-Path $Root 'bin\dlss\nvngx_dlssg.dll')) }
function Get-FpsPlan([string]$maxFps, [string]$mode, [string]$fg, [string]$engine = 'auto', [string]$presetKey = '', [bool]$mfg = $false) {
    $unl = ($maxFps -eq 'unlimited')
    $max = if ($unl) { 240 } else { [int]$maxFps }
    $plan = @{ FrameRate = ''; FrameGen = 'off'; Generator = ''; Multiplier = 1; HighModes = $false; Summary = ''; Experimental = $false }
    $pick = $null
    $g0 = $script:gpu
    $nv = [bool]($g0 -and $g0.IsNvidia)
    $nvFg = $nv -and $g0.Arch -in 'ada', 'blackwell'
    # Multi-frame DLSS (3x-6x): RTX 50 native; RTX 40 with the engine's built-in MFG Unlocker enabled.
    $nvMfg = [bool]($nvFg -and ($mfg -or ($g0.Arch -eq 'blackwell')))
    $genFor = {
        param($m)
        if ($engine -in 'fsr', 'mvfg', 'dlss') { if ($engine -eq 'dlss' -and -not $nvFg) { return 'fsr' }; return $engine }
        if ($m -le 2) { if ($nvFg -and (Test-DlssFgDll)) { 'dlss' } else { 'fsr' } } elseif ($nvMfg -and (Test-DlssFgDll)) { 'dlss' } else { 'mvfg' }
    }
    $genName = { param($g) switch ($g) { 'fsr' { 'FSR FG' } 'dlss' { 'DLSS FG' } default { 'MVFG' } } }
    $capTwo = { param($g) if ($g -eq 'fsr') { return $true }; if ($g -eq 'dlss') { return (-not $nvMfg) }; return $false }
    if ($mode -eq 'native') {
        $rate = $FrameRateSteps[0]; foreach ($x in $FrameRateSteps) { if ($x -le $max) { $rate = $x } }
        $plan.FrameRate = [string]$rate
        if ($fg -match '^\dx$') {
            $m = [int]$fg.Substring(0, 1); $g = & $genFor $m; if (& $capTwo $g) { $m = 2 }
            $plan.FrameGen = "${m}x"; $plan.Multiplier = $m; $plan.Generator = $g
        }
        $plan.HighModes = ($rate -gt 60)
        $plan.Experimental = ($rate -gt 60)
        $plan.Summary = T 'plan.native' $rate
        if ($plan.Multiplier -gt 1) { $plan.Summary += " x $(& $genName $plan.Generator) $($plan.FrameGen)" }
        if ($plan.Experimental) { $plan.Summary += (T 'plan.experimental') }
        return $plan
    }
    # framegen mode
    if ($fg -eq 'off') { $m = 1 }
    elseif ($fg -match '^\dx$') { $m = [int]$fg.Substring(0, 1) }
    else {
        if ($presetKey -eq 'lowend' -or ($nv -and -not $nvFg)) {
            # auto: no frame generation on a weak PC or an RTX 20/30 (no DLSS FG of its own).
            $pick = @{ '30' = @(30, 1); '60' = @(30, 1); '90' = @(30, 1); '120' = @(30, 1); '144' = @(30, 1); 'unlimited' = @(30, 1) }[$maxFps]
        } elseif ($nv) {
            # auto on RTX 40/50 (RTX 4070 12 GB): real cap it mostly holds, times DLSS FG 2x.
            $auto = @{ '30' = @(30, 1); '60' = @(30, 2); '90' = @(40, 2); '120' = @(40, 2); '144' = @(40, 2); 'unlimited' = @(60, 2) }
            $pick = $auto[$maxFps]
        } else {
            # auto on AMD: real cap it mostly holds, times the generator.
            # round 8: auto stays at 2x on AMD too. Reports for AMD cards show about 21-32 real FPS
            # and about 39-60 displayed with 2x; 3x/4x (MVFG) over a base that rarely holds 30-40
            # would show 90-120 only on paper, with added latency. 3x+ stays a manual choice.
            $auto = @{ '30' = @(30, 1); '60' = @(30, 2); '90' = @(40, 2); '120' = @(40, 2); '144' = @(40, 2); 'unlimited' = @(60, 2) }
            $pick = $auto[$maxFps]
        }
        $m = $pick[1]
        # Round 9: the 40-real-FPS rows of the auto tables become "what this PC holds" (Get-SteadyBase).
        if ($pick[1] -ge 2 -and $pick[0] -eq 40) {
            $hz0 = if ($g0 -and $g0.RefreshHz -gt 0) { [int]$g0.RefreshHz } else { 60 }
            $pick = @((Get-SteadyBase $max $pick[1] $hz0), $pick[1])
        }
    }
    if ($m -gt 1 -and (& $capTwo (& $genFor $m))) { $m = 2 }
    if ($m -le 1) {
        $base = if ($pick) { [math]::Min($pick[0], $(if ($unl) { 240 } else { Get-Base $max })) } elseif ($unl) { 240 } else { Get-Base $max }
        $plan.FrameRate = [string]$base
        $plan.Summary = if ($unl) { T 'plan.no_fg_unlimited' } else { T 'plan.no_fg' $base }
        return $plan
    }
    if ($pick -and $m -eq $pick[1]) { $base = $pick[0] }
    elseif ($unl) { $base = 240 }
    else { $base = Get-Base ($max / $m) }
    $plan.FrameRate = [string]$base
    $plan.FrameGen = "${m}x"; $plan.Multiplier = $m; $plan.Generator = (& $genFor $m)
    $plan.Summary = if ($unl) { T 'plan.fg_unlimited' (& $genName $plan.Generator) $m } else { T 'plan.fg' $base (& $genName $plan.Generator) $m ($base * $m) }
    return $plan
}

# The preset to use on this PC. 'auto' picks by card and the low-end guard; a preset made for
# the other vendor is swapped for the same step of this vendor's (an AMD ini on an RTX
# 4070 PC becomes rtx4070-12-*), so a changed card never keeps the wrong rules.
function Resolve-Preset([string]$key, $gpu, $guard) {
    $r = @{ Key = $key; Note = '' }
    if ($key -eq 'auto' -or -not $Presets.Contains($key)) {
        if ($guard -and $guard.Preset -eq 'lowend') { $r.Key = 'lowend' }
        elseif ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 11) { $r.Key = 'lowvram-8gb' }
        elseif ($gpu.IsAmd) { $r.Key = 'amd16-quality' }
        else { $r.Key = 'rtx4070-12-balanced' }
        $r.Note = T 'preset.auto_picked' (T ('preset.' + $r.Key))
        return $r
    }
    $p = $Presets[$key]
    $step = if ($key -match '-(quality|balanced|performance)$') { $Matches[1] } else { '' }
    if ($p.Vendor -eq 'amd' -and $gpu.IsNvidia -and $step) { $r.Key = "rtx4070-12-$step" }
    elseif ($p.Vendor -eq 'nvidia' -and $gpu.IsAmd -and $step) { $r.Key = "amd16-$step" }
    if ($r.Key -ne $key) { $r.Note = T 'preset.swapped' (T ('preset.' + $key)) (T ('preset.' + $r.Key)) }
    return $r
}

# The upscaler to write: DLSS on an NVIDIA RTX card when bin\dlss has its DLL, else FSR.
function Get-Upscaler($preset, $gpu) {
    $want = $preset.Upscaler
    $rtx = $gpu.IsNvidia -and $gpu.Arch -in 'turing', 'ampere', 'ada', 'blackwell', 'nvidia'
    if ($want -eq 'auto') { $want = if ($rtx) { 'dlss' } else { 'fsr' } }
    if ($want -eq 'dlss' -and -not ($rtx -and (Test-DlssDll))) { return 'fsr' }
    return $want
}

# ================================================================ game settings.ini
# The engine reads the game's graphics settings from data\<title id>\settings.ini
# and the in-game F10 menu edits the same file. A LARP_* variable for the same
# option wins over the file AND locks that row of the F10 menu, so the launcher
# writes these options to the file instead (write_game_settings=1).
# ================================================================ spare GPU -> picture (round 10)
# A CPU-bound PC with a strong card (RTX 4070, AMD 16 GB) leaves GPU time unused. That time goes
# into a sharper upscaler step (render size), never into CPU-heavy settings: the frame costs the
# CPU the same at any render size. One step per analysed session (headroom_step, 0..3), up while
# the last session was CPU-bound or at its cap with the GPU under 70% busy, few stutters and VRAM
# fine; down when it was GPU-bound (or VRAM got tight), and the step that was too much is not
# tried again (headroom_max) until the preset, resolution or card changes. Never below the
# preset's own step: the picture only goes up.
# Ceiling by memory: 16 GB RAM with DLAA/native gave page-in crashes (README "PC check"), so under
# 24 GB the ladder stops at 'quality'; 'native' (DLAA / FSR native AA) needs 32 GB RAM, a 12 GB+
# card and the Series X profile (Series S has no native 1080p DLAA, troubleshooting docs).
$ScaleLadder = @('ultra performance', 'performance', 'balanced', 'quality', 'ultra quality', 'native')
function Get-ScaleCeiling($preset, $gpu, $cpu) {
    $ram = [double]$cpu.RamGB; $vram = [double]$gpu.VramGB
    if ($ram -le 0 -or $ram -lt 24 -or ($vram -gt 0 -and $vram -lt 10)) { return 'quality' }
    if ($ram -lt 32 -or $vram -lt 12 -or $preset.Profile -ne 'series-x') { return 'ultra quality' }
    return 'native'
}
function Get-EffectiveScale($preset, $cfg, $gpu, $cpu) {
    $base = [string]$preset.Scale
    # PS5-class fidelity card: always DLSS/FSR Quality (never DLAA/native) for GPU headroom; the
    # preset itself uses DLSS Quality and the headroom ladder must not raise it for this card.
    if ([string]$cfg['experience'] -eq 'ps5_fidelity30' -or [string]$cfg['perf_mode'] -eq 'ps5-fidelity') { return $base }
    $i = [array]::IndexOf($ScaleLadder, $base)
    if ($i -lt 0 -or $cfg['gpu_headroom'] -eq 'off') { return $base }
    $step = 0; [void][int]::TryParse([string]$cfg['headroom_step'], [ref]$step)
    if ($step -le 0) { return $base }
    $cap = [array]::IndexOf($ScaleLadder, (Get-ScaleCeiling $preset $gpu $cpu))
    $j = [math]::Min($i + $step, [math]::Max($i, $cap))
    return $ScaleLadder[$j]
}
# What the last analysed session says for the next one; changes cfg (saved by the caller) once per
# session. Returns @{ Changed; Action = up|down|hold|'' }.
function Get-HeadroomRoom($cfg, $gpu, $guard, $cpu) {
    $p = $Presets[(Resolve-Preset $cfg['preset'] $gpu $guard).Key]
    $i = [array]::IndexOf($ScaleLadder, [string]$p.Scale)
    if ($i -lt 0) { return 0 }
    return [math]::Max(0, [array]::IndexOf($ScaleLadder, (Get-ScaleCeiling $p $gpu $cpu)) - $i)
}
function Update-HeadroomStep($cfg, $gpu, $guard, $cpu) {
    $r = @{ Changed = $false; Action = '' }
    if ($cfg['gpu_headroom'] -eq 'off' -or ($guard -and $guard.Preset -eq 'lowend')) { return $r }
    $key = '{0}|{1}|{2}' -f $cfg['preset'], $cfg['resolution'], $gpu.Name
    if ($cfg['headroom_key'] -ne $key) {
        $cfg['headroom_key'] = $key; $cfg['headroom_step'] = '0'; $cfg['headroom_max'] = '3'; $r.Changed = $true
    }
    $v = Get-LastVerdict
    if (-not $v -or -not $v.session -or [string]$v.session -eq $cfg['headroom_session']) { return $r }
    $cfg['headroom_session'] = [string]$v.session; $r.Changed = $true
    # Steps past the memory ceiling change nothing, so the step never counts past it.
    $room = Get-HeadroomRoom $cfg $gpu $guard $cpu
    $step = [math]::Min([int]$cfg['headroom_step'], $room); $max = [int]$cfg['headroom_max']
    $busy = if ($null -ne $v.gpu_busy_pct) { [double]$v.gpu_busy_pct } else { -1 }
    $vramBad = [bool]($v.vram_near_full -or $v.vram_rising)
    $stutter = if ($null -ne $v.stutters_per_min) { [double]$v.stutters_per_min } else { 0 }
    $verdict = [string]$v.verdict
    if ($verdict -eq 'gpu' -or $busy -ge 92 -or $vramBad) {
        if ($step -gt 0) { $max = $step - 1; $step--; $r.Action = 'down' } else { $r.Action = 'hold' }
    } elseif ($verdict -in 'cpu', 'cap' -and $busy -ge 0 -and $busy -lt 70 -and $stutter -le 10 -and $step -lt [math]::Min($max, $room)) {
        $step++; $r.Action = 'up'
    } else { $r.Action = 'hold' }
    $cfg['headroom_step'] = [string][math]::Max(0, [math]::Min(3, $step)); $cfg['headroom_max'] = [string][math]::Max(0, [math]::Min(3, $max))
    return $r
}
# The main window's one line on the bottleneck (empty: nothing to say).
function Get-BottleneckLine($cfg, $gpu, $guard, $cpu) {
    $v = Get-LastVerdict
    $up = ($cfg['gpu_headroom'] -ne 'off' -and [math]::Min([int]$cfg['headroom_step'], (Get-HeadroomRoom $cfg $gpu $guard $cpu)) -gt 0)
    if ($v -and $v.verdict -eq 'cpu') { if ($up) { return (T 'main.bn_cpu_pic') } else { return (T 'main.bn_cpu') } }
    # GPU-bound: 'lowered' only when perf_mode auto (Resolve-PerfMode: gpu-light) or a sharper step was taken back.
    if ($v -and $v.verdict -eq 'gpu') {
        $light = ($cfg['perf_mode'] -eq 'auto') -or ([int]$cfg['headroom_max'] -lt 3 -and $cfg['headroom_session'] -eq [string]$v.session)
        if ($light) { return (T 'main.bn_gpu') } else { return (T 'main.bn_gpu_hold') }
    }
    if ($v -and $v.verdict -eq 'cap' -and $up) { return (T 'main.bn_cap_pic') }
    if (-not $v -and $guard -and $guard.CpuBound) { return (T 'main.bn_cpu_tier' $guard.CpuTier.Score) }
    return ''
}

function Get-TitleId($cfg) {
    if ($cfg['title_id'] -match '^[0-9A-Fa-f]{1,8}$') { return ('{0:X8}' -f [Convert]::ToUInt32($cfg['title_id'], 16)) }
    $manifest = if ($cfg['game_dir']) { Join-Path $cfg['game_dir'] 'MicrosoftGame.config' } else { '' }
    if ($manifest -and (Test-Path -LiteralPath $manifest)) {
        $m = [regex]::Match([IO.File]::ReadAllText($manifest), '<TitleId>\s*([0-9A-Fa-f]{1,8})\s*</TitleId>')
        if ($m.Success) { return ('{0:X8}' -f [Convert]::ToUInt32($m.Groups[1].Value, 16)) }
    }
    return $DefaultTitleId
}

function Get-SettingsPath($cfg) { return (Join-Path (Join-Path (Join-Path $Root 'data') (Get-TitleId $cfg)) 'settings.ini') }

# Which managed options PLAY writes. Policy "changed" (default): only those whose
# launcher choice differs from what the launcher wrote last time (applied.<key> in
# LnwZaTH.ini), so a change made in F10 or the Game settings tab is kept until you
# pick something else in the launcher. "always": every launch. "never": none.
function Get-ManagedWrites($cfg, $game, [string]$file, [bool]$forcePlan) {
    $current = Get-SettingsEntries (Read-SettingsFile $file)
    $write = [ordered]@{}; $kept = @()
    # While CPU assist is on, the frame plan has to win. A kept native upscaler or a
    # real cap of 60 makes this CPU chase a rate it cannot hold, and the picture stutters.
    $planKeys = @('resolution', 'frame_rate', 'upscaler', 'upscaler_mode', 'frame_generation', 'frame_generator')
    foreach ($k in $game.Keys) {
        $want = [string]$game[$k]
        $now = if ($current.Contains($k)) { $current[$k].Value } else { $null }
        $last = $cfg["applied.$k"]
        $planNow = $forcePlan -and ($k -in $planKeys)
        if ($cfg['game_settings_policy'] -eq 'never') { continue }
        if ($cfg['game_settings_policy'] -eq 'always' -or $planNow -or -not $last -or $want -ne $last) { if ($now -ne $want) { $write[$k] = $want } }
        elseif ($null -ne $now -and $now -ne $want) { $kept += "$k = $now" }
    }
    return @{ Write = $write; Kept = $kept }
}

# The mode to use and why (auto reads the last analysed session).
# ================================================================ CPU assist (round 6)
# A weak CPU next to a strong GPU (reference: i5-9400F 6C/6T + RTX 4070 12 GB). It cannot make the
# CPU faster: it moves the visible frame rate onto the GPU (frame generation over a real cap the
# CPU holds), keeps that cap even, cuts only CPU-side settings (mode 'cpu-assist') and keeps
# background threads off the game's cores. auto: on when the CPU is weak and the GPU is strong.
function Test-WeakCpu($cpu) {
    $why = @()
    if ($cpu.Threads -gt 0 -and $cpu.Threads -le 6) { $why += 'threads' }
    elseif ($cpu.Threads -gt 0 -and $cpu.Threads -le 8 -and -not $cpu.Hybrid) { $why += 'threads' }
    # Old generations (Intel 2nd-9th gen Core, Ryzen 1000/2000): lower IPC, often no SMT.
    if ($cpu.Name -match 'i[3579]-[2-9]\d{3}[A-Z]*\b' -or $cpu.Name -match 'Ryzen \d (1|2)\d{2}0') { $why += 'old_gen' }
    return ,$why
}
function Get-CpuAssist($cfg, $cpu, $gpu) {
    $r = @{ Active = $false; Auto = $false; Why = @(); Base = 30; Detected = $false }
    $why = Test-WeakCpu $cpu
    $strongGpu = $gpu -and -not $gpu.Integrated -and $gpu.Tier -in 'supported', 'unknown' -and $gpu.VramGB -ge 8
    $r.Detected = ($why.Count -gt 0) -and $strongGpu
    $v = Get-LastVerdict
    # The last analysed session saying CPU-bound with an idle GPU also counts (analysis.json).
    if ($v -and $v.verdict -eq 'cpu' -and $null -ne $v.gpu_busy_pct -and [double]$v.gpu_busy_pct -lt 75 -and $strongGpu) { $r.Detected = $true; $why += 'session' }
    $r.Why = $why
    switch ($cfg['cpu_assist']) {
        'on' { $r.Active = $true }
        'off' { $r.Active = $false }
        default { $r.Active = $r.Detected; $r.Auto = $true }
    }
    # The real cap the CPU holds: 40 when the last session's real FPS kept ~40, 60 at ~60, else 30.
    $r.Base = 30
    # Round 9: the slow seconds (real_fps_p5) when the analysis has them, so the cap is one it holds.
    $held = if ($v -and $null -ne $v.real_fps_p5) { [double]$v.real_fps_p5 } elseif ($v -and $v.real_fps) { [double]$v.real_fps } else { $null }
    if ($null -ne $held) { foreach ($b in @(40, 60)) { if ($held -ge 0.95 * $b) { $r.Base = $b } } }
    elseif ($cpu.Threads -ge 8 -and $why -notcontains 'old_gen') { $r.Base = 40 }
    return $r
}
# The frame plan under CPU assist: frame generation 2x over the cap (DLSS FG on RTX 40/50 with
# the DLL, else FSR FG); 3x/4x (MVFG) only when chosen by hand. Never above what the user asked for.
# An unlimited cap is never turned into a real 30 / shown 60 cap here: assist only picks a base
# for finite targets (the user chose no cap; Get-FpsPlan keeps frame_rate 240 and no FG).
function Get-AssistPlan($assist, [string]$maxFps, [string]$mode, [string]$fg, [string]$engine, [string]$presetKey) {
    if ($maxFps -eq 'unlimited') { return $null }
    if (-not $assist.Active -or $mode -eq 'native' -or $fg -notin 'auto', '2x') { return $null }
    $want = [int]$maxFps
    $base = $assist.Base
    while ($base -gt 30 -and $base * 2 -gt $want) { $base = if ($base -eq 60) { 40 } else { 30 } }
    if ($want -lt 60) { return (Get-FpsPlan $maxFps $mode 'off' $engine $presetKey) }
    $p = Get-FpsPlan ([string]($base * 2)) 'framegen' '2x' $engine $presetKey
    $p.Summary = (T 'assist.plan_prefix') + $p.Summary
    return $p
}
# Threads for a CPU with few threads: fewer pipeline workers in play (2), DirectStorage workers
# 4, compile priority untouched (Normal: a higher class lifts the compile workers too).
function Get-AssistEnv($cfg, $cpu) {
    $e = [ordered]@{ LARP_EVEN_PACING = '1' }
    if ($cfg['play_workers'] -eq 'auto') { $e['LARP_PLAY_WORKERS'] = $(if ($cpu.Threads -le 6) { '2' } else { '3' }) }
    if ($cfg['dstorage_workers'] -eq 'auto' -and $cpu.Threads -le 8) { $e['LARP_DSTORAGE_WORKERS'] = $(if ($cpu.Threads -le 6) { '3' } else { '4' }) }
    # On 6 threads a streaming worker left below the frame threads loses its core
    # while a camera turn is waiting for it. Normal keeps that wait shorter.
    if ($cpu.Threads -gt 0 -and $cpu.Threads -le 6) { $e['LARP_DSTORAGE_PRIORITY'] = 'normal' }
    return $e
}

function Resolve-PerfMode([string]$mode) {
    $r = @{ Mode = $mode; Reason = ''; SuggestFps = '' }
    $v = Get-LastVerdict
    if ($v) {
        $base = 30; foreach ($b in @(30, 40, 60)) { if ([double]$v.real_fps -ge 0.95 * $b) { $base = $b } }
        $r.SuggestFps = if ($base -ge 60) { '120' } elseif ($base -ge 40) { '120' } else { '90' }
        $sugg = T 'pmr.sugg' $r.SuggestFps $base $(if ($base -ge 60) { 2 } else { 3 })
    }
    switch ($mode) {
        'cpu-saver' { $r.Reason = (T 'pmr.cpu_saver') }
        'balanced' { $r.Reason = (T 'pmr.balanced') }
        'gpu-max' { $r.Reason = (T 'pmr.gpu_max') }
        'ps5-fidelity' { $r.Reason = (T 'pmr.ps5_fidelity') }
    }
    if ($mode -ne 'auto') { return $r }
    if (-not $v) { $r.Mode = 'balanced'; $r.Reason = (T 'pmr.auto_none'); return $r }
    $busy = if ($null -ne $v.gpu_busy_pct) { [double]$v.gpu_busy_pct } else { 80 }
    $why = T 'pmr.why' $v.real_fps $v.low_1pct_fps $busy
    switch ($v.verdict) {
        'cpu' {
            if ($busy -lt 75) { $r.Mode = 'gpu-max'; $r.Reason = (T 'pmr.auto_cpu_gpu_max' $v.cpu_pct $why $sugg) }
            else { $r.Mode = 'cpu-saver'; $r.Reason = (T 'pmr.auto_cpu_saver' $v.cpu_pct $why $sugg) }
        }
        'gpu' { $r.Mode = 'gpu-light'; $r.Reason = (T 'pmr.auto_gpu' $v.gpu_pct $why) }
        'cap' { if ($busy -lt 70) { $r.Mode = 'gpu-max'; $r.Reason = (T 'pmr.auto_cap_gpu_max' $why) } else { $r.Mode = 'balanced'; $r.Reason = (T 'pmr.auto_cap_balanced' $why) } }
        default { $r.Mode = 'balanced'; $r.Reason = (T 'pmr.auto_mixed' $why $sugg) }
    }
    # VRAM (analyzer: near the 16 GB card's budget, or climbing through the session, larp #3949).
    $va = Get-VramAdvice $v
    if ($va) { $r.Reason += ' ' + $va }
    return $r
}

# VRAM advice of an analysed session, in the current language (analysis.json keeps the numbers).
function Get-VramAdvice($v) {
    if (-not $v) { return '' }
    $res = ''
    if ($v.PSObject.Properties['resolution']) { $res = [string]$v.resolution }
    $lower = if ($res -eq '4k') { T 'tip.res' '1440p' } elseif ($res -eq '1440p') { T 'tip.res' '1080p' } else { T 'tip.lower_preset' }
    if ($v.vram_rising) { $gb = if ($null -ne $v.vram_creep_mb) { ([double]$v.vram_creep_mb / 1024).ToString('F1', [Globalization.CultureInfo]::InvariantCulture) } else { '?' }; return (T 'tip.vram_rising' $gb $lower) }
    if ($v.vram_near_full) { $gb = if ($null -ne $v.vram_peak_mb) { ([double]$v.vram_peak_mb / 1024).ToString('F1', [Globalization.CultureInfo]::InvariantCulture) } else { '?' }; return (T 'tip.vram_near_full' $gb $lower) }
    return ''
}

# What a mode writes. A key is written when the chosen mode's value differs from what
# a mode wrote last time (mode.<key> in LnwZaTH.ini); a key the previous mode set and
# this one does not goes back to the original file's value, unless F10 changed it since.
function Get-ModeWrites($cfg, [string]$mode, [string]$file, $overlay) {
    $vals = [ordered]@{}
    if ($ModeSettings.Contains($mode)) { foreach ($mk in $ModeSettings[$mode].Keys) { $vals[$mk] = $ModeSettings[$mode][$mk] } }
    if ($overlay) { foreach ($mk in $overlay.Keys) { $vals[$mk] = $overlay[$mk] } }
    $current = Get-SettingsEntries (Read-SettingsFile $file)
    $orig = Get-OriginalEntries $file
    $all = @(); foreach ($m in $ModeSettings.Keys) { foreach ($k in $ModeSettings[$m].Keys) { if ($k -notin $all) { $all += $k } } }
    # Opt-in PS5 untested keys are tracked too, so turning ps5_fidelity_untested off clears them back.
    if ($Ps5UntestedSettings) { foreach ($k in $Ps5UntestedSettings.Keys) { if ($k -notin $all) { $all += $k } } }
    foreach ($mk in $vals.Keys) { if ($mk -notin $all) { $all += $mk } }
    $write = [ordered]@{}; $kept = @(); $set = @{}; $clear = @()
    foreach ($k in $all) {
        $now = if ($current.Contains($k)) { $current[$k].Value } else { $null }
        $last = $cfg["mode.$k"]
        if ($vals.Contains($k)) {
            $want = $vals[$k]
            if (-not $last -or $last -ne $want) { if ($now -ne $want) { $write[$k] = $want }; $set[$k] = $want }
            elseif ($now -ne $want) { $kept += "$k = $now" }
        } elseif ($last) {
            if ($now -eq $last) { $write[$k] = $(if ($orig -and $orig.Contains($k)) { $orig[$k].Value } else { $null }) }
            else { $kept += "$k = $now" }
            $clear += $k
        }
    }
    return @{ Write = $write; Kept = $kept; Set = $set; Clear = $clear }
}

# ================================================================ CPU
# Cores by efficiency class (GetLogicalProcessorInformationEx, RelationProcessorCore), as the
# engine's placement reads them: the highest class are the P-cores, lower ones E-cores.
$CpuTopology = @'
using System;
using System.Runtime.InteropServices;
public static class LnwCpu {
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetLogicalProcessorInformationEx(int relation, IntPtr buffer, ref int length);
    // { P-cores, P-threads, E-cores, E-threads, number of classes }, or null.
    public static int[] Classes() {
        int len = 0;
        GetLogicalProcessorInformationEx(0, IntPtr.Zero, ref len);
        if (len <= 0) return null;
        IntPtr buf = Marshal.AllocHGlobal(len);
        try {
            if (!GetLogicalProcessorInformationEx(0, buf, ref len)) return null;
            int top = 0, low = 255;
            for (int at = 0; at < len; at += Marshal.ReadInt32(buf, at + 4)) {
                int c = Marshal.ReadByte(buf, at + 9);
                if (c > top) top = c;
                if (c < low) low = c;
            }
            int[] r = new int[5];
            for (int at = 0; at < len; at += Marshal.ReadInt32(buf, at + 4)) {
                int c = Marshal.ReadByte(buf, at + 9);
                int groups = Marshal.ReadInt16(buf, at + 30), threads = 0;
                for (int g = 0; g < groups; g++) {
                    ulong m = (ulong)Marshal.ReadInt64(buf, at + 32 + g * 16);
                    while (m != 0) { threads += (int)(m & 1); m >>= 1; }
                }
                if (c == top) { r[0]++; r[1] += threads; } else { r[2]++; r[3] += threads; }
            }
            r[4] = (top == low) ? 1 : 2;
            return r;
        } finally { Marshal.FreeHGlobal(buf); }
    }
}
'@

function Get-CpuInfo {
    $info = @{ Name = 'CPU'; Cores = 0; Threads = 0; RamGB = 0; Vendor = ''; PCores = 0; PThreads = 0; ECores = 0; EThreads = 0; Hybrid = $false; Class = ''; ClassId = 'other' }
    try {
        $p = @(Get-CimInstance Win32_Processor)
        $info.Name = ($p[0].Name -replace '\s+', ' ').Trim(); $info.Vendor = $p[0].Manufacturer
        $info.Cores = ($p | Measure-Object NumberOfCores -Sum).Sum
        $info.Threads = ($p | Measure-Object NumberOfLogicalProcessors -Sum).Sum
    } catch { }
    try { $info.RamGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) } catch { }
    if (-not $info.Threads) { $info.Threads = [Environment]::ProcessorCount }
    try {
        if (-not ('LnwCpu' -as [type])) { Add-Type -TypeDefinition $CpuTopology }
        $t = [LnwCpu]::Classes()
        if ($t) { $info.PCores = $t[0]; $info.PThreads = $t[1]; $info.ECores = $t[2]; $info.EThreads = $t[3]; $info.Hybrid = ($t[4] -gt 1 -and $t[2] -gt 0) }
    } catch { }
    $intel = ($info.Vendor -match 'Intel') -or ($info.Name -match 'Intel')
    if ($info.Hybrid) {
        $info.ClassId = if ($intel) { 'hybrid-intel' } else { 'hybrid' }

    } elseif ($info.Cores -gt 0 -and $info.Cores -le 6) {
        $info.ClassId = 'six-core'

    } elseif ($info.Cores -gt 0) {

    }
    return $info
}

# The CPU class text, in the current language (computed when shown, so a language switch updates it).
function Get-CpuClassText($info) {
    if ($info.Hybrid) {
        $like = if ($info.PCores -le 6) { T 'class.hybrid_6' } elseif ($info.PCores -le 8) { T 'class.hybrid_8' } else { T 'class.hybrid_many' }
        return (T 'class.hybrid' $info.PCores $info.ECores $like)
    } elseif ($info.Cores -gt 0 -and $info.Cores -le 6) {
        return (T 'class.six' $info.Cores $info.Threads)
    } elseif ($info.Cores -gt 0) {
        return (T 'class.plain' $info.Cores $info.Threads)
    }
    return ''
}

# CPU options the launcher sets for this CPU class ("auto" choices). Evidence:
#  - LARP_CORES=free on hybrid Intel: free beat fast by 52% on a Core Ultra 245KF (larp #4253).
#    With the engine's #4666 guard, fast binds nothing anyway when the P-cores have fewer than
#    14 hardware threads (6 P-core parts), so free and fast only differ on 8+ P-core parts.
#  - pe (our own): fast + LARP_BACKGROUND_CORES=efficient: shader-compile and DirectStorage
#    workers on the E-cores once in play. Untested; offered for A/B against free / fast.
#  - LARP_PLAY_WORKERS=4 on 6-core / 12-thread CPUs (12400F class): at most 4 compile workers
#    once in play (the hold at the menu keeps all of them). A guess, not measured.
function Get-CpuTune($cfg, $cpu) {
    $r = @{ Env = [ordered]@{}; Notes = @() }
    $cores = $cfg['cpu_cores']
    if ($cores -eq 'auto') {
        if ($cpu.ClassId -eq 'hybrid-intel') { $r.Env['LARP_CORES'] = 'free'; $r.Notes += (T 'tune.auto_free') }
    } elseif ($cores -eq 'pe') {
        $r.Env['LARP_CORES'] = 'fast'; $r.Env['LARP_BACKGROUND_CORES'] = 'efficient'
        if (-not $cpu.Hybrid) { $r.Notes += (T 'tune.pe_no_e') }
        elseif ($cpu.PThreads -lt 14) { $r.Notes += (T 'tune.pe_guard' $cpu.PThreads) }
    } else { $r.Env['LARP_CORES'] = $cores }
    $pw = $cfg['play_workers']
    # Round 10: fewer background workers in play where they would take cores from the frame's
    # threads: 2 on CPUs with 6 threads or fewer, 3 on a low-tier 6-core / 12-thread CPU
    # (i5-10400F, Ryzen 5 3600), 4 on the other 6-core / 12-thread ones (12400F class).
    $tier = (Get-CpuTier $cpu).Tier
    if ($pw -eq 'auto') {
        if ($cpu.Threads -gt 0 -and $cpu.Threads -le 6) { $r.Env['LARP_PLAY_WORKERS'] = '2'; $r.Notes += (T 'tune.auto_play_n' 2) }
        elseif ($cpu.ClassId -eq 'six-core' -and $cpu.Threads -le 12) {
            $n = if ($tier -in 'entry', 'low') { '3' } else { '4' }
            $r.Env['LARP_PLAY_WORKERS'] = $n; $r.Notes += (T 'tune.auto_play_n' $n)
        }
    } elseif ($pw -ne 'off') { $r.Env['LARP_PLAY_WORKERS'] = $pw }
    # DirectStorage decompression: 3 workers on 6 threads or fewer (the engine's own cap is by RAM).
    if ($cfg['dstorage_workers'] -eq 'auto' -and $cpu.Threads -gt 0 -and $cpu.Threads -le 6) { $r.Env['LARP_DSTORAGE_WORKERS'] = '3' }
    return $r
}

# The engine's own cap for its pipeline workers by installed memory (make.rs / environment-variables.md):
# 4 up to 16 GB, 6 up to 24, 12 up to 32, 16 up to 64, 24 above. An explicit LARP_PRELOAD_THREADS
# skips that cap AND the AMD cap of 8, so the launcher applies both itself.
function Get-RamWorkerCap([double]$gb) {
    if ($gb -le 0) { return 8 } elseif ($gb -le 16.5) { return 4 } elseif ($gb -le 24.5) { return 6 } elseif ($gb -le 32.5) { return 12 } elseif ($gb -le 64.5) { return 16 } else { return 24 }
}
function Get-CompileWorkers($cfg, $gpu, $cpu) {
    if ($cfg['compile_workers'] -eq 'auto') { return '' }
    $n = [int]$cfg['compile_workers']
    if ($gpu.IsAmd) { $n = [math]::Min($n, 8) }
    $n = [math]::Min($n, (Get-RamWorkerCap $cpu.RamGB))
    if ($cpu.Threads -gt 0) { $n = [math]::Min($n, [math]::Max(1, $cpu.Threads)) }
    return [string][math]::Max(1, $n)
}

function Get-LastVerdict {
    $s = Get-LastSession
    if (-not $s) { return $null }
    $f = Join-Path $s 'analysis.json'
    if (-not (Test-Path -LiteralPath $f)) { return $null }
    try { return (Get-Content -LiteralPath $f -Raw | ConvertFrom-Json) } catch { return $null }
}

# ================================================================ perf logs
# logs\perf\<yyyyMMdd_HHmmss>_<preset>\  launch.json, perf.csv, summary.json, console.log
# logs\crash\                             crash bundles (zip-logs) + the console log of that run
function Remove-OldItems([string]$dir, [int]$keep, [switch]$Folders) {
    if (-not (Test-Path -LiteralPath $dir)) { return }
    $items = if ($Folders) { Get-ChildItem -LiteralPath $dir -Directory } else { Get-ChildItem -LiteralPath $dir -File }
    $items | Sort-Object Name -Descending | Select-Object -Skip $keep | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
}

function Get-LastSession {
    $perf = Join-Path $Root 'logs\perf'
    if (-not (Test-Path -LiteralPath $perf)) { return $null }
    $d = Get-ChildItem -LiteralPath $perf -Directory | Sort-Object Name -Descending | Select-Object -First 1
    if ($d) { return $d.FullName } else { return $null }
}

function Invoke-Analyzer([string]$session) {
    $script = Join-Path $Root 'LnwZaTH-Analyze.ps1'
    if (-not (Test-Path -LiteralPath $script)) { return @(T 'an.missing') }
    if (-not $session) { return @(T 'an.none') }
    try { return @(& $script -Session $session -Language (Get-LnwLanguage)) } catch { return @(T 'an.error' $_.Exception.Message) }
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
        $dlg.Description = T 'folder.desc' $GameExeName
        $dlg.ShowNewFolderButton = $false
        if ($current -and (Test-Path -LiteralPath $current)) { $dlg.SelectedPath = $current }
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        $sel = $dlg.SelectedPath.TrimEnd('\')
        if (Test-GameDir $sel) { return $sel }
        $r = [System.Windows.Forms.MessageBox]::Show((T 'folder.not_found' $GameExeName $sel),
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

# GPU detection for every vendor lives in LnwZaTH-System.ps1 (Get-GpuInfo); kept for old callers.
function Get-RadeonInfo { return (Get-GpuInfo) }

function Get-OsBuild { try { return [int](Get-CimInstance Win32_OperatingSystem).BuildNumber } catch { return 0 } }

function Set-HighPerformanceGpu([string]$exe) {
    try {
        $key = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        $cur = (Get-ItemProperty -Path $key -Name $exe -ErrorAction SilentlyContinue).$exe
        if ($cur -notmatch 'GpuPreference=2') { New-ItemProperty -Path $key -Name $exe -Value 'GpuPreference=2;' -PropertyType String -Force | Out-Null }
    } catch { Write-Host (T 'gpu.pref_fail' $_.Exception.Message) -ForegroundColor Yellow }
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
        Write-Host (T 'cache.stamp') -ForegroundColor Yellow
    }
    [IO.File]::WriteAllText($stampFile, $stamp, $Utf8)
}

# ---------------- memory defaults
# Stream budget (--stream-budget, MB) when stream_budget is empty or auto: the preset's own value
# (8 GB preset: 2500), else none, so the engine sizes it (pager.rs auto_stream_budget: a third of
# the card's memory on cards under 10 GiB, #1122). The engine's own recommender keeps "default"
# on every card: a budget above the card's share ends in eviction, one under the title's pool
# starves streaming (#4320). So VRAM pressure is answered with advice (textures/resolution), not
# a lower budget.
function Get-AutoStreamBudget($cfg, $gpu, $preset) {
    $want = [string]$cfg['stream_budget']
    if ($want -match '^\d+$') { return @{ Value = $want; Why = (T 'sb.set') } }
    if ($want -eq 'default') { return @{ Value = ''; Why = (T 'sb.default') } }
    if ($preset.Stream) { return @{ Value = [string]$preset.Stream; Why = (T 'sb.preset') } }
    return @{ Value = ''; Why = (T 'sb.engine') }
}

# Whether the game folder is on a hard disk or a network share (streaming from either stutters).
# MediaType from Storage (Get-PhysicalDisk); unknown -> no warning.
function Get-GameDiskWarning([string]$dir) {
    if ($dir -like '\\*') { return (T 'disk.network' $dir) }
    try {
        $letter = (Split-Path -Qualifier $dir).TrimEnd(':')
        $disk = Get-Partition -DriveLetter $letter -ErrorAction Stop | Get-Disk -ErrorAction Stop
        $pd = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$disk.Number }) | Select-Object -First 1
        if ($pd -and [string]$pd.MediaType -eq 'HDD') { return (T 'disk.hdd' $letter $pd.FriendlyName) }
        if ($pd -and [string]$pd.BusType -eq 'USB') { return (T 'disk.usb' $letter $pd.FriendlyName) }
    } catch { }
    return $null
}

# ---------------- unclean exit
# cache\.lnwzath-running is written before the game starts and removed when the launcher sees it
# end (any exit code). Found at the next start: the PC lost power, or the game or launcher was
# killed. The engine writes its cache files whole (temporary name, then rename; blobs carry a
# length and hash; appended lists are cut back to their last whole record), so this is a second
# line of defence: the user may move the cache aside (shaders compile again once).
function Test-UncleanExit([string]$cacheDir) {
    $m = Join-Path $cacheDir '.lnwzath-running'
    if (-not (Test-Path -LiteralPath $m)) { return $null }
    try { return [IO.File]::ReadAllText($m).Trim() } catch { return 'unknown' }
}
function Invoke-CacheQuarantine([string]$cacheDir) {
    $name = 'cache.quarantine-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
    Rename-Item -LiteralPath $cacheDir -NewName $name
    New-Item -ItemType Directory -Path $cacheDir | Out-Null
    Get-ChildItem -LiteralPath $Root -Directory -Filter 'cache.quarantine-*' | Sort-Object Name -Descending | Select-Object -Skip 2 |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    return (Join-Path $Root $name)
}
# Temporary files a killed run left in the cache (engine names: <entry>.<pid>.tmp,
# warm-manifest-v1.<pid>.tmp, .tmp-<pid>-<n>). Only while no LnwZaTH.exe runs.
function Remove-StaleCacheTemps([string]$cacheDir, [string]$exe) {
    if (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exe)) -ErrorAction SilentlyContinue) { return 0 }
    $old = @(Get-ChildItem -LiteralPath $cacheDir -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '*.tmp' -or $_.Name -like '.tmp-*' })
    foreach ($f in $old) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    return $old.Count
}
function Confirm-Quarantine([string]$since) {
    $text = T 'q.ask' $since
    if ($NoGui) { return ((Read-Host ($text + "`r`n" + (T 'q.prompt'))) -match '^(y|yes|ใช่)$') }
    Add-Type -AssemblyName System.Windows.Forms
    return ([System.Windows.Forms.MessageBox]::Show($text, 'LnwZaTH', 'YesNo', 'Warning', 'Button2') -eq 'Yes')
}

# Unsupported card (integrated / too old): ask before starting, in the current language.
function Confirm-TryAnyway($guard) {
    $text = (T 'guard.ask') + "`r`n`r`n" + (Format-GuardText $guard)
    if ($NoGui) { return ((Read-Host ($text + "`r`n" + (T 'guard.prompt'))) -match '^(y|yes|ใช่)$') }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        return ([System.Windows.Forms.MessageBox]::Show($text, 'LnwZaTH', 'YesNo', 'Warning', 'Button2') -eq 'Yes')
    } catch { return $true }
}

# Home female lead picker: Mandy Love (community mod for game build 1.0.2.1, mods\mandy-love\winmm.dll)
# is loaded by the engine's native mods\ loader as mods\mandy-love.asi. mandy copies it there and
# writes mods\protagonist-swap.ini (mod = on, lucia = mandy); lucia turns mod = off (keeping the
# .asi when a save has been swapped so the mod can give Lucia back, else removes the .asi).
# An older bin\winmm.dll copy of the same file is cleaned up (a foreign winmm.dll is left alone).
function Resolve-LnwProtagonistMod($cfg, [string]$exe, [bool]$dryRun) {
    $prot = [string]$cfg['protagonist']
    if ($prot -notin @('lucia', 'mandy')) { $prot = 'lucia' }
    $r = @{ Protagonist = $prot; Applied = $false; Mod = ''; Note = '' }
    $binDir = Split-Path -Parent $exe
    if (-not $binDir) { $binDir = Join-Path $Root 'bin' }
    $src = Join-Path $Root 'mods\mandy-love\winmm.dll'
    $tgt = Join-Path $Root 'mods\mandy-love.asi'
    $ini = Join-Path $Root 'mods\protagonist-swap.ini'
    $legacy = Join-Path $binDir 'winmm.dll'
    $hasSrc = Test-Path -LiteralPath $src
    $srcHash = if ($hasSrc) { (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash } else { '' }
    $tgtHash = if (Test-Path -LiteralPath $tgt) { (Get-FileHash -LiteralPath $tgt -Algorithm SHA256).Hash } else { '' }
    $ours = ($tgtHash -ne '' -and $tgtHash -eq $srcHash)
    if ($hasSrc -and (Test-Path -LiteralPath $legacy)) {
        $lh = (Get-FileHash -LiteralPath $legacy -Algorithm SHA256).Hash
        if ($lh -eq $srcHash -and -not $dryRun) { try { Remove-Item -LiteralPath $legacy -Force } catch { } }
    }
    $setIni = {
        param([string]$path, [string]$mode)
        $lines = @()
        if (Test-Path -LiteralPath $path) { $lines = @([IO.File]::ReadAllLines($path, [Text.Encoding]::UTF8)) }
        $keys = [ordered]@{ mod = $mode }
        if ($mode -eq 'on') { $keys['lucia'] = 'mandy'; $keys['swap_places'] = 'on' }
        $seen = @{}; $out = New-Object System.Collections.ArrayList
        foreach ($ln in $lines) {
            $t = $ln.Trim()
            if ($t -match '^([A-Za-z0-9_]+)\s*=') {
                $k = $Matches[1]
                if ($keys.Contains($k)) {
                    if (-not $seen.ContainsKey($k)) { [void]$out.Add($k + ' = ' + [string]$keys[$k]); $seen[$k] = $true }
                    continue
                }
            }
            [void]$out.Add($ln)
        }
        if ($out.Count -eq 0) { [void]$out.Add('; Protagonist Swap mod, Mandy-only build (read again every second while the game runs).') }
        foreach ($k in $keys.Keys) { if (-not $seen.ContainsKey($k)) { [void]$out.Add($k + ' = ' + [string]$keys[$k]) } }
        [IO.File]::WriteAllText($path, (($out -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    }
    if ($prot -eq 'mandy') {
        if (-not $hasSrc) { $r.Note = 'Mandy Love mod missing: mods\mandy-love\winmm.dll'; return $r }
        if ($dryRun) { $r.Applied = $true; $r.Mod = 'mandy-love (mods\mandy-love.asi)'; return $r }
        if (-not $ours) {
            $modsDir = Split-Path -Parent $tgt
            if (-not (Test-Path -LiteralPath $modsDir)) { [void](New-Item -ItemType Directory -Path $modsDir -Force) }
            Copy-Item -LiteralPath $src -Destination $tgt -Force
        }
        & $setIni $ini 'on'
        $r.Applied = $true; $r.Mod = 'mandy-love (mods\mandy-love.asi)'
        return $r
    }
    if ($ours) {
        $swapped = ''
        if (Test-Path -LiteralPath $ini) {
            foreach ($ln in [IO.File]::ReadAllLines($ini, [Text.Encoding]::UTF8)) {
                if ($ln -match '^\s*lucia_was_swapped\s*=\s*(.+?)\s*$') { $swapped = $Matches[1].ToLowerInvariant() }
            }
        }
        if ($swapped -eq 'yes' -or $swapped -eq 'on' -or $swapped -eq '1') {
            if (-not $dryRun) { & $setIni $ini 'off' }
            $r.Mod = 'mandy-love (mod = off; load a save once to restore Lucia)'
        } else {
            if (-not $dryRun) { try { Remove-Item -LiteralPath $tgt -Force } catch { } }
            $r.Mod = 'mandy-love (not loaded)'
        }
    }
    return $r
}

# ================================================================ launch
function Start-Game($cfg, $gpu, [bool]$forceClear) {
    $exe = Find-Exe
    if (-not $exe) { throw (T 'err.no_exe') }
    $gameDir = $cfg['game_dir']
    if (-not (Test-GameDir $gameDir)) { throw (T 'err.no_game' $GameExeName $gameDir) }
    # Weak / unsupported PC: say so in Thai or English and let the user decide (never a crash).
    $guard = Get-HardwareGuard $gpu $Cpu
    if ($guard.Level -ne 'ok') {
        Write-Host (T ('guard.level_' + $guard.Level)) -ForegroundColor Yellow
        foreach ($l in ((Format-GuardText $guard) -split "`r`n")) { Write-Host ('  ' + $l) -ForegroundColor Yellow }
        if ($guard.Level -eq 'unsupported' -and -not $DryRun -and -not (Confirm-TryAnyway $guard)) { return 0 }
    }
    $rp = Resolve-Preset $cfg['preset'] $gpu $guard
    if ($rp.Note) { Write-Host $rp.Note -ForegroundColor Cyan }
    $presetKey = $rp.Key
    $preset = $Presets[$presetKey]
    # Round 14 pre-flight: check the runtime components the chosen settings need and the key files
    # of the game folder; missing runtime files are fetched from pinned sources (auto_runtimes=1).
    # The WPF Play button already ran it (and set LnwPreflightDone), so it is not run twice.
    if (-not $script:LnwPreflightDone -and [string]$cfg['auto_runtimes'] -ne '0') {
        $prep = Get-IntendedPreparation $cfg $gpu $guard $Cpu
        [void](Invoke-RuntimePreflight -Ids @($prep.Ids) -Cfg $cfg -CheckOnly:$DryRun -GameDir $gameDir)
    }
    # Round 10: spare GPU time into a sharper upscaler step (from the last analysed session).
    $hr = Update-HeadroomStep $cfg $gpu $guard $Cpu
    if ($hr.Changed -and -not $DryRun) { Save-Ini $cfg }
    $scale = Get-EffectiveScale $preset $cfg $gpu $Cpu
    if ($scale -ne [string]$preset.Scale) { Write-Host (T 'hr.applied' $preset.Scale $scale) -ForegroundColor Cyan }
    $upscaler = Get-Upscaler $preset $gpu
    $dlssPreset = [string]$cfg['dlss_preset']
    if ($dlssPreset -notin @('auto', 'J', 'K', 'L', 'M')) { $dlssPreset = 'auto' }
    # Existing ps5_fidelity30 configs made before dlss_preset existed: auto on that card means K.
    if ($dlssPreset -eq 'auto' -and [string]$cfg['experience'] -eq 'ps5_fidelity30') { $dlssPreset = 'K' }
    $mfgMode = [string]$cfg['mfg_unlocker']
    if ($mfgMode -notin @('auto', 'off', 'on')) { $mfgMode = 'auto' }
    $mfgAllow = ($mfgMode -ne 'off')
    $plan = Get-FpsPlan $cfg['max_fps'] $cfg['fps_mode'] $cfg['frame_generation'] $cfg['fg_engine'] $presetKey $mfgAllow
    $assist = Get-CpuAssist $cfg $Cpu $gpu
    $ap = Get-AssistPlan $assist $cfg['max_fps'] $cfg['fps_mode'] $cfg['frame_generation'] $cfg['fg_engine'] $presetKey
    if ($ap) { $plan = $ap }

    foreach ($d in 'cache', 'data', 'logs', 'mods') {
        $p = Join-Path $Root $d; if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p | Out-Null }
    }
    $cacheDir = Join-Path $Root 'cache'
    $unclean = Test-UncleanExit $cacheDir
    if ($unclean) {
        if ($DryRun) { Write-Host (T 'q.dry' $unclean) -ForegroundColor Yellow }
        elseif ($cfg['unclean_exit_check'] -eq '1' -and (Confirm-Quarantine $unclean)) {
            $q = Invoke-CacheQuarantine $cacheDir
            Write-Host (T 'q.moved' $q) -ForegroundColor Yellow
        }
        if (-not $DryRun) { Remove-Item -LiteralPath (Join-Path $cacheDir '.lnwzath-running') -Force -ErrorAction SilentlyContinue }
    }
    if (-not $DryRun) {
        $temps = Remove-StaleCacheTemps $cacheDir $exe
        if ($temps -gt 0) { Write-Host (T 'q.temps' $temps) -ForegroundColor DarkGray }
    }
    Update-CacheStamp $cacheDir $exe $gpu.Driver ($cfg['clear_cache_on_change'] -eq '1') $forceClear
    if ($cfg['set_gpu_preference'] -eq '1') { Set-HighPerformanceGpu $exe }

    # ---- P0/P1: crash guard, [perf] settings, system changes (each recorded for rollback)
    $perfLaunchStart = Get-Date
    $perfResolved = Resolve-LnwPerfConfig $cfg $script:LnwPerfAbSet
    foreach ($pw in $perfResolved.Warnings) { Write-Host ('  [perf] ' + $pw) -ForegroundColor Yellow }
    $perfEff = $perfResolved.Perf
    $guardOn = ([string]$perfEff['crash_guard'] -eq 'on')
    if ([string]$perfEff['perf_safe_mode'] -eq 'off' -and (Read-LnwCrashGuard)['safe_mode']) { [void](Reset-LnwCrashGuard) }
    $guardRun = if ($DryRun) { @{ SafeMode = $false; Entered = $false } } else { Start-LnwCrashGuardLaunch $guardOn }
    $perfSafe = [bool]$guardRun.SafeMode
    if ($perfSafe) {
        $perfEff = Get-LnwPerfSafeConfig $perfEff
        Write-Host '  [perf] safe mode: the last launches crashed, so the P1 tweaks are off for this launch (-PerfResetSafeMode leaves safe mode)' -ForegroundColor Yellow
    }
    if ($guardRun.Entered) {
        Write-Host '  [perf] crash guard: safe mode starts now' -ForegroundColor Yellow
        if (-not $DryRun) {
            # Full safe mode (P5): restore the newest ini backup, roll back pending system changes,
            # keep a log with the reason. Never touches saves or game files.
            try { [void](Restore-LnwPerfChanges -why 'safe-mode') } catch { }
            $smr = Invoke-LnwSafeModeRecovery $IniPath $guardRun.State
            if ($smr.IniRestored) {
                $fresh = Read-Ini
                foreach ($fk in @($cfg.Keys)) { if ($fk -notin $fresh.Keys) { $cfg.Remove($fk) } }
                foreach ($fk in @($fresh.Keys)) { $cfg[$fk] = $fresh[$fk] }
                $r2 = Resolve-LnwPerfConfig $cfg $script:LnwPerfAbSet
                $guardOn = ([string]$r2.Perf['crash_guard'] -eq 'on')
                $perfEff = Get-LnwPerfSafeConfig $r2.Perf
                Write-Host ('  [perf] safe mode: restored ini backup ' + (Split-Path -Leaf ([string]$smr.Backup))) -ForegroundColor Yellow
            }
            if ($smr.LogFile) { Write-Host ('  [perf] safe mode log: ' + $smr.LogFile) -ForegroundColor Yellow }
        }
    }
    $script:LnwShaDiskEnabled = ([string]$perfEff['sha_cache_enabled'] -eq 'on')
    $perfQuiet = ([string]$perfEff['launch_log'] -eq 'quiet')
    $perfPacing = Get-LnwFramePacingOwner $perfEff $cfg $gpu
    $perfBefore = Invoke-LnwPerfBeforeLaunch $perfEff $exe ([bool]$DryRun)
    if (-not $perfQuiet) {
        Write-Host ('  [perf] profile={0} ab={1} pacing owner={2}{3}' -f $perfEff['perf_profile'], $perfEff['perf_ab'], $perfPacing.Owner, $(if ($perfSafe) { ' (safe mode)' } else { '' })) -ForegroundColor DarkGray
        foreach ($pn in $perfPacing.Notes) { Write-Host ('  [perf] ' + $pn) -ForegroundColor Yellow }
    }
    # From here on the game run is guarded: any launcher error still runs the after-launch restore and
    # crash guard update below instead of leaving pending changes behind.
    $rc = 1
    $perfProcStart = $perfLaunchStart
    $started = Get-Date
    $hasConsole = $false
    $launchFile = $null
    $launch = $null
    try {

    Get-ChildItem Env: | Where-Object { $_.Name -like 'LARP_*' -or $_.Name -like 'LNWZATH_*' } | ForEach-Object { Remove-Item -LiteralPath ("Env:" + $_.Name) }
    $bin = Split-Path -Parent $exe
    # Anti-Lag 2 is AMD-only (NVIDIA cards use Reflex, which the engine keeps on by default).
    $antilag = if ($plan.FrameGen -ne 'off') { 'off' } elseif ($gpu.IsAmd -and $cfg['antilag2'] -eq '1') { 'on' } else { 'off' }
    # Frame generation paints the output size, then the window scales it. A larger
    # picture than the screen spends the GPU on pixels that are never shown.
    if ($plan.FrameGen -ne 'off' -and $gpu.ScreenH -gt 0) {
        $fitRes = if ($gpu.ScreenH -ge 2160) { '4k' } elseif ($gpu.ScreenH -ge 1440) { '1440p' } else { '1080p' }
        $resRank = @{ '1080p' = 1080; '1440p' = 1440; '4k' = 2160 }
        if ($resRank.Contains($cfg['resolution']) -and $resRank[$cfg['resolution']] -gt $resRank[$fitRes]) {
            Write-Host (T 'note.fit_screen' $cfg['resolution'] $fitRes) -ForegroundColor Yellow
            $cfg['resolution'] = $fitRes
        }
    }
    # On 6 threads the GPU is idle while it waits for draws. Performance makes the
    # GPU rebuild a 1080p picture from a half-size render. It does not move draw submission.

    # Game options (F10 menu rows): to settings.ini, so the menu stays usable in game.
    $game = [ordered]@{
        resolution = $ResolutionSizes[$cfg['resolution']]
        frame_rate = $plan.FrameRate
        upscaler = $upscaler
        upscaler_mode = $scale
        frame_generation = $plan.FrameGen
        antilag2 = $antilag
    }
    if ($plan.FrameGen -ne 'off') { $game['frame_generator'] = $plan.Generator }
    $writeGame = ($cfg['write_game_settings'] -ne '0')
    $settingsFile = Get-SettingsPath $cfg
    # Engine-only options (no F10 row, or read once at start): environment.
    $envs = [ordered]@{
        LARP_GAME_DIR         = $gameDir
        LARP_CACHE_DIR        = $cacheDir
        LARP_DATA_DIR         = (Join-Path $Root 'data')
        LARP_FSR_PATH         = (Join-Path $Root 'bin\fsr')
        # DLSS / DLSS-FG models (nvngx_dlss.dll, nvngx_dlssg.dll) and Streamline (see LnwZaTH-Runtimes.ps1).
        LARP_DLSS_PATH        = $(if (Test-Path -LiteralPath (Join-Path $Root 'bin\dlss')) { Join-Path $Root 'bin\dlss' } else { '' })
        LARP_DISPLAY_MODE     = $cfg['display_mode']
        LARP_CONTROLS         = $cfg['controls']
        LARP_MOUSE_CAMERA     = 'direct'
    }
    # DLSS model preset (DLSS 4.5 transformer): explicit J/K/L/M -> LARP_DLSS_PRESET; auto leaves the engine default (M).
    if ($dlssPreset -ne 'auto' -and $upscaler -eq 'dlss') { $envs['LARP_DLSS_PRESET'] = $dlssPreset }
    # Built-in MFG Unlocker: DLSS multi-frame (3x-6x) on RTX 40 Ada needs it when the plan asks DLSS > 2x
    # (or mfg_unlocker=on); RTX 50 Blackwell does 3x-6x natively, env only when forced on.
    $mfgEnv = $false
    if ($gpu.IsNvidia -and $gpu.Arch -eq 'ada' -and $mfgMode -ne 'off' -and ($mfgMode -eq 'on' -or ($plan.Generator -eq 'dlss' -and $plan.Multiplier -gt 2))) { $mfgEnv = $true }
    elseif ($gpu.IsNvidia -and $gpu.Arch -eq 'blackwell' -and $mfgMode -eq 'on') { $mfgEnv = $true }
    if ($mfgEnv) { $envs['LARP_MFG_UNLOCKER'] = '1' }
    # DLSS frame generation runs on the engine's built-in NGX path: no Streamline interposer in the present chain.
    if ($plan.FrameGen -ne 'off' -and $plan.Generator -eq 'dlss') { $envs['LARP_FG_BACKEND'] = 'ngx' }
    if (-not $writeGame) {
        # Legacy: the same choices as variables. They win over settings.ini and LOCK those F10 rows.
        $envs['LARP_RESOLUTION'] = $cfg['resolution']; $envs['LARP_FRAME_RATE'] = $plan.FrameRate
        $envs['LARP_UPSCALER'] = $upscaler; $envs['LARP_UPSCALER_SCALE'] = $scale
        $envs['LARP_FRAME_GENERATION'] = $plan.FrameGen; $envs['LARP_ANTILAG2'] = if ($antilag -eq 'on') { '1' } else { '0' }
        if ($plan.FrameGen -ne 'off') { $envs['LARP_FRAME_GENERATOR'] = $plan.Generator }
    }
    if ($cfg['even_pacing'] -eq '1') {
        $envs['LARP_EVEN_PACING'] = '1'
        # Round 9: steady frame lock. The engine's frame wait on a high-resolution timer plus a short
        # spin, so frames begin on time to well under a millisecond (precise_pacing=0 turns it off).
        if ($cfg['precise_pacing'] -ne '0') { $envs['LARP_PRECISE_PACING'] = '1' }
    }
    if ($cfg['skip_intro'] -eq '1') { $envs['LARP_SKIP_INTRO'] = '1' }
    if ($plan.HighModes) { $envs['LARP_HIGH_REFRESH_MODES'] = '1' }
    if ($cfg['lift_30fps'] -eq '1' -and [int]$plan.FrameRate -gt 60) { $envs['LARP_FRAME_RATE_ALL'] = '1' }
    foreach ($sr in @((Join-Path $bin 'shader-replace'), (Join-Path $Root 'engine\target\shader-replace'))) {
        if (Test-Path -LiteralPath $sr) { $envs['LARP_SHADER_REPLACE'] = $sr; break }
    }
    $controlsIni = Join-Path $Root 'controls.ini'
    if (Test-Path -LiteralPath $controlsIni) { $envs['LARP_CONTROLS_INI'] = $controlsIni }
    if ($cfg['pipeline_wait_ms']) { $envs['LARP_PIPELINE_WAIT_MS'] = $cfg['pipeline_wait_ms'] }
    # CPU-side engine options (all real: see README "CPU"). Shader-compile workers:
    # unset = engine default (capped at 8 on AMD, amdxc64 crashes, and by RAM); a
    # chosen count is clamped here to the same caps, since an explicit value skips them.
    $pm = Resolve-PerfMode $cfg['perf_mode']
    if ($assist.Active -and $pm.Mode -ne 'ps5-fidelity') { $pm = @{ Mode = 'cpu-assist'; Reason = (T 'assist.reason'); SuggestFps = '' } }
    $cpuCfg = @{ compile_workers = $cfg['compile_workers'] }
    if ($pm.Mode -eq 'cpu-saver' -and $cfg['compile_workers'] -eq 'auto') { $cpuCfg.compile_workers = '4' }
    # Priority: Normal unless chosen. The engine raises its own frame threads and lowers its
    # compile workers; a higher process class lifts all of them (workers included).
    $priority = $cfg['cpu_priority']
    $workers = Get-CompileWorkers $cpuCfg $gpu $Cpu
    if ($workers) { $envs['LARP_PRELOAD_THREADS'] = $workers }
    $tune = Get-CpuTune $cfg $Cpu
    foreach ($k in $tune.Env.Keys) { $envs[$k] = $tune.Env[$k] }
    if ($cfg['present_queue'] -eq '1') { $envs['LARP_PRESENT_QUEUE'] = '1' }
    # Round 10 engine CPU helpers (engine/docs/lnwzath-cpu-plan.md). List lock: a lighter lock with
    # the same exclusion (on unless list_lock=std). View cache: on for CPU-bound PCs (view_cache=on
    # for every PC, off for none). Thread QoS: hot threads off EcoQoS, background work on EcoQoS on
    # hybrid CPUs in play (thread_qos=0 turns it off). Timing only: nothing drawn changes.
    if ($cfg['list_lock'] -ne 'std') { $envs['LARP_LIST_LOCK'] = 'light' }
    if ($cfg['view_cache'] -eq 'on' -or ($cfg['view_cache'] -eq 'auto' -and $guard.CpuBound)) { $envs['LARP_VIEW_CACHE'] = '1' }
    if ($cfg['thread_qos'] -eq '1') { $envs['LARP_THREAD_QOS'] = '1' }
    # Off by default. On a 6-thread or hybrid CPU this priority inverts and adds stutter
    # (LARP_AUDIO_MMCSS in environment-variables.md). The Advanced toggle still sets it.
    if ($cfg['audio_mmcss'] -eq '1') { $envs['LARP_AUDIO_MMCSS'] = '1' }
    if ($cfg['no_tearing'] -eq '1') { $envs['LARP_NO_TEARING'] = '1' }
    if ($gpu.IsNvidia -and $cfg['reflex'] -in @('on', 'boost', 'off')) { $envs['LARP_REFLEX'] = $cfg['reflex'] }
    if ($cfg['card_times'] -eq '1') { $envs['LARP_CARD_TIMES'] = '1' }
    if ($cfg['dstorage_workers'] -ne 'auto') { $envs['LARP_DSTORAGE_WORKERS'] = $cfg['dstorage_workers'] }
    if ($cfg['fast_first_compile'] -eq '1') { $envs['LARP_PIPELINE_HOLD_PRIORITY'] = 'normal' }
    if ($assist.Active) { $ae = Get-AssistEnv $cfg $Cpu; foreach ($k in $ae.Keys) { $envs[$k] = $ae[$k] } }
    # Game reverb DSP is convolution on CPU threads. auto = off when the run is CPU-bound (assist active or
    # cpu-saver perf mode); dsp_reverb=on keeps the game's reverb, off always bypasses it (LARP_DSP_REVERB).
    $dspMode = [string]$cfg['dsp_reverb']
    if ($dspMode -eq 'off' -or ($dspMode -eq 'auto' -and ($assist.Active -or $pm.Mode -eq 'cpu-saver'))) { $envs['LARP_DSP_REVERB'] = '0' }
    $sb = Get-AutoStreamBudget $cfg $gpu $preset
    $stream = $sb.Value
    # Memory defaults: kept mip levels capped at 256 MB (larp-amd #714: 1% low 13.9 -> 21.1 FPS
    # over a 50-minute session; engine default here would be ~512), ownerless view entries capped
    # (engine default 1048576, stated explicitly so a 0 from elsewhere cannot lift the cap).
    if ($cfg['kept_mips_mb'] -match '^\d+$') { $envs['LARP_KEPT_MIPS_MB'] = $cfg['kept_mips_mb'] }
    if ($cfg['ownerless_views'] -match '^\d+$' -and [int64]$cfg['ownerless_views'] -gt 0) { $envs['LARP_OWNERLESS_VIEWS'] = $cfg['ownerless_views'] }

    # Performance log (light: one CSV row a second from the engine; detailed: plus per-pass GPU times in console.log).
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $logsDir = Join-Path $Root 'logs'
    $session = $null
    $consoleLog = Join-Path $logsDir ("LnwZaTH-{0}.log" -f $stamp)
    if ($cfg['perf_log'] -ne 'off') {
        $session = Join-Path $logsDir ("perf\{0}_{1}" -f $stamp, $presetKey)
        $consoleLog = Join-Path $session 'console.log'
        $envs['LARP_PERF_LOG_DIR'] = $session
        if ($cfg['perf_log'] -eq 'detailed') { $envs['LARP_CARD_TIMES'] = '1' }
    }
    # Context for the engine's summary.json (read only by the performance log).
    $envs['LNWZATH_PRESET'] = $presetKey; $envs['LNWZATH_MAX_FPS'] = $cfg['max_fps']; $envs['LNWZATH_FPS_MODE'] = $cfg['fps_mode']
    $envs['LNWZATH_FRAME_RATE'] = $plan.FrameRate; $envs['LNWZATH_FRAME_GENERATION'] = $plan.FrameGen; $envs['LNWZATH_FRAME_GENERATOR'] = $plan.Generator
    $envs['LNWZATH_UPSCALER'] = $upscaler; $envs['LNWZATH_UPSCALER_MODE'] = $scale; $envs['LNWZATH_RESOLUTION'] = $cfg['resolution']
    $envs['LNWZATH_CONSOLE'] = $preset.Profile; $envs['LNWZATH_STREAM_BUDGET'] = $stream
    foreach ($k in @($cfg.Keys)) { if ($k -like 'env.LARP_*') { $envs[$k.Substring(4)] = $cfg[$k] } }
    # Never keep every graphics pipeline in RAM below 64 GB (engine docs; host commit runs out).
    if ($envs.Contains('LARP_KEEP_GRAPHICS_PIPELINES') -and [string]$envs['LARP_KEEP_GRAPHICS_PIPELINES'] -notin @('', '0') -and $Cpu.RamGB -lt 63) {
        Write-Host (T 'note.keep_graphics' $Cpu.RamGB) -ForegroundColor Yellow
        $envs.Remove('LARP_KEEP_GRAPHICS_PIPELINES')
    }
    # P1 frame pacing: when the launcher owns pacing and fps_cap > 0, the engine cap
    # (LARP_FRAME_RATE) is set for this launch only. Nothing is written to settings.ini.
    if ($perfPacing.ApplyLauncherCap) {
        $envs['LARP_FRAME_RATE'] = [string]$perfPacing.Cap
        Write-Host ('  [perf] launcher frame cap {0} FPS for this launch (LARP_FRAME_RATE)' -f $perfPacing.Cap) -ForegroundColor Cyan
    }
    foreach ($k in $envs.Keys) { if ([string]$envs[$k] -ne '') { Set-Item -LiteralPath ("Env:" + $k) -Value ([string]$envs[$k]) } }

    $runArgs = @('run', (Join-Path $gameDir $GameExeName), '--console', $preset.Profile, '--execute')
    if ($stream) { $runArgs += @('--stream-budget', $stream) }
    if ($cfg['card_budget']) { $runArgs += @('--card-budget', $cfg['card_budget']) }

    $usesFsr = ($upscaler -eq 'fsr' -or $plan.Generator -eq 'fsr')
    if ($usesFsr -and -not (Test-FsrDlls)) {
        Write-Host (T 'warn.fsr1') -ForegroundColor Yellow
        Write-Host (T 'warn.fsr2') -ForegroundColor Yellow
    }
    if ($gpu.IsNvidia) {
        if (-not (Test-DlssDll)) { Write-Host (T 'warn.dlss_missing') -ForegroundColor Yellow }
        elseif ($gpu.Arch -in 'ada', 'blackwell' -and $plan.Multiplier -gt 1 -and -not (Test-DlssFgDll)) { Write-Host (T 'warn.dlssg_missing') -ForegroundColor Yellow }
        # NVIDIA shader heap (0x887A0005 crashes, upstream #3281): read-only check, the fix needs admin.
        if (-not $DryRun -and $cfg['nv_heap_check'] -ne '0') {
            $want = Get-NvHeapWanted $gpu
            $heap = Get-NvShaderHeap $exe
            if ($heap.Known -and $heap.MB -lt $want) {
                Write-Host (T 'warn.nv_heap' $heap.MB $want) -ForegroundColor Yellow
                Write-Host ('  & "{0}" nv-profile --mb {1}' -f $exe, $want) -ForegroundColor Yellow
            }
            if ($heap.Duplicate) { Write-Host (T 'chk.heap_duplicate') -ForegroundColor Yellow }
        }
    }
    if ($cfg['disk_check'] -eq '1') { $diskWarn = Get-GameDiskWarning $gameDir; if ($diskWarn) { Write-Host (T 'warn.prefix' $diskWarn) -ForegroundColor Yellow } }
    $build = Get-OsBuild
    if ($build -gt 0 -and $build -lt 26100) {
        Write-Host (T 'note.win_build' $build) -ForegroundColor Yellow
    }
    if ($gpu.RefreshHz -gt 0 -and $plan.Multiplier * [int]$plan.FrameRate -gt $gpu.RefreshHz -and $cfg['max_fps'] -ne 'unlimited') {
        Write-Host (T 'note.hz' $gpu.RefreshHz) -ForegroundColor Yellow
    }

    if ($priority -ne 'normal') {
        Write-Host (T 'note.prio1' $priority) -ForegroundColor Yellow
        Write-Host (T 'note.prio2') -ForegroundColor Yellow
    }
    # AMD-only rule (#386: RDNA wave64): only meaningful when the card is AMD.
    $wave = [string]$envs['LARP_HOST_MAX_WAVE']
    if ($gpu.IsAmd -and $wave.Trim() -eq '32') {
        Write-Host (T 'warn.wave1') -ForegroundColor Yellow
        Write-Host (T 'warn.wave2') -ForegroundColor Yellow
    }
    Write-Host ''
    Write-Host '  LnwZaTH' -ForegroundColor Red
    Write-Host (T 'row.gpu' $gpu.Name $gpu.Driver $gpu.VramGB)
    Write-Host (T 'row.target' $plan.Summary)
    Write-Host (T 'row.preset' (T ('preset.' + $presetKey)) $cfg['resolution'])
    Write-Host (T 'row.upscaler' $(if ($upscaler -eq 'dlss') { 'DLSS' } else { 'FSR' }) $preset.Profile $(if ($gpu.IsNvidia) { T 'row.reflex' } elseif ($antilag -eq 'on') { 'Anti-Lag 2' } else { '-' }))
    Write-Host (T 'row.memory' $(if ($stream) { "$stream MB" } else { T 'sb.engine_default' }) $sb.Why $(if ($envs['LARP_KEPT_MIPS_MB']) { $envs['LARP_KEPT_MIPS_MB'] } else { T 'row.default' }) $(if ($envs['LARP_OWNERLESS_VIEWS']) { $envs['LARP_OWNERLESS_VIEWS'] } else { T 'row.default' }))
    Write-Host (T 'row.game' $gameDir)
    Write-Host (T 'row.cpu' $Cpu.Name $Cpu.Cores $Cpu.Threads $Cpu.RamGB $priority $(if ($workers) { $workers } else { T 'cpu.engine_defaults' }))
    if (Get-CpuClassText $Cpu) { Write-Host (T 'row.cpu_class' (Get-CpuClassText $Cpu) $(if ($envs['LARP_CORES']) { $envs['LARP_CORES'] } else { T 'cpu.engine_defaults' }) $(if ($envs['LARP_PLAY_WORKERS']) { T 'row.play_workers' $envs['LARP_PLAY_WORKERS'] } else { '' })) }
    if (-not $perfQuiet) { foreach ($n in $tune.Notes) { Write-Host (T 'row.cpu_note' $n) -ForegroundColor DarkGray } }
    Write-Host (T 'row.mode' $pm.Reason)
    Write-Host (T 'row.cpu_assist' $(if ($assist.Active) { T 'assist.on' } else { T 'assist.off' }) $(if ($assist.Auto) { T 'assist.auto' } else { T 'assist.manual' }) $(if ($assist.Why.Count) { ($assist.Why | ForEach-Object { T ('assist.why_' + $_) }) -join ', ' } else { '-' }))
    if ($assist.Active) { Write-Host (T 'assist.explain') -ForegroundColor DarkGray }
    Write-Host (T 'row.settings' $(if ($writeGame) { $settingsFile + (T 'row.settings_ini') } else { T 'row.settings_env' }))
    $managed = if ($writeGame) { Get-ManagedWrites $cfg $game $settingsFile ([bool]$assist.Active) } else { @{ Write = [ordered]@{}; Kept = @() } }
    $modeOverlay = $null
    if ($pm.Mode -eq 'ps5-fidelity' -and [string]$cfg['ps5_fidelity_untested'] -eq 'on') { $modeOverlay = $Ps5UntestedSettings }
    $modeW = if ($writeGame -and $cfg['game_settings_policy'] -ne 'never') { Get-ModeWrites $cfg $pm.Mode $settingsFile $modeOverlay } else { @{ Write = [ordered]@{}; Kept = @(); Set = @{}; Clear = @() } }
    foreach ($k in $modeW.Write.Keys) { $managed.Write[$k] = $modeW.Write[$k] }
    $managed.Kept += $modeW.Kept
    foreach ($k in $managed.Write.Keys) { Write-Host (T 'row.write' $k $(if ($null -eq $managed.Write[$k]) { T 'row.write_removed' } else { $managed.Write[$k] })) }
    foreach ($kv in $managed.Kept) { Write-Host (T 'row.kept' $kv) -ForegroundColor DarkGray }
    Write-Host (T 'row.perf' $(if ($session) { "$($cfg['perf_log'])  ->  $session" } else { T 'row.off' }))
    Write-Host (T 'row.ingame')
    Write-Host ''
    $protMod = Resolve-LnwProtagonistMod $cfg $exe ([bool]$DryRun)
    if ($protMod.Note) { Write-Host ('  protagonist: ' + $protMod.Note) -ForegroundColor Yellow }
    if ($DryRun) {
        foreach ($k in $envs.Keys) { if ([string]$envs[$k] -ne '') { Write-Host ("  {0}={1}" -f $k, $envs[$k]) } }
        Write-Host ("  & `"{0}`" {1}" -f $exe, ($runArgs -join ' '))
        return 0
    }
    if ($writeGame -and $managed.Write.Count -gt 0) {
        [void](Update-GameSettings $settingsFile $managed.Write $Catalog ([int]$cfg['settings_backup_keep']))
    }
    if ($writeGame) {
        foreach ($k in $game.Keys) { if ($game[$k]) { $cfg["applied.$k"] = [string]$game[$k] } }
        foreach ($k in $modeW.Set.Keys) { $cfg["mode.$k"] = $modeW.Set[$k] }
        foreach ($k in $modeW.Clear) { $cfg.Remove("mode.$k") }
        Save-Ini $cfg
    }
    $keep = [int]$cfg['perf_log_keep']
    if ($session) {
        Remove-OldItems (Join-Path $logsDir 'perf') ($keep - 1) -Folders
        New-Item -ItemType Directory -Path $session -Force | Out-Null
    }
    $launch = [ordered]@{
        schema = 'lnwzath-launch-1'; started = (Get-Date).ToString('s'); exe = (Split-Path -Leaf $exe)
        gpu = $gpu.Name; driver = $gpu.Driver; vram_gb = $gpu.VramGB; monitor_hz = $gpu.RefreshHz; windows_build = $build
        preset = $presetKey; preset_chosen = $cfg['preset']; gpu_vendor = $gpu.Vendor; gpu_arch = $gpu.Arch; guard = $guard.Level; cpu_assist = $(if ($assist.Active) { 'on' } else { 'off' }); resolution = $cfg['resolution']; max_fps = $cfg['max_fps']; fps_mode = $cfg['fps_mode']
        frame_rate = $plan.FrameRate; frame_generation = $plan.FrameGen; frame_generator = $plan.Generator; multiplier = $plan.Multiplier
        upscaler = $upscaler; upscaler_mode = $scale; console = $preset.Profile; stream_budget = $stream; card_budget = $cfg['card_budget']
        dlss_preset = $(if ($envs['LARP_DLSS_PRESET']) { [string]$envs['LARP_DLSS_PRESET'] } else { 'default' })
        mfg_unlocker = $(if ($envs['LARP_MFG_UNLOCKER']) { 'on' } else { 'off' })
        protagonist = $protMod.Protagonist; protagonist_applied = $protMod.Applied; protagonist_mod = $protMod.Mod; protagonist_note = $protMod.Note
        cpu = $Cpu.Name; cpu_cores = $Cpu.Cores; cpu_threads = $Cpu.Threads; ram_gb = $Cpu.RamGB
        perf_mode = $cfg['perf_mode']; perf_mode_used = $pm.Mode; perf_mode_reason = $pm.Reason
        cpu_priority = $priority; compile_workers = $(if ($workers) { $workers } else { 'auto' }); cpu_placement = $cfg['cpu_cores']
        cpu_class = $(Get-CpuClassText $Cpu); p_cores = $Cpu.PCores; e_cores = $Cpu.ECores; larp_cores = $envs['LARP_CORES']; play_workers = $envs['LARP_PLAY_WORKERS']
        background_cores = $envs['LARP_BACKGROUND_CORES']; present_queue = $cfg['present_queue']; card_times = $envs['LARP_CARD_TIMES']
        settings_written = @($managed.Write.Keys); settings_kept = $managed.Kept
        even_pacing = $cfg['even_pacing']; precise_pacing = $envs['LARP_PRECISE_PACING'];
        list_lock = $envs['LARP_LIST_LOCK']; view_cache = $envs['LARP_VIEW_CACHE']; thread_qos = $envs['LARP_THREAD_QOS']
        cpu_tier = $guard.CpuTier.Tier; cpu_score = $guard.CpuTier.Score; cpu_bound = $guard.CpuBound; headroom_step = $cfg['headroom_step']; upscaler_mode_preset = $preset.Scale; antilag2 = $antilag; settings_via = $(if ($writeGame) { 'settings.ini' } else { 'env' })
        perf_log = $cfg['perf_log']; plan = $plan.Summary
    }
    $launchFile = if ($session) { Join-Path $session 'launch.json' } else { $null }
    if ($launchFile) { [IO.File]::WriteAllText($launchFile, ($launch | ConvertTo-Json), $Utf8) }
    $started = Get-Date
    # Process priority: set on the game process once it is up (a child does not inherit High).
    $prio = $null
    if ($priority -ne 'normal') {
        $prioName = if ($priority -eq 'high') { 'High' } else { 'AboveNormal' }
        $prio = [powershell]::Create()
        [void]$prio.AddScript({
                param($name, $class, $after)
                $until = (Get-Date).AddSeconds(120)
                while ((Get-Date) -lt $until) {
                    $ps = @(Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -ge $after })
                    if ($ps.Count) { foreach ($x in $ps) { try { $x.PriorityClass = $class } catch { } }; break }
                    Start-Sleep -Milliseconds 500
                }
            }).AddArgument([IO.Path]::GetFileNameWithoutExtension($exe)).AddArgument($prioName).AddArgument($started.AddSeconds(-2))
        [void]$prio.BeginInvoke()
    }
    # P1: process placement (affinity, power throttling) once the engine process is up.
    $perfWatch = $null
    $perfMask = [uint64]0
    if (-not $DryRun -and ([string]$perfEff['affinity_mode'] -ne 'off' -or [string]$perfEff['power_throttling'] -eq 'off')) {
        $perfMask = Get-LnwAffinityMask ([string]$perfEff['affinity_mode']) $Cpu
        $perfNoThrottle = ([string]$perfEff['power_throttling'] -eq 'off')
        $perfWatch = [powershell]::Create()
        [void]$perfWatch.AddScript({
                param($name, $after, $mask, $noThrottle, $perfRoot)
                . (Join-Path $perfRoot 'LnwZaTH-Safety.ps1')
                . (Join-Path $perfRoot 'LnwZaTH-Perf-Apply.ps1')
                $script:LnwPerfRoot = $perfRoot
                $until = (Get-Date).AddSeconds(120)
                while ((Get-Date) -lt $until) {
                    $found = @(Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { try { $_.StartTime -ge $after } catch { $false } })
                    if ($found.Count) {
                        foreach ($one in $found) {
                            if ([uint64]$mask -ne 0) { try { $one.ProcessorAffinity = [IntPtr][int64][uint64]$mask } catch { } }
                            if ($noThrottle) { try { Initialize-LnwPerfNative; [void][LnwPerfNative]::DisablePowerThrottling($one.Handle) } catch { } }
                        }
                        Write-LnwPerfAudit 'process' 'watch' ('mask=0x{0:X} no_throttle={1} count={2}' -f [uint64]$mask, $noThrottle, $found.Count)
                        break
                    }
                    Start-Sleep -Milliseconds 300
                }
            }).AddArgument([IO.Path]::GetFileNameWithoutExtension($exe)).AddArgument($started.AddSeconds(-2)).AddArgument($perfMask).AddArgument($perfNoThrottle).AddArgument($Root)
        [void]$perfWatch.BeginInvoke()
    }
    $perfProcStart = Get-Date
    $marker = Join-Path $cacheDir '.lnwzath-running'
    [IO.File]::WriteAllText($marker, (Get-Date).ToString('s'), $Utf8)
    $hasConsole = $false
    try { $hasConsole = (-not [Console]::IsInputRedirected) -and ([Console]::WindowHeight -gt 0) } catch { $hasConsole = $false }
    Push-Location $Root
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($NoGui -and $hasConsole) {
            & $exe @runArgs 2>&1 | ForEach-Object { "$_" } | Tee-Object -LiteralPath $consoleLog | Out-Host
            $rc = $LASTEXITCODE
        } else {
            $errLog = [IO.Path]::ChangeExtension($consoleLog, '.stderr.log')
            $escapedArgs = @($runArgs | ForEach-Object {
                $a = [string]$_
                if ($a -match '[\s"]') { '"' + ($a -replace '(\\+)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' } else { $a }
            })
            $spParams = @{
                FilePath               = $exe
                WorkingDirectory       = $Root
                WindowStyle            = 'Hidden'
                RedirectStandardOutput = $consoleLog
                RedirectStandardError  = $errLog
                Wait                   = $true
                PassThru               = $true
            }
            if ($escapedArgs.Count -gt 0) { $spParams['ArgumentList'] = ($escapedArgs -join ' ') }
            $proc = Start-Process @spParams
            $rc = if ($null -ne $proc) { $proc.ExitCode } else { 1 }
            if (Test-Path -LiteralPath $errLog) {
                try {
                    $errText = [IO.File]::ReadAllText($errLog)
                    if ($errText.Length -gt 0) {
                        [IO.File]::AppendAllText($consoleLog, "`r`n" + $errText, (New-Object System.Text.UTF8Encoding($false)))
                    }
                    Remove-Item -LiteralPath $errLog -Force -ErrorAction SilentlyContinue
                } catch { }
            }
        }
    } finally {
        $ErrorActionPreference = $prevEap
        Pop-Location; if ($prio) { try { $prio.Stop(); $prio.Dispose() } catch { } }
        # The launcher saw the game end (whatever its exit code): not an unclean exit.
        Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue
        if ($perfWatch) { try { $perfWatch.Stop(); $perfWatch.Dispose() } catch { } }
    }
    } catch {
        # A launcher error after the before-launch hooks: remember the reason; the blocks below
        # still restore the system changes, close the crash guard and write the timing row.
        Write-LnwPerfAudit 'launch' 'exception-before-game-end' $_.Exception.Message
        try { Write-Host ('  [perf] launch error: ' + $_.Exception.Message) -ForegroundColor Yellow } catch { }
        $rc = 1
        if ($launchFile) { try { $launch['error'] = $_.Exception.Message } catch { } }
    }
    # P0/P1: put back changes that last only while the game runs, update the crash guard,
    # save the SHA-256 cache and write the launch timing row.
    try {
        $perfEnd = Get-Date
        [void](Restore-LnwPerfChanges -OnlyGameExit -why 'game-exit')
        $perfRunSec = ($perfEnd - $perfProcStart).TotalSeconds
        [void](Complete-LnwCrashGuardLaunch $guardOn ($rc -ne 0) $perfRunSec)
        [void](Save-LnwShaCache)
        Write-LnwLaunchTiming @{ time = $perfLaunchStart.ToString('s'); label = $(if ($perfSafe) { 'safe' } elseif ($perfEff['perf_ab'] -eq 'off') { 'A' } else { 'B' }); perf_ab = $perfEff['perf_ab']; perf_profile = $perfEff['perf_profile']; safe_mode = $perfSafe; launch_to_process_ms = [int]($perfProcStart - $perfLaunchStart).TotalMilliseconds; process_run_s = [int]$perfRunSec; exit_code = $rc; sha_cache_hits = $script:LnwShaStats.hit; sha_cache_misses = $script:LnwShaStats.miss }
    } catch { Write-LnwPerfAudit 'launch' 'after-game-failed' $_.Exception.Message }
    if ($launchFile) {
        $launch['ended'] = (Get-Date).ToString('s'); $launch['exit_code'] = $rc
        [IO.File]::WriteAllText($launchFile, ($launch | ConvertTo-Json), $Utf8)
    }
    if ($rc -ne 0) {
        Write-Host (T 'end.code' $rc) -ForegroundColor Yellow
        $crash = Join-Path $logsDir 'crash'
        New-Item -ItemType Directory -Path $crash -Force | Out-Null
        $prevZipEap = $ErrorActionPreference; try { $ErrorActionPreference = 'Continue'; & $exe zip-logs 2>&1 | ForEach-Object { "$_" } | Out-Host } finally { $ErrorActionPreference = $prevZipEap }
        Get-ChildItem -LiteralPath $logsDir -Filter '*.zip' -File | Where-Object { $_.LastWriteTime -ge $started } |
            ForEach-Object { Move-Item -LiteralPath $_.FullName -Destination $crash -Force }
        if (Test-Path -LiteralPath $consoleLog) { Copy-Item -LiteralPath $consoleLog -Destination (Join-Path $crash ("{0}-console.log" -f $stamp)) }
        Remove-OldItems $crash 20
        Write-Host (T 'end.crash' $crash) -ForegroundColor Yellow
        # What to try for this exit code (device removed, out of memory, ...), saved beside the logs too.
        $advice = Get-CrashAdvice $rc $gpu $Cpu
        Write-Host ''
        foreach ($l in $advice) { Write-Host ('  ' + $l) -ForegroundColor Cyan }
        try { [IO.File]::WriteAllText((Join-Path $crash ("{0}-advice.txt" -f $stamp)), ($advice -join "`r`n"), (New-Object System.Text.UTF8Encoding($true))) } catch { }
        if ($hasConsole) {
            Read-Host (T 'press_enter') | Out-Null
        } else {
            try {
                Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
                $msg = (T 'end.code' $rc) + "`r`n`r`n" + ($advice -join "`r`n") + "`r`n`r`n" + (T 'end.crash' $crash)
                [void][System.Windows.Forms.MessageBox]::Show($msg, 'LnwZaTH', 'OK', 'Warning')
            } catch { }
        }
    } elseif ($session) {
        Write-Host ''
        Invoke-Analyzer $session | Out-Host
    }
    return $rc
}

# ================================================================ GUI
# Every window shares one theme ($Theme colours, $Fonts) and two layout helpers ($Pt, $Sz) that
# scale 96-DPI coordinates to the screen's DPI. The names are unique on purpose: PowerShell
# variable names are case-insensitive, so short names like $C / $F / $P / $S were shadowed by
# locals and handler parameters ($c, $f, $p, param($s)) in round 6.
$DarkTitleBar = @'
using System;
using System.Runtime.InteropServices;
public static class LnwDwm {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
    public static void Dark(IntPtr h) { int on = 1; DwmSetWindowAttribute(h, 20, ref on, 4); }
}
public static class LnwDpi {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@

function Initialize-LnwUi {
    if ($script:UiReady) { return }
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    try { if (-not ('LnwDwm' -as [type])) { Add-Type -TypeDefinition $DarkTitleBar -ErrorAction Stop } } catch { }
    # Crisp text at 125-150 % scaling: the process draws at the real DPI, and every coordinate
    # goes through $Pt / $Sz (fonts are in points and scale by themselves).
    try { [void][LnwDpi]::SetProcessDPIAware() } catch { }
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $script:UiK = 1.0
    try { $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $script:UiK = [math]::Max(1.0, $g.DpiX / 96.0); $g.Dispose() } catch { }
    # Ember palette (Round 14): warm charcoal surfaces, orange accent with dark ink on it,
    # soft warm grays for text. One token table drives every window (WPF + WinForms).
    $script:Theme = @{
        Bg = [System.Drawing.Color]::FromArgb(12, 11, 10); Card = [System.Drawing.Color]::FromArgb(20, 18, 16)
        CardHi = [System.Drawing.Color]::FromArgb(38, 34, 31); Sel = [System.Drawing.Color]::FromArgb(35, 22, 13)
        Field = [System.Drawing.Color]::FromArgb(28, 25, 23); Line = [System.Drawing.Color]::FromArgb(42, 37, 34)
        Fg = [System.Drawing.Color]::FromArgb(245, 242, 238); Muted = [System.Drawing.Color]::FromArgb(168, 159, 150)
        Accent = [System.Drawing.Color]::FromArgb(249, 115, 22); Accent2 = [System.Drawing.Color]::FromArgb(253, 186, 116)
        AccentFg = [System.Drawing.Color]::FromArgb(23, 10, 2)
        Gold = [System.Drawing.Color]::FromArgb(251, 191, 36)
        Ok = [System.Drawing.Color]::FromArgb(74, 222, 128); Bad = [System.Drawing.Color]::FromArgb(248, 113, 113)
        Warn = [System.Drawing.Color]::FromArgb(251, 191, 36); Status = [System.Drawing.Color]::FromArgb(9, 8, 7)
        Disabled = [System.Drawing.Color]::FromArgb(58, 52, 47)
        DisabledText = [System.Drawing.Color]::FromArgb(138, 129, 120)
    }
    $script:LnwIcon = $null
    try {
        $icoPath = Join-Path $Root 'assets\LnwZaTH.ico'
        if (Test-Path -LiteralPath $icoPath) { $script:LnwIcon = New-Object System.Drawing.Icon($icoPath) }
    } catch { }
    # Round 12b: bundled IBM Plex Sans Thai (clean, comfortable Thai at 12-16 px), system fallback otherwise.
    [void](Get-LnwFontFamily)
    $script:Fonts = @{
        Ui = New-LnwFont 10 'Regular'; Small = New-LnwFont 9.25 'Regular'
        Cap = New-LnwFont 8.75 'SemiBold'; Seg = New-LnwFont 10.25 'Medium'
        Logo = New-LnwFont 20 'SemiBold' 'Segoe UI Semibold'
        Tag = New-LnwFont 10.25 'Medium'; Play = New-LnwFont 17 'SemiBold'
        PlaySub = New-LnwFont 9.5 'Regular'; Tiny = New-LnwFont 8.25 'Medium'
        Big = New-LnwFont 15 'SemiBold'
        H2 = New-LnwFont 10.75 'SemiBold'
        CardTitle = New-LnwFont 12 'SemiBold'
    }
    $script:Pt = { param($x, $y) New-Object System.Drawing.Point([int][math]::Round($x * $script:UiK), [int][math]::Round($y * $script:UiK)) }
    $script:Sz = { param($w, $h) New-Object System.Drawing.Size([int][math]::Round($w * $script:UiK), [int][math]::Round($h * $script:UiK)) }
    $script:LnwBindings = New-Object System.Collections.ArrayList
    $script:UiReady = $true
}

# A window taller or wider than the screen (1366x768 at 125 %) gets scroll bars instead of
# running off the screen.
function Set-FitToScreen($form) {
    try {
        $wa = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position).WorkingArea
        if ($form.Height -gt $wa.Height -or $form.Width -gt $wa.Width) {
            $form.AutoScroll = $true
            $form.Size = New-Object System.Drawing.Size([math]::Min($form.Width, $wa.Width), [math]::Min($form.Height, $wa.Height))
        }
    } catch { }
}

# Every text set from the string table is registered, so a language switch can redo it.
function Set-T($ctrl, [string]$prop, [string]$key) {
    [void]$script:LnwBindings.Add(@{ C = $ctrl; P = $prop; K = $key; A = @() })
    $ctrl.$prop = T $key
    return $ctrl
}
function Update-Bindings {
    foreach ($b in $script:LnwBindings) {
        try {
            if ($b.P -eq 'Items') {
                $sel = $b.C.SelectedIndex
                $b.C.Items.Clear()
                foreach ($k in $b.K) { [void]$b.C.Items.Add((T $k)) }
                if ($sel -ge 0 -and $sel -lt $b.C.Items.Count) { $b.C.SelectedIndex = $sel }
            } elseif ($b.P -eq 'Tip') {
                $b.Tip.SetToolTip($b.C, (T $b.K))
            } else {
                $b.C.($b.P) = if ($b.A -and $b.A.Count) { T $b.K @($b.A) } else { T $b.K }
                if ($b.Help) { $b.C.($b.P) = Add-HelpNote ([string]$b.C.($b.P)) $b.Help }
            }
        } catch { }
    }
}
function New-FlatButton($parent, $text, $x, $y, $w, $h) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.FlatStyle = 'Flat'; $b.BackColor = $Theme.Field; $b.ForeColor = $Theme.Fg; $b.FlatAppearance.BorderColor = $Theme.Line
    $b.FlatAppearance.MouseOverBackColor = $Theme.CardHi
    $b.Location = & $Pt $x $y; $b.Size = & $Sz $w $h; $b.Cursor = 'Hand'; $b.UseVisualStyleBackColor = $false
    # Round 13: disabled flat buttons draw near-black by default; repaint them muted slate.
    $b.Add_Paint({ param($ctl, $ev)
            if ($ctl.Enabled) { return }
            $g = $ev.Graphics
            $bg = New-Object System.Drawing.SolidBrush($ctl.BackColor); $g.FillRectangle($bg, 1, 1, [math]::Max(0, $ctl.Width - 2), [math]::Max(0, $ctl.Height - 2)); $bg.Dispose()
            [System.Windows.Forms.TextRenderer]::DrawText($g, $ctl.Text, $ctl.Font, $ctl.ClientRectangle, $Theme.DisabledText, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix, SingleLine')
        })
    $b.Add_EnabledChanged({ param($ctl) $ctl.Invalidate() })
    $parent.Controls.Add($b); return $b
}
function New-Label($parent, $x, $y, $w, $h, $font, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.AutoSize = $false; $l.Location = & $Pt $x $y; $l.Size = & $Sz $w $h; $l.Font = $font; $l.ForeColor = $color
    $l.BackColor = [System.Drawing.Color]::Transparent; $l.UseMnemonic = $false
    $parent.Controls.Add($l); return $l
}
function New-DarkForm([string]$title, $w, $h) {
    $f0 = New-Object System.Windows.Forms.Form
    $f0.Text = $title; $f0.AutoScaleMode = 'None'; $f0.ClientSize = & $Sz $w $h; $f0.StartPosition = 'CenterParent'
    $f0.BackColor = $Theme.Bg; $f0.ForeColor = $Theme.Fg; $f0.Font = $Fonts.Ui
    $f0.FormBorderStyle = 'FixedDialog'; $f0.MaximizeBox = $false; $f0.MinimizeBox = $false
    if ($script:LnwIcon) { $f0.Icon = $script:LnwIcon; $f0.ShowIcon = $true } else { $f0.ShowIcon = $false }
    $f0.Add_HandleCreated({ param($win) try { [LnwDwm]::Dark($win.Handle) } catch { } })
    return $f0
}

# PC check: what this PC has and what to fix (GPU, driver, NVIDIA heap, GPU scheduling, RAM,
# page file, disk, overlays). Returns $true when the NVIDIA heap fix ran.
# Round 13: strictly local DLL copy helper (copies DLLs found on this PC, no internet download;
# the verified runtime fetch lives in LnwZaTH-Runtimes.ps1).
function Import-LocalUpscalerDlls([string]$srcDir) {
    $copied = New-Object System.Collections.ArrayList
    if (-not $srcDir -or -not (Test-Path -LiteralPath $srcDir)) { return @() }
    $dlssDir = Join-Path $Root 'bin\dlss'
    $fsrDir = Join-Path $Root 'bin\fsr'
    if (-not (Test-Path -LiteralPath $dlssDir)) { New-Item -ItemType Directory -Path $dlssDir -Force | Out-Null }
    if (-not (Test-Path -LiteralPath $fsrDir)) { New-Item -ItemType Directory -Path $fsrDir -Force | Out-Null }
    $dlssNames = @('nvngx_dlss.dll', 'nvngx_dlssg.dll', 'sl.interposer.dll', 'sl.common.dll', 'sl.dlss.dll', 'sl.dlss_g.dll', 'sl.reflex.dll', 'sl.pcl.dll')
    $files = Get-ChildItem -LiteralPath $srcDir -Filter '*.dll' -File -Recurse -Depth 3 -ErrorAction SilentlyContinue
    foreach ($fi in $files) {
        $lo = $fi.Name.ToLowerInvariant()
        if ($lo -in $dlssNames) {
            Copy-Item -LiteralPath $fi.FullName -Destination (Join-Path $dlssDir $fi.Name) -Force -ErrorAction SilentlyContinue
            if (-not $copied.Contains($fi.Name)) { [void]$copied.Add($fi.Name) }
        } elseif ($lo -like 'amd_fidelityfx_*.dll' -or $lo -like 'ffx_*.dll') {
            Copy-Item -LiteralPath $fi.FullName -Destination (Join-Path $fsrDir $fi.Name) -Force -ErrorAction SilentlyContinue
            if (-not $copied.Contains($fi.Name)) { [void]$copied.Add($fi.Name) }
        }
    }
    return @($copied)
}

function Show-PcCheck($owner, [string]$gameDir) {
    $dlg = New-DarkForm (T 'pc.title') 840 640
    $head = New-Label $dlg 20 14 800 22 $Fonts.Cap $Theme.Muted; $head.Text = T 'pc.heading'
    $list = New-Object System.Windows.Forms.Panel; $list.Location = & $Pt 20 40; $list.Size = & $Sz 800 458; $list.AutoScroll = $true; $list.BackColor = $Theme.Card
    $dlg.Controls.Add($list)
    $foot = New-Label $dlg 20 502 800 40 $Fonts.Small $Theme.Muted
    # Row 1: heap fix / verified runtime download / close. Row 2: HAGS settings / local DLL import.
    $fixBtn = New-FlatButton $dlg '' 20 548 260 34; $fixBtn.Visible = $false; $fixBtn.ForeColor = $Theme.Accent2; $fixBtn.Font = $Fonts.Small
    $dlBtn = New-FlatButton $dlg (T 'pc.download_dlls') 290 548 230 34; $dlBtn.ForeColor = $Theme.Accent2; $dlBtn.Font = $Fonts.Small
    $closeBtn = New-FlatButton $dlg (T 'imp.close') 700 548 120 34; $closeBtn.Font = $Fonts.Small
    $hagsBtn = New-FlatButton $dlg (T 'pc.open_hags') 20 590 220 34; $hagsBtn.ForeColor = $Theme.Fg; $hagsBtn.Font = $Fonts.Small
    $dllBtn = New-FlatButton $dlg (T 'pc.import_dlls') 250 590 230 34; $dllBtn.ForeColor = $Theme.Accent2; $dllBtn.Font = $Fonts.Small
    $closeBtn.Add_Click({ $dlg.Close() })
    $hagsBtn.Add_Click({ try { Start-Process 'ms-settings:display-advancedgraphics' } catch { } })
    $script:pcFixed = $false
    $script:pcBusy = $false
    $fill = {
        $list.Controls.Clear()
        $dlg.Cursor = 'WaitCursor'
        $rows = Get-PcChecks $gpu $Cpu (Find-Exe) $gameDir
        $dlg.Cursor = 'Default'
        $y = 10; $fails = 0; $warns = 0
        foreach ($r in $rows) {
            $mark = switch ($r.State) { 'ok' { [string][char]0x2714 } 'fail' { [string][char]0x2716 } 'warn' { '!' } default { 'i' } }
            $col = switch ($r.State) { 'ok' { $Theme.Ok } 'fail' { $Theme.Bad } 'warn' { $Theme.Warn } default { $Theme.Muted } }
            if ($r.State -eq 'fail') { $fails++ } elseif ($r.State -eq 'warn') { $warns++ }
            $m = New-Object System.Windows.Forms.Label; $m.Text = $mark; $m.ForeColor = $col; $m.Font = $Fonts.Seg; $m.AutoSize = $false; $m.Size = & $Sz 24 28; $m.Location = & $Pt 10 $y
            $t = New-Object System.Windows.Forms.Label; $t.Text = $r.Text; $t.ForeColor = $Theme.Fg; $t.Font = $Fonts.Small; $t.UseMnemonic = $false
            $t.MaximumSize = & $Sz 734 0; $t.AutoSize = $true; $t.Location = & $Pt 38 ($y + 2)
            $list.Controls.Add($m); $list.Controls.Add($t)
            $y += [math]::Max(28, [int]($t.PreferredHeight / $script:UiK) + 10)
        }
        if ($fails -gt 0) {
            $foot.Text = T 'pc.foot_fail' $fails $warns; $foot.ForeColor = $Theme.Bad
        } elseif ($warns -gt 0) {
            $foot.Text = T 'pc.foot_warn' $warns; $foot.ForeColor = $Theme.Warn
        } else {
            $foot.Text = T 'pc.foot_ok'; $foot.ForeColor = $Theme.Ok
        }
        $heapRow = $rows | Where-Object { $_.Text -like '*Shader heap*' } | Select-Object -First 1
        $needHeap = ($null -ne $heapRow -and $heapRow.State -ne 'ok')
        if ($gpu.IsNvidia -and (Find-Exe) -and $needHeap) {
            $want = Get-NvHeapWanted $gpu
            $fixBtn.Text = T 'pc.fix_heap' $want; $fixBtn.Tag = $want; $fixBtn.Visible = $true
        } else {
            $fixBtn.Visible = $false
        }
    }
    $fixBtn.Add_Click({
            $exe = Find-Exe; if (-not $exe) { return }
            $ok = Set-NvShaderHeap $exe ([int]$fixBtn.Tag)
            $script:pcFixed = $script:pcFixed -or $ok
            [void][System.Windows.Forms.MessageBox]::Show($(if ($ok) { T 'pc.heap_done' $fixBtn.Tag } else { T 'pc.heap_failed' $fixBtn.Tag $exe }), 'LnwZaTH', 'OK', $(if ($ok) { 'Information' } else { 'Warning' }))
            & $fill
        })
    $dllBtn.Add_Click({
            $fb = New-Object System.Windows.Forms.FolderBrowserDialog
            $fb.Description = T 'pc.import_pick'
            if ($gameDir -and (Test-Path -LiteralPath $gameDir)) { $fb.SelectedPath = $gameDir }
            if ($fb.ShowDialog($dlg) -ne 'OK') { return }
            $dlg.Cursor = 'WaitCursor'
            $found = Import-LocalUpscalerDlls $fb.SelectedPath
            $dlg.Cursor = 'Default'
            if ($found.Count -gt 0) {
                [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'pc.import_done' $found.Count ($found -join ', ')), 'LnwZaTH', 'OK', 'Information')
                & $fill
            } else {
                [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'pc.import_none'), 'LnwZaTH', 'OK', 'Information')
            }
        })
    # Round 14: fetch missing runtime files for this PC from the pinned official sources (verified SHA-256).
    $dlBtn.Add_Click({
            if ($script:pcBusy) { return }
            $selDl = @(Get-DefaultRuntimeSelection $gpu)
            $chkDl = @(Get-RuntimeQuickStatus -Ids $selDl)
            $needDl = @($chkDl | Where-Object { $_.State -eq 'missing' })
            if ($needDl.Count -eq 0) {
                [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'pc.dl_none'), 'LnwZaTH', 'OK', 'Information')
                return
            }
            $script:pcBusy = $true
            $dlBtn.Enabled = $false; $fixBtn.Enabled = $false; $dllBtn.Enabled = $false; $closeBtn.Enabled = $false
            $dlg.Cursor = 'WaitCursor'
            $foot.ForeColor = $Theme.Fg
            $foot.Text = T 'prep.checking'
            [System.Windows.Forms.Application]::DoEvents()
            $progPc = {
                param($info)
                $t = [string]$info.Title
                switch ([string]$info.Phase) {
                    'start' { $foot.Text = T 'prep.fetching' $t }
                    'download' { $foot.Text = if ([int]$info.Percent -ge 0) { T 'prep.progress' $t ([int]$info.Percent) } else { T 'prep.fetching' $t } }
                    'verify' { $foot.Text = T 'prep.checking' }
                    'extract' { $foot.Text = T 'prep.extracting' $t }
                }
                [System.Windows.Forms.Application]::DoEvents()
            }
            $res = $null
            try { $res = Invoke-RuntimePreflight -Ids $selDl -Cfg $cfg -Manual -OnProgress $progPc } catch { $res = $null } finally {
                $script:pcBusy = $false
                $dlBtn.Enabled = $true; $fixBtn.Enabled = $true; $dllBtn.Enabled = $true; $closeBtn.Enabled = $true
                $dlg.Cursor = 'Default'
            }
            if ($res -and $res.Ok) {
                if ($res.InstalledCount -gt 0) { [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'pc.dl_done' $res.InstalledCount ((@($res.Installed)) -join ', ')), 'LnwZaTH', 'OK', 'Information') }
                else { [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'pc.dl_none'), 'LnwZaTH', 'OK', 'Information') }
            } else {
                $why = @()
                if ($res) {
                    foreach ($fl in @($res.Failed)) { $why += (T 'prep.failed' $fl.Title $fl.Message) }
                    if (@($res.Missing).Count -gt 0) { $why += (T 'prep.still_missing' ((@($res.Missing)) -join ', ')) }
                } else {
                    $why += (T 'prep.err_other' '')
                }
                [void][System.Windows.Forms.MessageBox]::Show($dlg, ($why -join "`r`n"), 'LnwZaTH', 'OK', 'Warning')
            }
            & $fill
        })
    $dlg.Add_Shown({ & $fill })
    Set-FitToScreen $dlg
    [void]$dlg.ShowDialog($owner)
    return $script:pcFixed
}

# "Import game" window: pick an existing game folder, see the checklist, and use the folder only
# when every required check passes. Returns the chosen folder, or $null.
function Show-ImportGame($owner, [string]$current) {
    $dlg = New-DarkForm (T 'imp.title') 760 520
    $head = New-Label $dlg 20 14 720 22 $Fonts.Cap $Theme.Muted; $head.Text = T 'imp.heading'
    $lab = New-Label $dlg 20 50 80 22 $Fonts.Ui $Theme.Fg; $lab.Text = T 'imp.folder_label'
    $path = New-Object System.Windows.Forms.TextBox; $path.ReadOnly = $true; $path.Location = & $Pt 100 46; $path.Size = & $Sz 450 26
    $path.BackColor = $Theme.Field; $path.ForeColor = $Theme.Fg; $path.BorderStyle = 'FixedSingle'; $path.Text = $current; $dlg.Controls.Add($path)
    $pick = New-FlatButton $dlg (T 'imp.pick') 560 45 180 28
    $list = New-Object System.Windows.Forms.ListView
    $list.View = 'Details'; $list.HeaderStyle = 'None'; $list.FullRowSelect = $true; $list.MultiSelect = $false
    $list.Location = & $Pt 20 86; $list.Size = & $Sz 720 330; $list.BackColor = $Theme.Card; $list.ForeColor = $Theme.Fg; $list.BorderStyle = 'FixedSingle'
    [void]$list.Columns.Add('', [int](40 * $script:UiK))
    [void]$list.Columns.Add('', [int](660 * $script:UiK))
    $dlg.Controls.Add($list)
    $summary = New-Label $dlg 20 424 720 40 $Fonts.Small $Theme.Muted
    $use = New-FlatButton $dlg (T 'imp.use') 470 470 170 32; $use.Enabled = $false
    $use.BackColor = $Theme.Accent; $use.FlatAppearance.BorderColor = $Theme.Accent
    $close = New-FlatButton $dlg (T 'imp.close') 650 470 90 32
    $script:importResult = $null
    $runCheck = {
        $list.Items.Clear()
        if (-not $path.Text) { $summary.Text = T 'imp.none'; $summary.ForeColor = $Theme.Muted; $use.Enabled = $false; return }
        $dlg.Cursor = 'WaitCursor'
        $rows = Test-ImportGame $path.Text
        $dlg.Cursor = 'Default'
        foreach ($r in $rows) {
            $mark = switch ($r.State) { 'pass' { [string][char]0x2714 } 'fail' { [string][char]0x2716 } 'warn' { [string][char]0x26A0 } default { [string][char]0x2022 } }
            $it = New-Object System.Windows.Forms.ListViewItem($mark)
            $req = if ($r.Required) { T 'imp.required' } else { '' }
            [void]$it.SubItems.Add($r.Text + $req)
            $it.ForeColor = switch ($r.State) { 'pass' { $Theme.Ok } 'fail' { $Theme.Bad } 'warn' { $Theme.Warn } default { $Theme.Fg } }
            [void]$list.Items.Add($it)
        }
        $ok = Test-ImportPassed $rows
        $use.Enabled = $ok
        if ($ok) { $summary.Text = T 'imp.all_ok'; $summary.ForeColor = $Theme.Ok }
        else { $summary.Text = T 'imp.some_fail' ([string][char]0x2716); $summary.ForeColor = $Theme.Bad }
    }
    $pick.Add_Click({
            $fb = New-Object System.Windows.Forms.FolderBrowserDialog
            $fb.Description = T 'folder.desc' $GameExeName; $fb.ShowNewFolderButton = $false
            if ($path.Text -and (Test-Path -LiteralPath $path.Text)) { $fb.SelectedPath = $path.Text }
            if ($fb.ShowDialog($dlg) -eq [System.Windows.Forms.DialogResult]::OK) { $path.Text = $fb.SelectedPath.TrimEnd('\'); & $runCheck }
        })
    $use.Add_Click({
            # Check again right before saving: the folder may have changed since the last check.
            if (Test-ImportPassed (Test-ImportGame $path.Text)) { $script:importResult = $path.Text; $dlg.DialogResult = 'OK'; $dlg.Close() }
            else { & $runCheck }
        })
    $close.Add_Click({ $script:importResult = $null; $dlg.Close() })
    # No folder yet: open the folder picker right away (one click less for a first start).
    $dlg.Add_Shown({ if (-not $path.Text) { $pick.PerformClick() } })
    & $runCheck
    Set-FitToScreen $dlg
    [void]$dlg.ShowDialog($owner)
    return $script:importResult
}

# ================================================================ experience (round 7)
# The main screen offers ONE choice: smooth / balanced / quality. Everything else (preset,
# resolution, upscaler, frame generation, FPS cap, CPU assist, performance mode, threads,
# memory, pacing) is derived here from that choice and the detected PC. 'custom' means the
# user changed something under Advanced; then the saved values are used as they are.
$Experiences = @('smooth', 'balanced', 'quality', 'ps5_fidelity30')

function Get-RecommendedExperience($gpu, $guard) {
    if ($guard -and $guard.Level -ne 'ok') { return 'smooth' }
    if ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 11) { return 'smooth' }
    return 'balanced'
}

function Get-ExperienceValues([string]$exp, $gpu, $guard, $current) {
    $v = [ordered]@{}
    $weak = [bool]($guard -and $guard.Preset -eq 'lowend')
    $hz = if ($gpu.RefreshHz -gt 0) { [int]$gpu.RefreshHz } else { 60 }
    $screenH = if ($gpu.ScreenH -gt 0) { [int]$gpu.ScreenH } else { 1080 }
    $step = switch ($exp) { 'smooth' { 'performance' } 'quality' { 'quality' } 'ps5_fidelity30' { 'balanced' } default { 'balanced' } }
    # Preset: the card's own family (RTX 4070 12 GB / AMD 16 GB), 8 GB, or low-end.
    if ($weak) { $v.preset = 'lowend' }
    elseif ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 11) { $v.preset = 'lowvram-8gb' }
    elseif ($gpu.IsAmd) { $v.preset = $(if ($exp -eq 'ps5_fidelity30') { 'amd16-quality' } else { "amd16-$step" }) }
    else { $v.preset = "rtx4070-12-$step" }
    # Output size: the screen's own, up to 1440p; 4K only for Best looking on a 4K screen with 16 GB.
    $res = if ($screenH -ge 1440) { '1440p' } else { '1080p' }
    if ($exp -eq 'quality' -and $screenH -ge 2160 -and $gpu.VramGB -ge 16) { $res = '4k' }
    if ($weak -or $v.preset -eq 'lowvram-8gb') { $res = '1080p' }
    $v.resolution = $res
    # Frame rate: frame generation over a real cap (the plan picks the cap and the generator).
    # ps5_fidelity30 (29 Dec 2026 update): FPS limit UNLOCKED (max_fps=unlimited -> title frame_rate 240),
    # DLSS Frame Gen 2x (DLSS FG; 3x-6x stay selectable in Pro Mode / F10 with a latency warning),
    # Reflex Boost for low latency; no launcher FPS cap (frame_pacing_owner=auto -> no LARP_FRAME_RATE).
    $v.fps_mode = 'framegen'; $v.frame_generation = 'auto'; $v.fg_engine = 'auto'
    $v.max_fps = switch ($exp) {
        'smooth' { if ($hz -ge 110) { '120' } else { '60' } }
        'quality' { '60' }
        'ps5_fidelity30' { 'unlimited' }
        default { if ($hz -ge 85) { '90' } else { '60' } }
    }
    if ($exp -eq 'ps5_fidelity30') { $v.frame_generation = '2x'; $v.fg_engine = 'dlss' }
    if ($weak) { $v.max_fps = '30'; $v.frame_generation = 'off'; $v.fg_engine = 'auto' }
    # Settings mode: CPU work down for Smoothest, the game's own for Balanced (auto from the last
    # session), spare GPU time into picture for Best looking on 16 GB cards, high/ultra GPU settings
    # for the PS5-class fidelity card.
    $v.perf_mode = switch ($exp) { 'smooth' { 'cpu-saver' } 'quality' { if ($gpu.VramGB -ge 16) { 'gpu-max' } else { 'balanced' } } 'ps5_fidelity30' { 'ps5-fidelity' } default { 'auto' } }
    if ($weak) { $v.perf_mode = 'cpu-saver' }
    # CPU-limited (few threads, supported GPU): CPU assist on; at start it applies the CPU-side
    # cuts (crowd/traffic density, ...) and keeps the GPU picture.
    $v.cpu_assist = if ($exp -eq 'ps5_fidelity30') { 'on' } elseif ($guard -and $guard.CpuLimited) { 'on' } else { 'auto' }
    # Round 14: Reflex Boost holds the card at its highest clock (steadiest frame times) on NVIDIA;
    # tear-free borderless below 100 Hz; present queue on NVIDIA (its engine default, stated explicitly).
    $v.even_pacing = '1'; $v.antilag2 = $(if ($gpu.IsAmd) { '1' } else { '0' }); $v.reflex = $(if ($gpu.IsNvidia) { 'boost' } else { 'on' })
    $v.audio_mmcss = '0'; $v.no_tearing = $(if ($hz -gt 0 -and $hz -lt 100) { '1' } else { '0' })
    # PS5 fidelity: no launcher FPS cap; Reflex (on/boost) and tearing allowed give the lowest latency
    # with frame generation (no VSync overlap). Other cards keep the tear-free 1 rule under 100 Hz.
    $v.fps_cap = '0'; $v.frame_pacing_owner = 'auto'
    if ($exp -eq 'ps5_fidelity30') { $v.no_tearing = '0' }
    $v.display_mode = 'borderless'; $v.lift_30fps = '0'
    $v.clear_cache_on_change = '1'; $v.set_gpu_preference = '1'
    # Threads and memory: the engine's and the launcher's measured defaults.
    $v.compile_workers = 'auto'; $v.play_workers = 'auto'; $v.cpu_cores = 'auto'; $v.cpu_priority = 'normal'
    $v.dstorage_workers = 'auto'; $v.fast_first_compile = '0'; $v.present_queue = $(if ($gpu.IsNvidia) { '1' } else { '0' }); $v.card_times = '0'
    $v.stream_budget = ''; $v.kept_mips_mb = '256'; $v.ownerless_views = '1048576'
    # PS5 fidelity card: default writes only the tested picture-page keys; the engine's "Untested"
    # keys are opt-in (ps5_fidelity_untested=on). Other cards leave the flag off.
    $v.ps5_fidelity_untested = 'off'
    # DLSS 4.5 Super Resolution model preset: NVIDIA's Recommended map asks K for Quality/Balanced/DLAA,
    # M for Performance and L for Ultra Performance. The PS5 card runs DLSS Quality -> K.
    $v.dlss_preset = if ($exp -eq 'ps5_fidelity30') { 'K' } else { 'auto' }
    # MFG Unlocker (DLSS 3x-6x on RTX 40): auto = enable when the plan asks DLSS multi-frame.
    $v.mfg_unlocker = 'auto'
    # Round 14: verified fetch of missing runtime files before play; reverb DSP bypassed on CPU-bound runs.
    $v.auto_runtimes = '1'; $v.dsp_reverb = 'auto'
    # Performance log: light, silently (the analyzer and Auto mode read it).
    $v.perf_log = if ($current -and $current['perf_log'] -eq 'detailed') { 'detailed' } else { 'light' }
    $v.experience = $exp
    return $v
}

function Set-Experience($cfg, [string]$exp, $gpu, $guard) {
    if ($exp -notin $Experiences) { return }
    $vals = Get-ExperienceValues $exp $gpu $guard $cfg
    foreach ($k in $vals.Keys) { $cfg[$k] = $vals[$k] }
    $cfg['experience'] = $exp
}

# What an experience will run on this PC, in one line: "1440p  ·  DLSS Quality  ·  40 FPS x 2".
function Get-ExperienceSummary([string]$exp, $cfg, $gpu, $guard, $cpu) {
    $c = @{}; foreach ($k in $cfg.Keys) { $c[$k] = $cfg[$k] }
    if ($exp -in $Experiences) { $vals = Get-ExperienceValues $exp $gpu $guard $cfg; foreach ($k in $vals.Keys) { $c[$k] = $vals[$k] } }
    $rk = (Resolve-Preset $c['preset'] $gpu $guard).Key
    $p = $Presets[$rk]
    $ups = Get-Upscaler $p $gpu
    $plan = Get-FpsPlan $c['max_fps'] $c['fps_mode'] $c['frame_generation'] $c['fg_engine'] $rk ([string]$c['mfg_unlocker'] -ne 'off')
    $as = Get-CpuAssist $c $cpu $gpu
    $ap = Get-AssistPlan $as $c['max_fps'] $c['fps_mode'] $c['frame_generation'] $c['fg_engine'] $rk
    if ($ap) { $plan = $ap }
    $upsName = if ($ups -eq 'dlss') { 'DLSS' } else { 'FSR' }
    # Picture quality in plain words: FSR "Performance" is the lightest picture, "Quality" the sharpest.
    # Picture level 0..3: the upscaler mode, plus the console profile on NVIDIA (the balanced and
    # quality presets both use DLSS Quality; quality runs the Series X profile with more detail).
    # Round 10: the step spare GPU time adds (Get-EffectiveScale), never below the preset's.
    $effScale = Get-EffectiveScale $p $c $gpu $cpu
    $lvl = switch ([string]$effScale) { 'native' { 5 } 'ultra quality' { 4 } 'quality' { 2 } 'balanced' { 1 } default { 0 } }
    if ($lvl -eq 2 -and $p.Profile -eq 'series-x') { $lvl = 3 }
    if ($lvl -eq 4) { $lvl = 3 }
    $qualityWord = switch ($lvl) { 5 { T 'exp.q_native' } 3 { T 'exp.q_sharp' } 2 { T 'exp.q_high' } 1 { T 'exp.q_good' } default { T 'exp.q_light' } }
    $upsText = "$upsName " + [string]$effScale
    $upsRank = $lvl
    $unlSum = ([string]$c['max_fps'] -eq 'unlimited')
    $total = if ($unlSum) { 0 } else { [int]$plan.FrameRate * [math]::Max(1, [int]$plan.Multiplier) }
    # Round 9: with the steady frame lock (even pacing) the card says the rate is held, not a peak.
    $fps = if ($unlSum) { T 'play.unlimited' } elseif ($c['even_pacing'] -eq '1') { T 'exp.fps_steady' $total } elseif ($plan.Multiplier -gt 1) { T 'exp.fps_upto' $total } else { T 'exp.fps' $plan.FrameRate }
    $fgText = if ($plan.Multiplier -gt 1) { T 'exp.fg_on' ([string]$plan.Multiplier) } else { T 'exp.fg_off' }
    $res = if ($c['resolution'] -eq '4k') { '4K' } else { $c['resolution'] }
    $dot = [string][char]0x00B7
    $line1 = "$fps  $dot  $fgText"; if ($as.Active) { $line1 = "$line1  $dot  " + (T 'exp.cpu_assist') }
    $line2 = if ($qualityWord) { "$res  $dot  $qualityWord" } else { "$res  $dot  $upsText" }
    if ($exp -eq 'ps5_fidelity30') { $line2 = "$res  $dot  $upsText  $dot  $qualityWord" }
    return @{ Line1 = $line1; Line2 = $line2; Preset = $rk; Plan = $plan; TotalFps = $total; UpsRank = $upsRank; ResH = $(if ($res -eq '4K') { 2160 } else { [int]($res -replace '\D', '') }) }
}

# The cards to show: experiences whose effective settings are identical on this PC become one
# card (Tag = its members, Exp = the one it applies). Returns groups in display order, each
# @{ Exps = @(); Exp; Title; Desc; Rec; Locked; Reason }. Titles come from the real results:
# the fastest card is "Smoothest", the sharpest picture "Best looking".
function Get-ExperienceGroups($cfg, $gpu, $guard, $cpu) {
    $rec = Get-RecommendedExperience $gpu $guard
    $groups = New-Object System.Collections.ArrayList
    foreach ($x in $Experiences) {
        $sm = Get-ExperienceSummary $x $cfg $gpu $guard $cpu
        # Merge on what the card shows: hidden preset / perf_mode differences alone do not
        # make a different choice for the player.
        $same = @($groups | Where-Object { $_.Vis -eq ('{0}|{1}' -f $sm.Line1, $sm.Line2) }) | Select-Object -First 1
        if ($same) { $same.Exps = @($same.Exps) + $x; continue }
        [void]$groups.Add(@{ Exps = @($x); Vis = ('{0}|{1}' -f $sm.Line1, $sm.Line2); Sum = $sm; Title = ('exp.' + $x); Desc = ('exp.' + $x + '_desc') })
    }
    $locked = [bool]($guard -and $guard.Preset -eq 'lowend')
    if ($groups.Count -eq 1) {
        $g0 = $groups[0]; $g0.Title = 'exp.for_pc'; $g0.Desc = 'exp.for_pc_desc'; $g0.Locked = $locked
        if ($locked) { $g0.Reason = if ($guard.Level -eq 'unsupported') { 'exp.locked_unsupported' } else { 'exp.locked_weak' } }
        elseif ($gpu.VramGB -gt 0 -and $gpu.VramGB -lt 11) { $g0.Reason = 'exp.same_8gb' }
        else { $g0.Reason = 'exp.same_all' }
    } elseif ($groups.Count -gt 1) {
        # Fastest = most FPS; sharpest = quality level, then output size. A merged card takes the
        # name of what it is, a single card keeps its own name.
        $fast = @($groups | Sort-Object @{ e = { $_.Sum.TotalFps }; Descending = $true }, @{ e = { $_.Sum.UpsRank } })[0]
        $sharp = @($groups | Sort-Object @{ e = { $_.Sum.UpsRank }; Descending = $true }, @{ e = { $_.Sum.ResH }; Descending = $true }, @{ e = { -$_.Sum.TotalFps }; Descending = $true })[0]
        $fpsDiffer = (@($groups | ForEach-Object { $_.Sum.TotalFps } | Select-Object -Unique).Count -gt 1)
        $picDiffer = (@($groups | ForEach-Object { '{0}|{1}' -f $_.Sum.UpsRank, $_.Sum.ResH } | Select-Object -Unique).Count -gt 1)
        foreach ($gr in $groups) {
            if (@($gr.Exps).Count -lt 2) { continue }
            if ($fpsDiffer -and $gr.Sum.TotalFps -eq $fast.Sum.TotalFps) { $gr.Title = 'exp.smooth'; $gr.Desc = 'exp.smooth_desc' }
            elseif ($picDiffer -and $gr.Sum.UpsRank -eq $sharp.Sum.UpsRank -and $gr.Sum.ResH -eq $sharp.Sum.ResH) { $gr.Title = 'exp.quality'; $gr.Desc = 'exp.quality_desc' }
            elseif ($fpsDiffer) { $gr.Title = 'exp.quality'; $gr.Desc = 'exp.quality_desc' }
            else { $gr.Title = 'exp.balanced'; $gr.Desc = 'exp.balanced_desc' }
        }
    }
    foreach ($gr in $groups) {
        $gr.Rec = ($rec -in $gr.Exps)
        $gr.Exp = if ($gr.Rec) { $rec } elseif ('balanced' -in $gr.Exps) { 'balanced' } else { $gr.Exps[0] }
    }
    return , @($groups)
}

# Advanced window: the round-6 launcher, kept whole behind one button. Its first tab is the manual
# tuning; changing it switches the main screen's experience to 'custom'.


# Round 8: "what it helps" note after a label, e.g. "Resolution   (Image size)"; empty when no note.
function Get-HelpNote([string]$key) {
    $k = 'help.' + $key
    foreach ($l in @((Get-LnwLanguage), 'en')) { if ($script:LnwStrings[$l].ContainsKey($k)) { return '(' + $script:LnwStrings[$l][$k] + ')' } }
    return ''
}
# Binds a control's label to a string key plus its "what it helps" note (kept on language change).
function Set-TH($ctrl, [string]$key) {
    [void]$script:LnwBindings.Add(@{ C = $ctrl; P = 'Text'; K = $key; A = @(); Help = $key })
    $ctrl.Text = Add-HelpNote (T $key) $key
    return $ctrl
}
function Add-HelpNote([string]$text, [string]$key) {
    $n = Get-HelpNote $key
    if ($n) { return ($text + '  ' + $n) } else { return $text }
}

# ================================================================ round 8: GPU vendor choice and "what it helps" notes
# The vendor whose settings the launcher and the settings editors show: nvidia | amd | common.
# Saved as gpu_vendor in LnwZaTH.ini; asked once, the first time the launcher opens.
function Get-DetectedVendor($gpu) {
    if ($gpu.IsNvidia) { return 'nvidia' }
    if ($gpu.IsAmd) { return 'amd' }
    return 'common'
}
function Get-SettingsVendor($cfg, $gpu) {
    if ($cfg['gpu_vendor'] -in 'nvidia', 'amd', 'common') { return [string]$cfg['gpu_vendor'] }
    return Get-DetectedVendor $gpu
}
# settings.ini keys that only one vendor's cards use.
$VendorOnlyKeys = @{ reflex = 'nvidia'; nvapi_cvv = 'nvidia'; antilag2 = 'amd' }
function Test-KeyForVendor([string]$key, [string]$vendor) {
    if (-not $VendorOnlyKeys.ContainsKey($key)) { return $true }
    return ($VendorOnlyKeys[$key] -eq $vendor)
}
# settings.ini keys the engine writes into the game's settings block but for which no reader was
# found in the game's code (engine settings.rs: "no reader of it was found"): hidden from the editors.
$DeadSettingsKeys = @('desired_fps', 'graphics_quality_preset', 'texture_quality', 'sharpen_intensity')

function Show-VendorPick($owner, $cfg, $gpu) {
    Initialize-LnwUi
    $detected = Get-DetectedVendor $gpu
    $current = Get-SettingsVendor $cfg $gpu
    $dlg = New-DarkForm ('LnwZaTH - ' + (T 'vendor.title')) 560 350
    if ($owner) { $dlg.StartPosition = 'CenterParent' }
    $h = New-Label $dlg 28 22 504 34 $Fonts.CardTitle $Theme.Fg; [void](Set-T $h 'Text' 'vendor.question')
    $sub = New-Label $dlg 28 58 504 52 $Fonts.Small $Theme.Muted
    $sub.Text = if ($detected -eq 'common') { T 'vendor.detected_other' $gpu.Name } else { T 'vendor.detected' $gpu.Name }
    $script:vendorChoice = $current
    $btns = @{}
    $opts = @(@('nvidia', 'vendor.nvidia', 28), @('amd', 'vendor.amd', 200), @('common', 'vendor.common', 372))
    foreach ($o in $opts) {
        $b = New-FlatButton $dlg (T $o[1]) $o[2] 118 160 64; $b.Font = $Fonts.Seg; $b.Tag = $o[0]
        $b.Add_Click({ param($ctl) $script:vendorChoice = [string]$ctl.Tag; foreach ($x in $btns.Values) { $sel = ([string]$x.Tag -eq $script:vendorChoice); $x.BackColor = if ($sel) { $Theme.Sel } else { $Theme.Field }; $x.FlatAppearance.BorderColor = if ($sel) { $Theme.Accent } else { $Theme.Line } } })
        $btns[$o[0]] = $b
    }
    foreach ($x in $btns.Values) { $sel = ([string]$x.Tag -eq $current); $x.BackColor = if ($sel) { $Theme.Sel } else { $Theme.Field }; $x.FlatAppearance.BorderColor = if ($sel) { $Theme.Accent } else { $Theme.Line } }
    $note = New-Label $dlg 28 194 504 74 $Fonts.Small $Theme.Muted; [void](Set-T $note 'Text' 'vendor.note')
    $ok = New-FlatButton $dlg (T 'vendor.ok') 372 284 160 40; $ok.Font = $Fonts.Seg; $ok.BackColor = $Theme.Accent; $ok.FlatAppearance.BorderColor = $Theme.Accent
    $ok.Add_Click({ param($ctl) $ctl.FindForm().DialogResult = 'OK'; $ctl.FindForm().Close() })
    $dlg.AcceptButton = $ok
    [void]$dlg.ShowDialog($owner)
    $dlg.Dispose()
    return [string]$script:vendorChoice
}

function Show-Advanced($cfg, $gpu, $owner) {
    Initialize-LnwUi
    $savedBindings = $script:LnwBindings
    $script:LnwBindings = New-Object System.Collections.ArrayList
    $expBefore = @{}; foreach ($k in (Get-ExperienceValues 'balanced' $gpu $null $cfg).Keys) { $expBefore[$k] = [string]$cfg[$k] }
    $expBefore['game_dir'] = '-'

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'LnwZaTH - ' + (T 'main.advanced'); $form.AutoScaleMode = 'None'; $form.ClientSize = & $Sz 960 834; $form.StartPosition = 'CenterParent'
    $form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false; $form.BackColor = $Theme.Bg; $form.ForeColor = $Theme.Fg; $form.Font = $Fonts.Ui
    if ($script:LnwIcon) { $form.Icon = $script:LnwIcon; $form.ShowIcon = $true }
    $form.Add_HandleCreated({ try { [LnwDwm]::Dark($form.Handle) } catch { } })

    # ---------------- header (ember: warm dark panel, orange base line)
    $header = New-Object System.Windows.Forms.Panel
    $header.Location = & $Pt 0 0; $header.Size = & $Sz 960 112
    $header.Add_Paint({
        param($s, $e)
        $r = $s.ClientRectangle
        $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, [System.Drawing.Color]::FromArgb(30, 20, 15), [System.Drawing.Color]::FromArgb(12, 11, 10), 0.0)
        $e.Graphics.FillRectangle($br, $r); $br.Dispose()
        $bar = New-Object System.Drawing.SolidBrush($Theme.Accent)
        $e.Graphics.FillRectangle($bar, 0, $s.Height - [int](2 * $script:UiK), $s.Width, [int](2 * $script:UiK)); $bar.Dispose()
    })
    $form.Controls.Add($header)
    $logo = New-Object System.Windows.Forms.Label
    $logo.Text = 'LnwZaTH'; $logo.Font = $Fonts.Logo; $logo.ForeColor = $Theme.Fg; $logo.BackColor = [System.Drawing.Color]::Transparent
    $logo.AutoSize = $true; $logo.Location = & $Pt 22 14; $header.Controls.Add($logo)
    $tag = New-Object System.Windows.Forms.Label
    $tag.Text = T 'hdr.tag'; $tag.Font = $Fonts.Tag; $tag.ForeColor = $Theme.Accent2; $tag.BackColor = [System.Drawing.Color]::Transparent
    $tag.AutoSize = $true; $tag.Location = & $Pt 28 72; $header.Controls.Add($tag)

    $badge = New-Object System.Windows.Forms.Label
    $vram = if ($gpu.VramGB) { "$($gpu.VramGB) GB" } else { '? GB' }
    $hz = if ($gpu.RefreshHz) { "  |  $($gpu.RefreshHz) Hz" } else { '' }
    $ram = if ($Cpu.RamGB) { "  |  $($Cpu.RamGB) GB RAM" } else { '' }
    $badge.Text = "$($gpu.Name)  |  $vram$hz`r`n$($Cpu.Name)`r`n" + (T 'hdr.cores_threads' $Cpu.Cores $Cpu.Threads) + "$ram  |  " + (T 'hdr.driver' $gpu.Driver)
    $badge.Font = $Fonts.Small; $badge.ForeColor = $Theme.Fg; $badge.BackColor = $Theme.Card
    $badge.TextAlign = 'MiddleCenter'; $badge.Location = & $Pt 528 26; $badge.Size = & $Sz 410 66
    # Badge: normal for a supported NVIDIA / AMD card, amber for a weak, unknown or unsupported one.
    $script:guard = Get-HardwareGuard $gpu $Cpu
    if ($gpu.Tier -eq 'supported') { $badge.ForeColor = $Theme.Fg } else { $badge.ForeColor = $Theme.Warn }
    $header.Controls.Add($badge)

    # ---------------- helpers
    function New-Card([string]$title, $x, $y, $w, $h) {
        $card = New-Object System.Windows.Forms.Panel
        $card.Location = & $Pt $x $y; $card.Size = & $Sz $w $h; $card.BackColor = $Theme.Card
        $card.Add_Paint({ param($s, $e)
                $pen = New-Object System.Drawing.Pen($Theme.Line); $e.Graphics.DrawRectangle($pen, 0, 0, $s.Width - 1, $s.Height - 1); $pen.Dispose() })
        $t = New-Object System.Windows.Forms.Label
        $t.Text = T $title; $t.Tag = $title; [void](Set-T $t 'Text' $title); $t.Font = $Fonts.Cap; $t.ForeColor = $Theme.Muted; $t.AutoSize = $true; $t.Location = & $Pt 16 12
        $card.Controls.Add($t); $cardHost.Controls.Add($card)
        return $card
    }
    function New-Combo($parent, $x, $y, $w, $items, $index) {
        $cb = New-Object System.Windows.Forms.ComboBox
        $cb.DropDownStyle = 'DropDownList'; $cb.FlatStyle = 'Flat'; $cb.BackColor = $Theme.Field; $cb.ForeColor = $Theme.Fg
        $cb.Location = & $Pt $x $y; $cb.Size = & $Sz $w 28
        foreach ($i in $items) { [void]$cb.Items.Add($i) }
        $cb.SelectedIndex = [math]::Max(0, $index); $parent.Controls.Add($cb); return $cb
    }
    function New-Caption($parent, $text, $x, $y) {
        $l = New-Object System.Windows.Forms.Label; $l.Text = $text; $l.ForeColor = $Theme.Muted; $l.Font = $Fonts.Small
        $l.AutoSize = $true; $l.Location = & $Pt $x $y; $parent.Controls.Add($l)
        return $l
    }
    function New-Segments($parent, $x, $y, $w, $h, $labels) {
        $btns = @(); $bw = [math]::Floor(($w - ($labels.Count - 1) * 6) / $labels.Count)
        for ($i = 0; $i -lt $labels.Count; $i++) {
            $b = New-Object System.Windows.Forms.Button
            $b.Text = $labels[$i]; $b.Font = $Fonts.Seg; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderColor = $Theme.Line
            $b.BackColor = $Theme.Field; $b.ForeColor = $Theme.Fg; $b.Location = & $Pt ($x + $i * ($bw + 6)) $y; $b.Size = & $Sz $bw $h
            $b.Tag = $i; $b.Cursor = 'Hand'; $parent.Controls.Add($b); $btns += $b
        }
        return , $btns
    }
    function Set-Segment($btns, [int]$index) {
        foreach ($b in $btns) {
            $on = ($b.Tag -eq $index)
            $b.BackColor = if ($on) { $Theme.Accent } else { $Theme.Field }
            $b.ForeColor = if ($on) { $Theme.AccentFg } else { $Theme.Fg }
            $b.FlatAppearance.BorderColor = if ($on) { $Theme.Accent } else { $Theme.Line }
        }
    }
    function New-Toggle($parent, $text, $x, $y, [bool]$on) {
        $cb = New-Object System.Windows.Forms.CheckBox
        $cb.Text = $text; $cb.Checked = $on; $cb.ForeColor = $Theme.Fg; $cb.FlatStyle = 'Flat'; $cb.AutoSize = $true
        $cb.Location = & $Pt $x $y; $parent.Controls.Add($cb)
        # Round 12b: a disabled flat checkbox draws its text in near-black; paint it muted slate instead.
        $cb.Add_Paint({ param($ctl, $ev)
                if ($ctl.Enabled) { return }
                $g = $ev.Graphics
                $bg = New-Object System.Drawing.SolidBrush($ctl.Parent.BackColor)
                $boxW = [int](18 * $script:UiK)
                $g.FillRectangle($bg, $boxW, 0, [math]::Max(0, $ctl.Width - $boxW), $ctl.Height); $bg.Dispose()
                $flags = [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, NoPrefix, SingleLine, NoPadding'
                [System.Windows.Forms.TextRenderer]::DrawText($g, $ctl.Text, $ctl.Font, (New-Object System.Drawing.Rectangle($boxW, 0, [math]::Max(0, $ctl.Width - $boxW), $ctl.Height)), $Theme.DisabledText, $flags)
            })
        $cb.Add_EnabledChanged({ param($ctl) $ctl.Invalidate() })
        # AutoSize leaves no slack after the last glyph; keep a few px so a trailing ")" is never cut off.
        $cb.Add_TextChanged({ param($ctl) $want = $ctl.PreferredSize.Width + [int](6 * $script:UiK); if ($ctl.Width -lt $want) { $ctl.AutoSize = $false; $ctl.Width = $want } })
        return $cb
    }

    # ---------------- pages (tabs) under the header
    function New-Page { $pg = New-Object System.Windows.Forms.Panel; $pg.Location = & $Pt 0 154; $pg.Size = & $Sz 960 614; $pg.BackColor = $Theme.Bg; $form.Controls.Add($pg); return $pg }
    $pageMain = New-Page; $pageGame = New-Page; $pageAdv = New-Page; $pageCpu = New-Page
    $navBtns = New-Segments $form 24 120 600 28 @((T 'tab.manual'), (T 'tab.game'), (T 'tab.advanced'), (T 'tab.cpu'))
    for ($i = 0; $i -lt 4; $i++) { [void]$script:LnwBindings.Add(@{ C = $navBtns[$i]; P = 'Text'; K = @('tab.manual', 'tab.game', 'tab.advanced', 'tab.cpu')[$i] }) }
    foreach ($b in $navBtns) { $b.Font = $Fonts.Small }
    # Round 8: graphics card brand (NVIDIA / AMD / other); changeable here, saves gpu_vendor.
    $vendorBtn = New-FlatButton $form '' 690 120 246 28; $vendorBtn.Font = $Fonts.Small
    $showVendorBtn = { $vendorBtn.Text = (T 'vendor.change') + ':  ' + (T ('vendor.short_' + $script:settingsVendor)) + '   ' + [char]0x25BE }
    $vendorBtn.Add_Click({
            $pick = Show-VendorPick $form $cfg $gpu
            if ($pick -in 'nvidia', 'amd', 'common' -and $pick -ne $script:settingsVendor) {
                $script:settingsVendor = $pick; $cfg['gpu_vendor'] = $pick; try { Save-Ini $cfg } catch { }
                & $showVendorBtn; & $applyVendor
                foreach ($ed in @($edGame, $edAdv)) { if ($ed.Loaded) { Import-Editor $ed } }
            }
        })
    $cardHost = $pageMain
    $script:settingsVendor = Get-SettingsVendor $cfg $gpu
    & $showVendorBtn

    # ---------------- card: game folder (left top)
    $cGame = New-Card 'card.game_folder' 24 2 420 150
    $folder = New-Object System.Windows.Forms.TextBox
    $folder.Location = & $Pt 16 40; $folder.Size = & $Sz 290 28; $folder.ReadOnly = $true
    $folder.BackColor = $Theme.Field; $folder.ForeColor = $Theme.Fg; $folder.BorderStyle = 'FixedSingle'; $folder.Text = $cfg['game_dir']
    $cGame.Controls.Add($folder)
    $browse = New-Object System.Windows.Forms.Button
    [void](Set-T $browse 'Text' 'btn.browse'); $browse.FlatStyle = 'Flat'; $browse.BackColor = $Theme.Field; $browse.ForeColor = $Theme.Fg
    $browse.FlatAppearance.BorderColor = $Theme.Line; $browse.Location = & $Pt 314 39; $browse.Size = & $Sz 90 28; $browse.Cursor = 'Hand'
    $cGame.Controls.Add($browse)
    $gameStatus = New-Object System.Windows.Forms.Label
    $gameStatus.AutoSize = $true; $gameStatus.Location = & $Pt 16 76; $cGame.Controls.Add($gameStatus)
    $openLink = New-Object System.Windows.Forms.LinkLabel
    [void](Set-T $openLink 'Text' 'link.open_folder'); $openLink.LinkColor = $Theme.Accent2; $openLink.ActiveLinkColor = $Theme.Accent; $openLink.AutoSize = $true
    $openLink.Location = & $Pt 16 108; $cGame.Controls.Add($openLink)
    $fsrLabel = New-Object System.Windows.Forms.Label
    $fsrLabel.AutoSize = $false; $fsrLabel.AutoEllipsis = $true; $fsrLabel.Location = & $Pt 112 102; $fsrLabel.Size = & $Sz 144 36; $fsrLabel.Font = $Fonts.Tiny; $cGame.Controls.Add($fsrLabel)
    $importBtn = Set-T (New-FlatButton $cGame '' 262 102 142 30) 'Text' 'btn.import'

    # ---------------- card: performance target (right top)
    $cFps = New-Card 'card.max_fps' 456 2 420 150
    $fpsLabels = @('30', '60', '90', '120', '144', [string][char]0x221E)
    $fpsBtns = New-Segments $cFps 16 36 388 36 $fpsLabels
    $modeBtns = New-Segments $cFps 16 80 388 28 @((T 'mode.framegen'), (T 'mode.native'))
    for ($i = 0; $i -lt 2; $i++) { [void]$script:LnwBindings.Add(@{ C = $modeBtns[$i]; P = 'Text'; K = @('mode.framegen', 'mode.native')[$i] }) }
    foreach ($b in $modeBtns) { $b.Font = $Fonts.Small }
    $planLabel = New-Object System.Windows.Forms.Label
    $planLabel.AutoSize = $false; $planLabel.Size = & $Sz 388 22; $planLabel.Location = & $Pt 16 118; $planLabel.Font = $Fonts.Small
    $cFps.Controls.Add($planLabel)

    # ---------------- card: graphics (left bottom)
    $cGfx = New-Card 'card.graphics' 24 166 420 234
    $keys = @($Presets.Keys)
    $cap = Set-TH (New-Caption $cGfx '' 16 36) 'lbl.preset'
    $presetBox = New-Combo $cGfx 16 62 388 @($keys | ForEach-Object { T ('preset.' + $_) }) ([array]::IndexOf($keys, $cfg['preset']))
    [void]$script:LnwBindings.Add(@{ C = $presetBox; P = 'Items'; K = @($keys | ForEach-Object { 'preset.' + $_ }) })
    $cap = Set-TH (New-Caption $cGfx '' 16 96) 'lbl.resolution'
    $resBox = New-Combo $cGfx 16 122 164 @('1080p', (T 'res.recommended'), '4K') ([array]::IndexOf($Resolutions, $cfg['resolution']))
    [void]$script:LnwBindings.Add(@{ C = $resBox; P = 'Items'; K = @('1080p', 'res.recommended', '4K') })
    $cap = Set-TH (New-Caption $cGfx '' 192 96) 'lbl.frame_generation'
    $fgBox = New-Combo $cGfx 192 122 212 @((T 'fg.auto'), (T 'fg.off'), '2x', '3x', '4x', '5x', '6x') ([array]::IndexOf($FrameGens, $cfg['frame_generation']))
    [void]$script:LnwBindings.Add(@{ C = $fgBox; P = 'Items'; K = @('fg.auto', 'fg.off', '2x', '3x', '4x', '5x', '6x') })
    # Round 13: vendor low-latency control in Graphics card (NVIDIA Reflex / AMD Anti-Lag 2)
    $reflexChoices = @('on', 'boost', 'off')
    $reflexCap = Set-TH (New-Caption $cGfx '' 16 158) 'lbl.reflex'
    $reflexBox = New-Combo $cGfx 16 184 260 @((T 'reflex.on'), (T 'reflex.boost'), (T 'reflex.off')) ([math]::Max(0, [array]::IndexOf($reflexChoices, $cfg['reflex'])))
    [void]$script:LnwBindings.Add(@{ C = $reflexBox; P = 'Items'; K = @('reflex.on', 'reflex.boost', 'reflex.off') })
    $tAnti = New-Toggle $cGfx '' 16 176 ($cfg['antilag2'] -eq '1')
    [void](Set-TH $tAnti 'tog.antilag')

    # ---------------- card: quick toggles (right bottom — full-width rows, zero clipping)
    $cTog = New-Card 'card.quick' 456 166 480 234
    $script:assistAuto = ($cfg['cpu_assist'] -notin 'on', 'off')
    $assist0 = Get-CpuAssist $cfg $Cpu $gpu
    $tAssist = New-Toggle $cTog '' 16 36 $assist0.Active
    $assistKey0 = $(if ($script:assistAuto -and $assist0.Detected) { 'tog.cpu_assist_auto' } else { 'tog.cpu_assist' })
    [void]$script:LnwBindings.Add(@{ C = $tAssist; P = 'Text'; K = $assistKey0; A = @(); Help = 'tog.cpu_assist' })
    $tAssist.Text = Add-HelpNote (T $assistKey0) 'tog.cpu_assist'
    $tAssist.Add_Click({ $script:assistAuto = $false; $tAssist.Text = Add-HelpNote (T 'tog.cpu_assist') 'tog.cpu_assist'; & $refresh })
    $tPace = New-Toggle $cTog '' 16 62 ($cfg['even_pacing'] -eq '1')
    [void](Set-TH $tPace 'tog.pacing')
    $tBorder = New-Toggle $cTog '' 16 88 ($cfg['display_mode'] -eq 'borderless')
    [void](Set-TH $tBorder 'tog.borderless')
    $tNoTear = New-Toggle $cTog '' 16 114 ($cfg['no_tearing'] -eq '1')
    [void](Set-TH $tNoTear 'tog.no_tearing')
    $tIntro = New-Toggle $cTog '' 16 140 ($cfg['skip_intro'] -eq '1')
    [void](Set-TH $tIntro 'tog.intro')
    $tCache = New-Toggle $cTog '' 16 166 ($cfg['clear_cache_on_change'] -eq '1')
    [void](Set-TH $tCache 'tog.cache')
    $tLift = New-Toggle $cTog '' 16 192 ($cfg['lift_30fps'] -eq '1')
    [void](Set-TH $tLift 'tog.lift')
    $tLift.ForeColor = $Theme.Warn

    # ---------------- play button
    $play = New-Object System.Windows.Forms.Button
    $play.Location = & $Pt 24 408; $play.Size = & $Sz 912 58; $play.FlatStyle = 'Flat'; $play.FlatAppearance.BorderSize = 0
    $play.Cursor = 'Hand'; $play.Text = ''
    $play.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
        $c1 = if ($s.Enabled) { $Theme.Accent } else { [System.Drawing.Color]::FromArgb(28, 25, 23) }
        $c2 = if ($s.Enabled) { $Theme.Accent2 } else { [System.Drawing.Color]::FromArgb(42, 37, 34) }
        $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush($s.ClientRectangle, $c1, $c2, 0.0)
        $g.FillRectangle($br, $s.ClientRectangle); $br.Dispose()
        $ink = if ($s.Enabled) { $Theme.AccentFg } else { $Theme.DisabledText }
        $inkSub = if ($s.Enabled) { [System.Drawing.Color]::FromArgb(70, 34, 8) } else { $Theme.DisabledText }
        $sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'
        $g.DrawString(([string][char]0x25B6 + '  ' + (T 'play.text')), $Fonts.Play, (New-Object System.Drawing.SolidBrush($ink)), (New-Object System.Drawing.RectangleF(0, 2, $s.Width, 40)), $sf)
        $g.DrawString($script:playSub, $Fonts.PlaySub, (New-Object System.Drawing.SolidBrush($inkSub)), (New-Object System.Drawing.RectangleF(0, 40, $s.Width, 22)), $sf)
    })
    $pageMain.Controls.Add($play); $play.Visible = $false
    # PLAY lives on the main screen; here a note says what these manual choices do.
    $manualNote = New-Object System.Windows.Forms.Label; $manualNote.AutoSize = $false; $manualNote.Location = & $Pt 24 408; $manualNote.Size = & $Sz 736 58; $manualNote.Padding = New-Object System.Windows.Forms.Padding([int](12 * $script:UiK), 0, [int](12 * $script:UiK), 0)
    $manualNote.Font = $Fonts.Ui; $manualNote.ForeColor = $Theme.Warn; $manualNote.BackColor = $Theme.Card; $manualNote.TextAlign = 'MiddleCenter'; $pageMain.Controls.Add($manualNote)
    [void](Set-T $manualNote 'Text' 'adv.manual_note')

    # ---------------- performance mode strip
    $modeBar = New-Object System.Windows.Forms.Panel
    $modeBar.Location = & $Pt 24 474; $modeBar.Size = & $Sz 912 82; $modeBar.BackColor = $Theme.Card
    $modeBar.Add_Paint({ param($s, $e)
            $pen = New-Object System.Drawing.Pen($Theme.Line); $e.Graphics.DrawRectangle($pen, 0, 0, $s.Width - 1, $s.Height - 1); $pen.Dispose()
            $e.Graphics.FillRectangle((New-Object System.Drawing.SolidBrush($Theme.Accent)), 0, 0, 3, $s.Height) })
    $pageMain.Controls.Add($modeBar)
    $modeCap = New-Object System.Windows.Forms.Label; [void](Set-T $modeCap 'Text' 'strip.perf_mode'); $modeCap.Font = $Fonts.Cap; $modeCap.ForeColor = $Theme.Muted; $modeCap.AutoSize = $true; $modeCap.Location = & $Pt 16 34; $modeBar.Controls.Add($modeCap)
    $pmBtns = New-Segments $modeBar 150 26 432 30 @((T 'pm.auto'), (T 'pm.cpu_saver'), (T 'pm.balanced'), (T 'pm.gpu_max'), (T 'pm.ps5_fidelity'))
    for ($i = 0; $i -lt 5; $i++) { [void]$script:LnwBindings.Add(@{ C = $pmBtns[$i]; P = 'Text'; K = @('pm.auto', 'pm.cpu_saver', 'pm.balanced', 'pm.gpu_max', 'pm.ps5_fidelity')[$i] }) }
    foreach ($b in $pmBtns) { $b.Font = $Fonts.Small }
    $pmReason = New-Object System.Windows.Forms.Label; $pmReason.AutoSize = $false; $pmReason.Location = & $Pt 590 3; $pmReason.Size = & $Sz 246 76
    $pmReason.Font = $Fonts.Tiny; $pmReason.ForeColor = $Theme.Muted; $modeBar.Controls.Add($pmReason)
    $pmApply = New-Object System.Windows.Forms.Button; [void](Set-T $pmApply 'Text' 'btn.use_fps'); $pmApply.FlatStyle = 'Flat'; $pmApply.BackColor = $Theme.Field; $pmApply.ForeColor = $Theme.Fg
    # Round 12b: a disabled flat button draws its text near-black; repaint it muted slate.
    $pmApply.Add_Paint({ param($ctl, $ev)
            if ($ctl.Enabled) { return }
            $g = $ev.Graphics
            $bg = New-Object System.Drawing.SolidBrush($ctl.BackColor); $g.FillRectangle($bg, 1, 1, $ctl.Width - 2, $ctl.Height - 2); $bg.Dispose()
            [System.Windows.Forms.TextRenderer]::DrawText($g, $ctl.Text, $ctl.Font, $ctl.ClientRectangle, $Theme.DisabledText, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix, SingleLine')
        })
    $pmApply.Add_EnabledChanged({ param($ctl) $ctl.Invalidate() })
    $pmApply.FlatAppearance.BorderColor = $Theme.Line; $pmApply.Location = & $Pt 844 26; $pmApply.Size = & $Sz 60 30; $pmApply.Font = $Fonts.Tiny; $pmApply.Cursor = 'Hand'; $modeBar.Controls.Add($pmApply)
    $script:pmIndex = [math]::Max(0, [array]::IndexOf($ModeNames, $cfg['perf_mode']))

    # ---------------- performance log strip
    $perfBar = New-Object System.Windows.Forms.Panel
    $perfBar.Location = & $Pt 24 564; $perfBar.Size = & $Sz 912 42; $perfBar.BackColor = $Theme.Card
    $perfBar.Add_Paint({ param($s, $e)
            $pen = New-Object System.Drawing.Pen($Theme.Line); $e.Graphics.DrawRectangle($pen, 0, 0, $s.Width - 1, $s.Height - 1); $pen.Dispose()
            $e.Graphics.FillRectangle((New-Object System.Drawing.SolidBrush($Theme.Accent2)), 0, 0, 3, $s.Height) })
    $pageMain.Controls.Add($perfBar)
    $tPerf = Set-TH (New-Toggle $perfBar '' 16 10 ($cfg['perf_log'] -ne 'off')) 'tog.perf_log'
    $perfBox = New-Combo $perfBar 250 7 156 @((T 'perf.light'), (T 'perf.detailed')) $(if ($cfg['perf_log'] -eq 'detailed') { 1 } else { 0 })
    [void]$script:LnwBindings.Add(@{ C = $perfBox; P = 'Items'; K = @('perf.light', 'perf.detailed') })
    $perfInfo = New-Object System.Windows.Forms.Label
    $perfInfo.AutoSize = $true; $perfInfo.Location = & $Pt 414 12; $perfInfo.Font = $Fonts.Small; $perfInfo.ForeColor = $Theme.Muted
    $perfInfo.Text = T 'perf.keep' $cfg['perf_log_keep']; $perfBar.Controls.Add($perfInfo)
    [void]$script:LnwBindings.Add(@{ C = $perfInfo; P = 'Text'; K = 'perf.keep'; A = @($cfg['perf_log_keep']) })
    $openLogs = Set-T (New-FlatButton $perfBar '' 594 6 132 30) 'Text' 'btn.open_logs'
    $analyzeBtn = Set-T (New-FlatButton $perfBar '' 734 6 166 30) 'Text' 'btn.analyze'
    # PC check (GPU, driver, NVIDIA shader heap, GPU scheduling, RAM / page file, disk, overlays).
    $pcCheckBtn = Set-T (New-FlatButton $pageMain '' 768 420 152 34) 'Text' 'btn.pc_check'; $pcCheckBtn.BringToFront()
    $pcCheckBtn.ForeColor = $Theme.Accent2
    # Anti-Lag 2 is AMD-only; NVIDIA Reflex is NVIDIA-only. Shown for the chosen brand.
    # Present queue: on by default on NVIDIA (present_queue=1 changes nothing there), off on AMD unless set.
    $applyVendor = {
        $tAnti.Visible = ($script:settingsVendor -eq 'amd'); $tAnti.Enabled = [bool]$gpu.IsAmd
        $reflexCap.Visible = ($script:settingsVendor -eq 'nvidia')
        $reflexBox.Visible = ($script:settingsVendor -eq 'nvidia'); $reflexBox.Enabled = [bool]$gpu.IsNvidia
        if ($optPq) { $optPq.Visible = ($script:settingsVendor -ne 'nvidia') }
    }
    & $applyVendor
    $pcCheckBtn.Add_Click({ [void](Show-PcCheck $form $folder.Text) })

    # ---------------- status bar
    $status = New-Object System.Windows.Forms.Panel
    $status.Location = & $Pt 0 768; $status.Size = & $Sz 960 66; $status.BackColor = $Theme.Status
    $form.Controls.Add($status)
    $statusText = New-Object System.Windows.Forms.Label
    $statusText.AutoSize = $false; $statusText.Location = & $Pt 24 14; $statusText.Size = & $Sz 640 40; $statusText.Font = $Fonts.Small
    $statusText.ForeColor = $Theme.Muted; $status.Controls.Add($statusText)
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = (T 'hint.saved') + "`r`n" + (T 'hint.keys'); $hint.TextAlign = 'TopRight'
    $hint.AutoSize = $false; $hint.Location = & $Pt 700 10; $hint.Size = & $Sz 236 48; $hint.Font = $Fonts.Small; $hint.ForeColor = $Theme.Muted
    $status.Controls.Add($hint)

    # ================= Game settings / Advanced: the settings.ini editor
    $tip = New-Object System.Windows.Forms.ToolTip; $tip.AutoPopDelay = 20000
    $tip.SetToolTip($tAssist, (T 'assist.explain'))
    $NotSet = '(not set)'
    function Get-EditorFile { return (Get-SettingsPath @{ game_dir = $folder.Text; title_id = $cfg['title_id'] }) }
    function Get-RowValue($row) { $t = $row.Control.Text.Trim(); if ($t -eq $NotSet -or $t -eq '') { return $null }; return $t }
    function Set-RowValue($row, $v) {
        $t = if ($null -eq $v) { $NotSet } else { [string]$v }
        if (-not $row.Control.Items.Contains($t)) { [void]$row.Control.Items.Add($t) }
        if ($row.Control.DropDownStyle -eq 'DropDownList') { $row.Control.SelectedItem = $t } else { $row.Control.Text = $t }
    }
    function Update-RowMark($row) {
        $v = Get-RowValue $row
        $changed = -not (($null -eq $v -and $null -eq $row.Current) -or ($null -ne $v -and $v -ceq $row.Current))
        $row.Mark.Text = if ($changed) { [string][char]0x25CF } else { '' }
        $row.Name.ForeColor = if ($changed) { $Theme.Accent2 } else { $Theme.Fg }
    }
    function Get-PendingChanges($ed) {
        $values = [ordered]@{}
        foreach ($row in $ed.Rows) {
            $v = Get-RowValue $row
            if (-not (($null -eq $v -and $null -eq $row.Current) -or ($null -ne $v -and $v -ceq $row.Current))) { $values[$row.Key] = $v }
        }
        return $values
    }
    function Add-GroupHeader($ed, [string]$text) {
        $h = New-Object System.Windows.Forms.Label
        $h.Text = $text; $h.Font = $Fonts.Cap; $h.ForeColor = $Theme.Accent2; $h.AutoSize = $false; $h.Size = & $Sz 860 28
        $h.TextAlign = 'BottomLeft'; $h.Margin = New-Object System.Windows.Forms.Padding(8, 6, 0, 2); $ed.Flow.Controls.Add($h)
    }
    function Add-SettingRow($ed, [string]$key, $cur, $orig, [bool]$hasOrig, [bool]$free = $false) {
        $meta = if ($Catalog.Contains($key)) { $Catalog[$key] } else { $null }
        $row = [pscustomobject]@{ Key = $key; Current = $null; Original = $null; HasOrig = $hasOrig; Control = $null; Name = $null; Mark = $null; Panel = $null; Search = '' }
        if ($cur.Contains($key)) { $row.Current = $cur[$key].Value }
        if ($hasOrig -and $orig -and $orig.Contains($key)) { $row.Original = $orig[$key].Value }
        $hn = Get-HelpNote $key
        $rh = if ($hn) { 50 } else { 34 }
        $pn = New-Object System.Windows.Forms.Panel; $pn.Size = & $Sz 866 $rh; $pn.Margin = New-Object System.Windows.Forms.Padding(4, 0, 0, 0); $pn.BackColor = $Theme.Card
        $name = New-Object System.Windows.Forms.Label; $name.AutoSize = $false; $name.AutoEllipsis = $true; $name.Size = & $Sz 370 $(if ($hn) { 24 } else { 28 }); $name.Location = & $Pt 10 3; $name.TextAlign = 'MiddleLeft'
        $name.Text = if ($meta) { '{0}   [{1}]' -f (Get-CatalogLabel $key $meta.Label), $key } else { $key }; $name.ForeColor = $Theme.Fg; $pn.Controls.Add($name)
        if ($hn) {
            $hl = New-Object System.Windows.Forms.Label; $hl.AutoSize = $false; $hl.AutoEllipsis = $true; $hl.Size = & $Sz 370 20; $hl.Location = & $Pt 12 27; $hl.TextAlign = 'TopLeft'
            $hl.Font = $Fonts.Tiny; $hl.ForeColor = $Theme.Accent2; $hl.Text = $hn; $hl.UseMnemonic = $false; $pn.Controls.Add($hl)
        }
        $cb = New-Object System.Windows.Forms.ComboBox
        $cb.FlatStyle = 'Flat'; $cb.BackColor = $Theme.Field; $cb.ForeColor = $Theme.Fg; $cb.Location = & $Pt 388 4; $cb.Size = & $Sz 210 26
        $items = New-Object System.Collections.Generic.List[string]; $items.Add($NotSet); $items.Add('default')
        $vals = if ($meta) { @($meta.Values) } else { @() }
        # Round 8: only the chosen brand's frame generators (dlss = NVIDIA; fsr, mvfg = AMD/Intel/any).
        if ($key -eq 'frame_generator') {
            if ($script:settingsVendor -eq 'nvidia') { $vals = @($vals | Where-Object { $_ -ne 'mvfg' }) }
            elseif ($script:settingsVendor -eq 'amd') { $vals = @($vals | Where-Object { $_ -ne 'dlss' }) }
        }
        foreach ($v in $vals) { if (-not $items.Contains($v)) { $items.Add($v) } }
        if ($key -eq 'upscaler' -and $script:settingsVendor -eq 'amd') { foreach ($d in @($items | Where-Object { $_ -eq 'dlss' -and $_ -cne [string]$row.Current })) { [void]$items.Remove($d) } }
        foreach ($v in @($row.Current, $row.Original)) { if ($null -ne $v -and -not $items.Contains($v)) { $items.Add($v) } }
        foreach ($v in $items) { [void]$cb.Items.Add($v) }
        $cb.DropDownStyle = if (-not $free -and $meta -and $meta.Values.Count -gt 0) { 'DropDownList' } else { 'DropDown' }
        $pn.Controls.Add($cb)
        $o = New-Object System.Windows.Forms.Label; $o.AutoSize = $false; $o.AutoEllipsis = $true; $o.Size = & $Sz 154 26; $o.Location = & $Pt 606 4; $o.TextAlign = 'MiddleLeft'
        $o.Font = $Fonts.Small; $o.ForeColor = $Theme.Muted
        $o.Text = if (-not $hasOrig) { T 'ed.orig_this' } elseif ($null -eq $row.Original) { T 'ed.orig_none' } else { T 'ed.orig' (Get-ValueLabel $row.Original) }
        $pn.Controls.Add($o)
        $rb = Set-T (New-FlatButton $pn '' 766 4 68 26) 'Text' 'ed.reset'; $rb.Font = $Fonts.Small; $rb.Enabled = $hasOrig; $rb.Tag = $row
        $tip.SetToolTip($rb, (T 'ed.reset_tip'))
        [void]$script:LnwBindings.Add(@{ C = $rb; P = 'Tip'; K = 'ed.reset_tip'; Tip = $tip })
        $mk = New-Object System.Windows.Forms.Label; $mk.AutoSize = $false; $mk.Size = & $Sz 22 26; $mk.Location = & $Pt 838 4; $mk.ForeColor = $Theme.Accent2; $mk.TextAlign = 'MiddleCenter'; $pn.Controls.Add($mk)
        $row.Control = $cb; $row.Name = $name; $row.Mark = $mk; $row.Panel = $pn
        $row.Search = ($key + ' ' + $(if ($meta) { $meta.Label } else { '' })).ToLowerInvariant()
        Set-RowValue $row $row.Current
        $cb.Tag = $row
        $cb.Add_SelectedIndexChanged({ param($s) Update-RowMark $s.Tag })
        $cb.Add_TextChanged({ param($s) Update-RowMark $s.Tag })
        $rb.Add_Click({ param($s) Set-RowValue $s.Tag $s.Tag.Original; Update-RowMark $s.Tag })
        if ($meta) {
            $about = $meta.About; if ($meta.Env) { $about += "`r`n" + (T 'ed.env_note' $meta.Env) }
            $tip.SetToolTip($name, $about); $tip.SetToolTip($cb, $about)
        }
        $ed.Flow.Controls.Add($pn); $ed.Rows.Add($row)
    }
    function Test-KeyShown([string]$key) {
        if ($key -in $DeadSettingsKeys) { return $false }
        return (Test-KeyForVendor $key $script:settingsVendor)
    }
    function Import-Editor($ed) {
        $ed.File = Get-EditorFile
        $doc = Read-SettingsFile $ed.File
        $cur = Get-SettingsEntries $doc
        $orig = Get-OriginalEntries $ed.File
        $hasOrig = ($null -ne $orig) -or (Test-OriginalWasMissing $ed.File)
        if ($null -eq $orig) { $orig = [ordered]@{} }
        $ed.Flow.SuspendLayout(); $ed.Flow.Controls.Clear(); $ed.Rows.Clear()
        if ($ed.Advanced) {
            Add-GroupHeader $ed (T 'ed.adv_unknown')
            $n = 0
            foreach ($k in @($cur.Keys) + @($orig.Keys | Where-Object { -not $cur.Contains($_) })) {
                if ($Catalog.Contains($k)) { continue }
                if ($k -in $DeadSettingsKeys) { continue }
                Add-SettingRow $ed $k $cur $orig $hasOrig; $n++
            }
            if ($n -eq 0) { Add-GroupHeader $ed (T 'ed.adv_none') }
            Add-GroupHeader $ed (T 'ed.adv_all')
            foreach ($k in $Catalog.Keys) { if (Test-KeyShown $k) { Add-SettingRow $ed $k $cur $orig $hasOrig $true } }
        } else {
            $groups = [ordered]@{ picture = (T 'ed.grp_picture'); untested = (T 'ed.grp_untested'); layer = (T 'ed.grp_layer') }
            foreach ($g in $groups.Keys) {
                Add-GroupHeader $ed $groups[$g]
                foreach ($k in $Catalog.Keys) { if ($Catalog[$k].Section -eq $g -and (Test-KeyShown $k)) { Add-SettingRow $ed $k $cur $orig $hasOrig } }
            }
        }
        $ed.Flow.ResumeLayout()
        $bdir = Get-BackupDir $ed.File
        $nb = if (Test-Path -LiteralPath $bdir) { @(Get-ChildItem -LiteralPath $bdir -Filter 'settings-*.ini' -File).Count } else { 0 }
        $state = if ($doc.Exists) { '' } else { T 'ed.state_missing' }
        $ed.Path.Text = $ed.File + $state
        $ed.Info.Text = T 'ed.info' $cur.Count $(if ($hasOrig) { T 'ed.yes' } else { T 'ed.not_needed' }) $nb ([char]0x25CF)
        $ed.Loaded = $true
        Set-EditorFilter $ed
    }
    function Set-EditorFilter($ed) {
        $q = $ed.Filter.Text.Trim().ToLowerInvariant()
        foreach ($row in $ed.Rows) { $row.Panel.Visible = ($q -eq '' -or $row.Search.Contains($q)) }
    }
    function Save-Editor($ed) {
        $values = Get-PendingChanges $ed
        if ($values.Count -eq 0) { $ed.Info.Text = T 'ed.nothing'; return }
        $done = Update-GameSettings $ed.File $values $Catalog ([int]$cfg['settings_backup_keep'])
        foreach ($e in @($edGame, $edAdv)) { if ($e.Loaded) { Import-Editor $e } }
        $ed.Info.Text = T 'ed.saved' $done.Count ($done -join ', ')
    }
    function New-Editor($page, [bool]$advanced) {
        $ed = @{ Advanced = $advanced; Rows = (New-Object System.Collections.ArrayList); Loaded = $false; File = '' }
        $ed.Path = New-Object System.Windows.Forms.Label; $ed.Path.AutoSize = $false; $ed.Path.Size = & $Sz 912 26; $ed.Path.Location = & $Pt 24 0; $ed.Path.AutoEllipsis = $true
        $ed.Path.Font = $Fonts.Small; $ed.Path.ForeColor = $Theme.Muted; $page.Controls.Add($ed.Path)
        $x = 24
        $buttons = @(@((T 'ed.save'), 154), @((T 'ed.undo'), 120), @((T 'ed.restore'), 156), @((T 'ed.reload'), 88), @((T 'ed.open_folder'), 108))
        $edKeys = @('ed.save', 'ed.undo', 'ed.restore', 'ed.reload', 'ed.open_folder')
        $ed.Buttons = @()
        $i = 0
        foreach ($b in $buttons) { $btn = Set-T (New-FlatButton $page '' $x 28 $b[1] 28) 'Text' $edKeys[$i]; $btn.Font = $Fonts.Small; $btn.Tag = $ed; $ed.Buttons += $btn; $x += $b[1] + 6; $i++ }
        $ed.Buttons[0].BackColor = $Theme.Accent; $ed.Buttons[0].FlatAppearance.BorderColor = $Theme.Accent
        $ed.Filter = New-Object System.Windows.Forms.TextBox; $ed.Filter.Location = & $Pt ($x + 4) 30; $ed.Filter.Size = & $Sz (936 - ($x + 4)) 24
        $ed.Filter.BackColor = $Theme.Field; $ed.Filter.ForeColor = $Theme.Fg; $ed.Filter.BorderStyle = 'FixedSingle'; $ed.Filter.Tag = $ed; $page.Controls.Add($ed.Filter)
        $tip.SetToolTip($ed.Filter, (T 'ed.filter_tip')); [void]$script:LnwBindings.Add(@{ C = $ed.Filter; P = 'Tip'; K = 'ed.filter_tip'; Tip = $tip })
        $ed.Flow = New-Object System.Windows.Forms.FlowLayoutPanel
        $ed.Flow.Location = & $Pt 24 64; $ed.Flow.Size = & $Sz 912 500; $ed.Flow.FlowDirection = 'TopDown'; $ed.Flow.WrapContents = $false
        $ed.Flow.AutoScroll = $true; $ed.Flow.BackColor = $Theme.Card; $page.Controls.Add($ed.Flow)
        $ed.Info = New-Object System.Windows.Forms.Label; $ed.Info.AutoSize = $false; $ed.Info.Size = & $Sz 912 28; $ed.Info.Location = & $Pt 24 572; $ed.Info.AutoEllipsis = $true
        $ed.Info.Font = $Fonts.Small; $ed.Info.ForeColor = $Theme.Muted; $page.Controls.Add($ed.Info)
        $ed.Buttons[0].Add_Click({ param($s) Save-Editor $s.Tag })
        $ed.Buttons[1].Add_Click({ param($s)
                $msg = Undo-LastSettingsChange $s.Tag.File
                foreach ($e in @($edGame, $edAdv)) { if ($e.Loaded) { Import-Editor $e } }; $s.Tag.Info.Text = $msg })
        $ed.Buttons[2].Add_Click({ param($s)
                $ok = [System.Windows.Forms.MessageBox]::Show($form, (T 'ed.restore_ask'), (T 'ed.restore_title'), 'YesNo', 'Question')
                if ($ok -ne 'Yes') { return }
                $msg = Restore-OriginalSettings $s.Tag.File ([int]$cfg['settings_backup_keep'])
                foreach ($e in @($edGame, $edAdv)) { if ($e.Loaded) { Import-Editor $e } }; $s.Tag.Info.Text = $msg })
        $ed.Buttons[3].Add_Click({ param($s) Import-Editor $s.Tag })
        $ed.Buttons[4].Add_Click({ param($s)
                $d = Split-Path -Parent $s.Tag.File
                if (Test-Path -LiteralPath $d) { Start-Process explorer.exe -ArgumentList ('"' + $d + '"') } else { $s.Tag.Info.Text = T 'ed.no_folder' } })
        $ed.Filter.Add_TextChanged({ param($s) Set-EditorFilter $s.Tag })
        return $ed
    }
    $edGame = New-Editor $pageGame $false
    $edAdv = New-Editor $pageAdv $true

    # Advanced: add any key.
    $edAdv.Info.Size = & $Sz 510 28
    $newKey = New-Object System.Windows.Forms.TextBox; $newKey.Location = & $Pt 542 574; $newKey.Size = & $Sz 160 24; $newKey.BackColor = $Theme.Field; $newKey.ForeColor = $Theme.Fg; $newKey.BorderStyle = 'FixedSingle'; $pageAdv.Controls.Add($newKey)
    $newVal = New-Object System.Windows.Forms.TextBox; $newVal.Location = & $Pt 708 574; $newVal.Size = & $Sz 114 24; $newVal.BackColor = $Theme.Field; $newVal.ForeColor = $Theme.Fg; $newVal.BorderStyle = 'FixedSingle'; $pageAdv.Controls.Add($newVal)
    $tip.SetToolTip($newKey, (T 'ed.new_key')); $tip.SetToolTip($newVal, (T 'ed.value'))
    [void]$script:LnwBindings.Add(@{ C = $newKey; P = 'Tip'; K = 'ed.new_key'; Tip = $tip }); [void]$script:LnwBindings.Add(@{ C = $newVal; P = 'Tip'; K = 'ed.value'; Tip = $tip })
    $addBtn = Set-T (New-FlatButton $pageAdv '' 828 573 108 26) 'Text' 'ed.add'; $addBtn.Font = $Fonts.Small
    $addBtn.Add_Click({
            $k = $newKey.Text.Trim(); $v = $newVal.Text.Trim()
            if ($k -notmatch '^[A-Za-z0-9_.\-]+$' -or $v -eq '' -or $v -match '[;#]') { $edAdv.Info.Text = T 'ed.bad_key'; return }
            $done = Update-GameSettings $edAdv.File ([ordered]@{ $k = $v }) $Catalog ([int]$cfg['settings_backup_keep'])
            $newKey.Text = ''; $newVal.Text = ''
            foreach ($e in @($edGame, $edAdv)) { if ($e.Loaded) { Import-Editor $e } }
            $edAdv.Info.Text = T 'ed.added' $k $v })

    # ================= CPU & verdict page
    $cardHost = $pageCpu
    $cPc = New-Card 'cpu.this_pc' 24 2 450 184
    $cpuName = New-Object System.Windows.Forms.Label; $cpuName.Text = $Cpu.Name; $cpuName.Font = $Fonts.Seg; $cpuName.AutoSize = $false; $cpuName.Size = & $Sz 418 28; $cpuName.Location = & $Pt 16 36; $cPc.Controls.Add($cpuName)
    $cpuMore = New-Object System.Windows.Forms.Label; $cpuMore.AutoSize = $false; $cpuMore.Size = & $Sz 418 114; $cpuMore.Location = & $Pt 16 65; $cpuMore.ForeColor = $Theme.Fg
    $cpuMore.Font = $Fonts.Small
    $autoTune = Get-CpuTune @{ cpu_cores = 'auto'; play_workers = 'auto' } $Cpu
    $cPc.Controls.Add($cpuMore)
    $cVer = New-Card 'cpu.last_verdict' 486 2 450 184
    $verBig = New-Object System.Windows.Forms.Label; $verBig.Font = $Fonts.Big; $verBig.AutoSize = $false; $verBig.Size = & $Sz 330 40; $verBig.Location = & $Pt 16 36; $cVer.Controls.Add($verBig)
    $verInfo = New-Object System.Windows.Forms.Label; $verInfo.AutoSize = $false; $verInfo.Size = & $Sz 418 24; $verInfo.Location = & $Pt 16 78; $verInfo.Font = $Fonts.Small; $verInfo.ForeColor = $Theme.Muted; $cVer.Controls.Add($verInfo)
    $verBars = @()
    $barNames = @('cpu.bar_cap', 'cpu.bar_gpu', 'cpu.bar_cpu')
    for ($i = 0; $i -lt 3; $i++) {
        $l = Set-T (New-Object System.Windows.Forms.Label) 'Text' $barNames[$i]; $l.Font = $Fonts.Small; $l.ForeColor = $Theme.Muted; $l.AutoSize = $false; $l.Size = & $Sz 94 24; $l.Location = & $Pt 16 (104 + $i * 25); $cVer.Controls.Add($l)
        $bg = New-Object System.Windows.Forms.Panel; $bg.BackColor = $Theme.Field; $bg.Location = & $Pt 114 (111 + $i * 25); $bg.Size = & $Sz 264 10; $cVer.Controls.Add($bg)
        $fg = New-Object System.Windows.Forms.Panel; $fg.Location = & $Pt 0 0; $fg.Size = & $Sz 0 10; $fg.BackColor = @($Theme.Ok, $Theme.Accent2, $Theme.Warn)[$i]; $bg.Controls.Add($fg)
        $pc = New-Object System.Windows.Forms.Label; $pc.Font = $Fonts.Small; $pc.ForeColor = $Theme.Fg; $pc.AutoSize = $false; $pc.Size = & $Sz 50 24; $pc.Location = & $Pt 384 (104 + $i * 25); $cVer.Controls.Add($pc)
        $verBars += , @($fg, $pc)
    }
    $showVerdict = {
        $v = Get-LastVerdict
        if (-not $v) {
            $verBig.Text = T 'cpu.no_session'; $verBig.ForeColor = $Theme.Muted; $verInfo.Text = T 'cpu.play_once'
            $hint.Text = (T 'hint.saved') + "`r`n" + (T 'hint.keys'); $hint.ForeColor = $Theme.Muted
            return
        }
        $col = switch ($v.verdict) { 'cpu' { $Theme.Warn } 'gpu' { $Theme.Accent2 } 'cap' { $Theme.Ok } default { $Theme.Fg } }
        $vt = if ($v.verdict -in @('cpu', 'gpu', 'cap')) { T ('verdict.' + $v.verdict) } else { T 'verdict.mixed' }
        $verBig.Text = $vt.ToUpperInvariant(); $verBig.ForeColor = $col
        $verInfo.Text = T 'cpu.ver_info' $v.session $v.real_fps $v.cap $v.shown_fps $v.low_1pct_fps $v.draws_avg
        $vals = @([double]$v.cap_pct, [double]$v.gpu_pct, [double]$v.cpu_pct)
        for ($i = 0; $i -lt 3; $i++) { $verBars[$i][0].Width = [int](264 * $vals[$i] / 100); $verBars[$i][1].Text = ('{0:0}%' -f $vals[$i]) }
        $hint.Text = (T 'hint.last' $vt) + "`r`n" + (T 'hint.fps' $v.real_fps $v.shown_fps); $hint.ForeColor = $col
    }
    $verBtn = Set-T (New-FlatButton $cVer '' 354 30 82 28) 'Text' 'btn.analyze_small'; $verBtn.Font = $Fonts.Small
    $verBtn.Add_Click({ $analyzeBtn.PerformClick() })

    # Round 13: full-width scrollable CPU & Smoothness options card with dynamic row heights (zero overlap)
    $cOpt = New-Card 'cpu.options' 24 194 912 412
    $optScroll = New-Object System.Windows.Forms.Panel
    $optScroll.Location = & $Pt 6 38; $optScroll.Size = & $Sz 900 368; $optScroll.AutoScroll = $true; $optScroll.BackColor = $Theme.Card
    $cOpt.Controls.Add($optScroll)
    $script:optRowY = 4
    $script:optRows = New-Object System.Collections.ArrayList
    function New-OptRow($caption, $itemKeys, $index, $note) {
        $ry = $script:optRowY
        $oc = Set-TH (New-Caption $optScroll '' 10 $ry) $caption
        $cb = New-Combo $optScroll 10 ($ry + 26) 372 @($itemKeys | ForEach-Object { T $_ }) $index
        [void]$script:LnwBindings.Add(@{ C = $cb; P = 'Items'; K = $itemKeys })
        $n = Set-T (New-Object System.Windows.Forms.Label) 'Text' $note
        $n.Font = $Fonts.Small; $n.ForeColor = $Theme.Muted; $n.UseMnemonic = $false
        $n.AutoSize = $true; $n.MaximumSize = & $Sz 474 0; $n.Location = & $Pt 394 ($ry + 26)
        $optScroll.Controls.Add($n)
        $nh = [int][math]::Ceiling($n.PreferredHeight / $script:UiK)
        $rowH = [math]::Max(64, 26 + $nh + 10)
        $script:optRowY = $ry + $rowH
        [void]$script:optRows.Add(@{ Cap = $oc; Combo = $cb; Note = $n })
        return $cb
    }
    $wList = @('auto', '2', '4', '6', '8'); $pList = @('normal', 'abovenormal', 'high'); $kList = $CoreModes; $dList = @('auto', '4', '6', '8', '12'); $yList = $PlayWorkerChoices
    $optWorkers = New-OptRow 'opt.workers' @('opt.workers_auto', '2', '4', '6', '8') ([array]::IndexOf($wList, $cfg['compile_workers'])) 'opt.workers_note'
    $optPlay = New-OptRow 'opt.play' @('opt.play_auto', 'opt.play_all', '2', '3', '4', '6') ([array]::IndexOf($yList, $cfg['play_workers'])) 'opt.play_note'
    $optCores = New-OptRow 'opt.cores' @('opt.cores_auto', 'opt.cores_fast', 'opt.cores_free', 'opt.cores_pe', 'opt.cores_ccd', 'opt.cores_title') ([array]::IndexOf($kList, $cfg['cpu_cores'])) 'opt.cores_note'
    $optPrio = New-OptRow 'opt.prio' @('opt.prio_normal', 'opt.prio_above', 'opt.prio_high') ([array]::IndexOf($pList, $cfg['cpu_priority'])) 'opt.prio_note'
    $optDs = New-OptRow 'opt.ds' @('opt.ds_auto', '4', '6', '8', '12') ([array]::IndexOf($dList, $cfg['dstorage_workers'])) 'opt.ds_note'

    $optDiv = New-Object System.Windows.Forms.Panel
    $optDiv.BackColor = $Theme.Line; $optDiv.Location = & $Pt 10 ($script:optRowY + 4); $optDiv.Size = & $Sz 858 1
    $optScroll.Controls.Add($optDiv)
    $cy = $script:optRowY + 14

    # Clean 2-column Checkbox Grid (no gaps when AMD-only optPq hides on NVIDIA)
    $optFast = New-Toggle $optScroll '' 10 $cy ($cfg['fast_first_compile'] -eq '1')
    [void](Set-TH $optFast 'opt.fast_first')
    $optLock = New-Toggle $optScroll '' 10 ($cy + 28) ($cfg['list_lock'] -ne 'std')
    [void](Set-TH $optLock 'opt.list_lock')
    $optViews = New-Toggle $optScroll '' 10 ($cy + 56) ($cfg['view_cache'] -ne 'off')
    [void](Set-TH $optViews 'opt.view_cache')
    $optQos = New-Toggle $optScroll '' 10 ($cy + 84) ($cfg['thread_qos'] -eq '1')
    [void](Set-TH $optQos 'opt.thread_qos')
    # Round 14: keep the game's reverb DSP (convolution on CPU threads); unchecked = bypass on CPU-bound runs.
    $optDsp = New-Toggle $optScroll '' 10 ($cy + 112) ([string]$cfg['dsp_reverb'] -eq 'on')
    [void](Set-TH $optDsp 'opt.dsp_reverb')

    $optAudioMmcss = New-Toggle $optScroll '' 448 $cy ($cfg['audio_mmcss'] -ne '0')
    [void](Set-TH $optAudioMmcss 'opt.audio_mmcss')
    $optHead = New-Toggle $optScroll '' 448 ($cy + 28) ($cfg['gpu_headroom'] -ne 'off')
    [void](Set-TH $optHead 'opt.gpu_headroom')
    $optCard = New-Toggle $optScroll '' 448 ($cy + 56) ($cfg['card_times'] -eq '1')
    [void](Set-TH $optCard 'opt.card_times')
    $optPq = New-Toggle $optScroll '' 448 ($cy + 84) ($cfg['present_queue'] -eq '1')
    [void](Set-TH $optPq 'opt.present_queue')
    # Round 14: pre-flight download of missing runtime files (pinned HTTPS sources, SHA-256 verified).
    $optAutoRt = New-Toggle $optScroll '' 448 ($cy + 112) ([string]$cfg['auto_runtimes'] -ne '0')
    [void](Set-TH $optAutoRt 'opt.auto_runtimes')
    & $applyVendor
    # Pad bottom of scroll region so the last row has comfortable breathing room.
    $optPad = New-Object System.Windows.Forms.Label; $optPad.Location = & $Pt 10 ($cy + 142); $optPad.Size = & $Sz 10 8; $optScroll.Controls.Add($optPad)
    # Re-layout helper for language switches so wrapped notes never collide.
    $relayoutOpt = {
        $ry = 4
        foreach ($r in $script:optRows) {
            $r.Cap.Location = & $Pt 10 $ry
            $r.Combo.Location = & $Pt 10 ($ry + 26)
            $r.Note.Location = & $Pt 394 ($ry + 26)
            $nh = [int][math]::Ceiling($r.Note.PreferredHeight / $script:UiK)
            $ry += [math]::Max(64, 26 + $nh + 10)
        }
        $optDiv.Location = & $Pt 10 ($ry + 4)
        $cy2 = $ry + 14
        $optFast.Location = & $Pt 10 $cy2
        $optLock.Location = & $Pt 10 ($cy2 + 28)
        $optViews.Location = & $Pt 10 ($cy2 + 56)
        $optQos.Location = & $Pt 10 ($cy2 + 84)
        $optDsp.Location = & $Pt 10 ($cy2 + 112)
        $optAudioMmcss.Location = & $Pt 448 $cy2
        $optHead.Location = & $Pt 448 ($cy2 + 28)
        $optCard.Location = & $Pt 448 ($cy2 + 56)
        $optPq.Location = & $Pt 448 ($cy2 + 84)
        $optAutoRt.Location = & $Pt 448 ($cy2 + 112)
        $optPad.Location = & $Pt 10 ($cy2 + 142)
    }
    foreach ($t in @($optFast, $optCard, $optPq, $optHead, $optLock, $optViews, $optQos, $optAudioMmcss, $optDsp, $optAutoRt)) { $t.AutoEllipsis = $true; $t.MaximumSize = & $Sz 426 26 }

    # ================= navigation
    $script:pageIndex = if ($env:LNWZATH_OPEN_TAB -match '^[0-3]$') { [int]$env:LNWZATH_OPEN_TAB } else { 0 }
    $showPage = {
        $pages = @($pageMain, $pageGame, $pageAdv, $pageCpu)
        for ($i = 0; $i -lt 4; $i++) { $pages[$i].Visible = ($i -eq $script:pageIndex) }
        Set-Segment $navBtns $script:pageIndex
        if ($script:pageIndex -eq 1 -and -not $edGame.Loaded) { $form.Cursor = 'WaitCursor'; Import-Editor $edGame; $form.Cursor = 'Default' }
        if ($script:pageIndex -eq 2 -and -not $edAdv.Loaded) { $form.Cursor = 'WaitCursor'; Import-Editor $edAdv; $form.Cursor = 'Default' }
        if ($script:pageIndex -eq 3) { & $showVerdict }
    }
    foreach ($b in $navBtns) { $b.Add_Click({ param($s) $script:pageIndex = [int]$s.Tag; & $showPage }) }
    # Unsaved editor rows when the window closes (also on PLAY).
    $form.Add_FormClosing({ param($s, $e)
            $pending = 0; foreach ($ed in @($edGame, $edAdv)) { if ($ed.Loaded) { $pending += (Get-PendingChanges $ed).Count } }
            if ($pending -eq 0) { return }
            $a = [System.Windows.Forms.MessageBox]::Show($form, (T 'ed.close_ask' $pending), 'LnwZaTH', 'YesNoCancel', 'Question')
            if ($a -eq 'Cancel') { $e.Cancel = $true; $script:launch = $false; return }
            if ($a -eq 'Yes') { foreach ($ed in @($edGame, $edAdv)) { if ($ed.Loaded -and (Get-PendingChanges $ed).Count) { Save-Editor $ed } } }
        })
    # Folder changed: the editors follow (another title id may mean another file).
    $folderChanged = { foreach ($ed in @($edGame, $edAdv)) { $ed.Loaded = $false }; if ($script:pageIndex -in 1, 2) { & $showPage } }

    # ---------------- state + refresh
    $script:fpsIndex = [math]::Max(0, [array]::IndexOf($FpsChoices, $cfg['max_fps']))
    $script:modeIndex = if ($cfg['fps_mode'] -eq 'native') { 1 } else { 0 }
    $script:playSub = ''
    $refresh = {
        $ok = Test-GameDir $folder.Text
        if ($ok) { $gameStatus.Text = [string][char]0x2714 + '  ' + (T 'game.found' $GameExeName); $gameStatus.ForeColor = $Theme.Ok }
        elseif ($folder.Text) { $gameStatus.Text = [string][char]0x2716 + '  ' + (T 'game.not_found' $GameExeName); $gameStatus.ForeColor = $Theme.Bad }
        else { $gameStatus.Text = T 'game.choose' $GameExeName; $gameStatus.ForeColor = $Theme.Muted }
        $openLink.Enabled = [bool]$folder.Text
        # Runtime files these settings need (quick presence check, no hashing): missing -> the pre-flight
        # fetches them on PLAY (auto_runtimes); a file with a different hash -> warning only, never replaced.
        $rk = (Resolve-Preset $keys[$presetBox.SelectedIndex] $gpu $script:guard).Key
        $ups = Get-Upscaler $Presets[$rk] $gpu
        $rtMiss = @(); $rtBad = @()
        try {
            $cNow = @{}; foreach ($k in $cfg.Keys) { $cNow[$k] = $cfg[$k] }
            $cNow['preset'] = $keys[$presetBox.SelectedIndex]
            $cNow['max_fps'] = $FpsChoices[$script:fpsIndex]
            $cNow['fps_mode'] = if ($script:modeIndex -eq 1) { 'native' } else { 'framegen' }
            $cNow['frame_generation'] = $FrameGens[$fgBox.SelectedIndex]
            $cNow['cpu_assist'] = if ($script:assistAuto) { 'auto' } elseif ($tAssist.Checked) { 'on' } else { 'off' }
            $prepA = Get-IntendedPreparation $cNow $gpu $script:guard $Cpu
            $rtQ = @(Get-RuntimeQuickStatus -Ids @($prepA.Ids))
            $rtMiss = @($rtQ | Where-Object { $_.State -eq 'missing' } | ForEach-Object { $_.Title })
            $rtBad = @($rtQ | Where-Object { $_.State -eq 'mismatch' } | ForEach-Object { $_.Title })
        } catch { }
        if ($rtBad.Count -gt 0) { $fsrLabel.Text = T 'prep.adv_mismatch' ($rtBad -join ', '); $fsrLabel.ForeColor = $Theme.Warn }
        elseif ($rtMiss.Count -gt 0 -and [bool]$optAutoRt.Checked) { $fsrLabel.Text = T 'prep.adv_missing' ($rtMiss -join ', '); $fsrLabel.ForeColor = $Theme.Warn }
        elseif ($rtMiss.Count -gt 0) {
            if ($gpu.IsNvidia) { $fsrLabel.Text = T 'dlss.missing'; $fsrLabel.ForeColor = $Theme.Warn }
            else { $fsrLabel.Text = T 'fsr.missing'; $fsrLabel.ForeColor = $Theme.Warn }
        } else {
            $fsrLabel.Text = if ($gpu.IsNvidia) { T 'dlss.ready' } else { T 'fsr.ready' }
            $fsrLabel.ForeColor = $Theme.Ok
        }
        Set-Segment $fpsBtns $script:fpsIndex
        Set-Segment $modeBtns $script:modeIndex
        $mode = if ($script:modeIndex -eq 1) { 'native' } else { 'framegen' }
        $plan = Get-FpsPlan $FpsChoices[$script:fpsIndex] $mode $FrameGens[$fgBox.SelectedIndex] $cfg['fg_engine'] $rk ([string]$cfg['mfg_unlocker'] -ne 'off')
        $asCfg = @{ cpu_assist = $(if ($script:assistAuto) { 'auto' } elseif ($tAssist.Checked) { 'on' } else { 'off' }) }
        $asNow = Get-CpuAssist $asCfg $Cpu $gpu
        $asPlan = Get-AssistPlan $asNow $FpsChoices[$script:fpsIndex] $mode $FrameGens[$fgBox.SelectedIndex] $cfg['fg_engine'] $rk
        if ($asPlan) { $plan = $asPlan }
        $perfBox.Enabled = $tPerf.Checked
        Set-Segment $pmBtns $script:pmIndex
        $pmr = Resolve-PerfMode $ModeNames[$script:pmIndex]
        if ($asNow.Active -and $pmr.Mode -ne 'ps5-fidelity') { $pmr = @{ Mode = 'cpu-assist'; Reason = (T 'assist.reason'); SuggestFps = '' } }
        $pmReason.Text = $pmr.Reason
        $tip.SetToolTip($pmReason, $pmr.Reason)
        $pmApply.Enabled = [bool]$pmr.SuggestFps -and $FpsChoices[$script:fpsIndex] -ne $pmr.SuggestFps
        $pmApply.Tag = $pmr.SuggestFps
        $tip.SetToolTip($pmApply, $(if ($pmr.SuggestFps) { T 'tip.use_fps' $pmr.SuggestFps } else { T 'tip.use_fps_none' }))
        $planLabel.Text = [string][char]0x2192 + '  ' + $plan.Summary
        $planLabel.ForeColor = if ($plan.Experimental) { $Theme.Warn } else { $Theme.Ok }
        $tLift.Enabled = ($mode -eq 'native')
        $presetShort = $(if ($ups -eq 'dlss') { 'DLSS ' } else { 'FSR ' }) + ($Presets[$rk].Short -replace '^(DLSS|FSR) ', '')
        if ($keys[$presetBox.SelectedIndex] -eq 'auto') { $presetShort = (T ('preset.' + $rk)) + '  |  ' + $presetShort }
        $target = if ($FpsChoices[$script:fpsIndex] -eq 'unlimited') { T 'play.unlimited' } else { "$($FpsChoices[$script:fpsIndex]) FPS" }
        $script:playSub = '{0}  |  {1}  |  {2}' -f $target, $Resolutions[$resBox.SelectedIndex], $presetShort
        $exe = Find-Exe
        $play.Enabled = $ok -and [bool]$exe
        $statusText.Text = if (-not $exe) { T 'status.no_exe' }
        elseif (-not $ok) { T 'status.pick_folder' }
        elseif ($script:guard.Level -ne 'ok') { (T ('guard.level_' + $script:guard.Level)) + "`r`n" + (T 'status.ready' $plan.Summary) }
        else { (T 'status.ready' $plan.Summary) + "`r`n" + (T 'status.game' $folder.Text) }
        $statusText.ForeColor = if ($play.Enabled) { $Theme.Fg } else { $Theme.Warn }
        $play.Invalidate()
    }
    $setBadge = {
        $badge.Text = "$($gpu.Name)  |  $vram$hz`r`n$($Cpu.Name)`r`n" + (T 'hdr.cores_threads' $Cpu.Cores $Cpu.Threads) + "$ram  |  " + (T 'hdr.driver' $gpu.Driver)
    }
    $setCpuMore = {
        $autoText = @(); foreach ($k in $autoTune.Env.Keys) { $autoText += "$k=$($autoTune.Env[$k])" }
        $cpuMore.Text = T 'cpu.more' $Cpu.Cores $Cpu.Threads $Cpu.RamGB $(if (Get-CpuClassText $Cpu) { Get-CpuClassText $Cpu } else { T 'cpu.unknown' }) $(if ($autoText.Count) { $autoText -join ', ' } else { T 'cpu.engine_defaults' }) $gpu.Name $gpu.VramGB ([math]::Min($(if ($gpu.IsAmd) { 8 } else { 32 }), (Get-RamWorkerCap $Cpu.RamGB))) (Get-RamWorkerCap $Cpu.RamGB)
    }
    & $setCpuMore
    $applyLanguage = {
        foreach ($b in $script:LnwBindings) {
            if ($b.P -eq 'Items') {
                $sel = $b.C.SelectedIndex
                $b.C.Items.Clear()
                foreach ($k in $b.K) { [void]$b.C.Items.Add((T $k)) }
                if ($sel -ge 0 -and $sel -lt $b.C.Items.Count) { $b.C.SelectedIndex = $sel }
            } elseif ($b.P -eq 'Tip') {
                $b.Tip.SetToolTip($b.C, (T $b.K))
            } else {
                $b.C.($b.P) = if ($b.A -and $b.A.Count) { T $b.K @($b.A) } else { T $b.K }
                if ($b.Help) { $b.C.($b.P) = Add-HelpNote ([string]$b.C.($b.P)) $b.Help }
            }
        }
        & $setBadge
        & $setCpuMore
        & $relayoutOpt
        & $refresh
        & $showVerdict
        foreach ($ed in @($edGame, $edAdv)) { if ($ed -and $ed.Loaded) { Import-Editor $ed } }
        $form.Invalidate($true)
    }
    $script:langBusy = $false
    foreach ($b in $fpsBtns) { $b.Add_Click({ param($s) $script:fpsIndex = [int]$s.Tag; & $refresh }) }
    foreach ($b in $modeBtns) { $b.Add_Click({ param($s) $script:modeIndex = [int]$s.Tag; & $refresh }) }
    foreach ($cb in @($presetBox, $resBox, $fgBox)) { $cb.Add_SelectedIndexChanged({ & $refresh }) }
    $tPerf.Add_CheckedChanged({ & $refresh })
    foreach ($b in $pmBtns) { $b.Add_Click({ param($s) $script:pmIndex = [int]$s.Tag; & $refresh }) }
    $pmApply.Add_Click({ param($s) if ($s.Tag) { $script:fpsIndex = [array]::IndexOf($FpsChoices, [string]$s.Tag); $script:modeIndex = 0; & $refresh } })
    $openLogs.Add_Click({
            $d = Join-Path $Root 'logs\perf'; if (-not (Test-Path -LiteralPath $d)) { $d = Join-Path $Root 'logs' }
            if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
            Start-Process explorer.exe -ArgumentList ('"' + $d + '"') })
    $analyzeBtn.Add_Click({
            $form.Cursor = 'WaitCursor'
            $text = (Invoke-Analyzer (Get-LastSession)) -join "`r`n"
            $form.Cursor = 'Default'
            $dlg = New-Object System.Windows.Forms.Form
            $dlg.Text = T 'an.dialog_title'; $dlg.ClientSize = & $Sz 760 520; $dlg.StartPosition = 'CenterParent'; $dlg.BackColor = $Theme.Bg
            $dlg.Add_HandleCreated({ try { [LnwDwm]::Dark($dlg.Handle) } catch { } })
            $box = New-Object System.Windows.Forms.TextBox
            $box.Multiline = $true; $box.ReadOnly = $true; $box.ScrollBars = 'Vertical'; $box.Dock = 'Fill'; $box.WordWrap = $true
            $box.BackColor = $Theme.Card; $box.ForeColor = $Theme.Fg; $box.BorderStyle = 'None'; $box.Font = New-Object System.Drawing.Font($(if ((Get-LnwLanguage) -eq 'th') { Get-LnwFontFamily } else { 'Consolas' }), 10)
            $box.Text = $text; $dlg.Controls.Add($box); $box.Select(0, 0)
            [void]$dlg.ShowDialog($form)
            & $showVerdict })
    $browse.Add_Click({ $sel = Select-GameFolder $folder.Text; if ($sel) { $folder.Text = $sel; & $refresh; & $folderChanged } })
    $importBtn.Add_Click({
            $sel = Show-ImportGame $form $folder.Text
            if ($sel) { $folder.Text = $sel; & $refresh; & $folderChanged }
        })
    $openLink.Add_LinkClicked({ if (Test-Path -LiteralPath $folder.Text) { Start-Process explorer.exe -ArgumentList ('"' + $folder.Text + '"') } })
    $script:launch = $false
    $play.Add_Click({ $script:launch = $true; $form.Close() })
    & $refresh
    & $showPage
    & $showVerdict
    Set-FitToScreen $form
    [void]$form.ShowDialog($owner)

    $cfg['game_dir'] = $folder.Text
    $cfg['preset'] = $keys[$presetBox.SelectedIndex]
    $cfg['resolution'] = $Resolutions[$resBox.SelectedIndex]
    $cfg['max_fps'] = $FpsChoices[$script:fpsIndex]
    $cfg['fps_mode'] = if ($script:modeIndex -eq 1) { 'native' } else { 'framegen' }
    $cfg['frame_generation'] = $FrameGens[$fgBox.SelectedIndex]
    $cfg['antilag2'] = if ($tAnti.Checked) { '1' } else { '0' }
    $cfg['reflex'] = $reflexChoices[[math]::Max(0, $reflexBox.SelectedIndex)]
    $cfg['no_tearing'] = if ($tNoTear.Checked) { '1' } else { '0' }
    $cfg['even_pacing'] = if ($tPace.Checked) { '1' } else { '0' }
    $cfg['skip_intro'] = if ($tIntro.Checked) { '1' } else { '0' }
    $cfg['display_mode'] = if ($tBorder.Checked) { 'borderless' } else { 'windowed' }
    $cfg['clear_cache_on_change'] = if ($tCache.Checked) { '1' } else { '0' }
    $cfg['lift_30fps'] = if ($tLift.Checked) { '1' } else { '0' }
    $cfg['cpu_assist'] = if ($script:assistAuto) { 'auto' } elseif ($tAssist.Checked) { 'on' } else { 'off' }
    $cfg['perf_log'] = if (-not $tPerf.Checked) { 'off' } elseif ($perfBox.SelectedIndex -eq 1) { 'detailed' } else { 'light' }
    $cfg['perf_mode'] = $ModeNames[$script:pmIndex]
    $cfg['compile_workers'] = $wList[$optWorkers.SelectedIndex]
    $cfg['cpu_priority'] = $pList[$optPrio.SelectedIndex]
    $cfg['cpu_cores'] = $kList[$optCores.SelectedIndex]
    $cfg['play_workers'] = $yList[$optPlay.SelectedIndex]
    $cfg['card_times'] = if ($optCard.Checked) { '1' } else { '0' }
    $cfg['present_queue'] = if ($optPq.Checked) { '1' } else { '0' }
    $cfg['list_lock'] = if ($optLock.Checked) { $(if ($cfg['list_lock'] -eq 'light') { 'light' } else { 'auto' }) } else { 'std' }
    $cfg['view_cache'] = if ($optViews.Checked) { $(if ($cfg['view_cache'] -eq 'on') { 'on' } else { 'auto' }) } else { 'off' }
    $cfg['thread_qos'] = if ($optQos.Checked) { '1' } else { '0' }
    $cfg['audio_mmcss'] = if ($optAudioMmcss.Checked) { '1' } else { '0' }
    $cfg['dsp_reverb'] = if ($optDsp.Checked) { 'on' } else { 'auto' }
    $cfg['auto_runtimes'] = if ($optAutoRt.Checked) { '1' } else { '0' }
    $cfg['gpu_headroom'] = if ($optHead.Checked) { 'auto' } else { 'off' }
    $cfg['dstorage_workers'] = $dList[$optDs.SelectedIndex]
    $cfg['fast_first_compile'] = if ($optFast.Checked) { '1' } else { '0' }
    # A manual change of anything the experience derives makes the main screen 'Custom'.
    $changed = $false; foreach ($k in $expBefore.Keys) { if ($k -ne 'game_dir' -and [string]$cfg[$k] -ne $expBefore[$k]) { $changed = $true } }
    if ($changed -and $cfg['experience'] -ne 'custom') { $cfg['experience'] = 'custom' }
    Save-Ini $cfg
    $script:LnwBindings = $savedBindings
}

# Main screen (round 7): the game folder, ONE choice of experience, and PLAY. Everything else is
# behind Advanced. Returns $true to start the game.
function Show-Launcher($cfg, $gpu) {
    if ($env:LNWZATH_FORCE_WINFORMS -ne '1' -and (Get-Command Show-WpfLauncher -ErrorAction SilentlyContinue)) {
        return (Show-WpfLauncher $cfg $gpu)
    }
    Initialize-LnwUi
    $script:guard = Get-HardwareGuard $gpu $Cpu
    $script:recommended = Get-RecommendedExperience $gpu $script:guard
    if ($cfg['experience'] -notin ($Experiences + 'custom')) { Set-Experience $cfg $script:recommended $gpu $script:guard }
    # Round 10: the last analysed session moves the spare-GPU picture step (once per session).
    if ((Update-HeadroomStep $cfg $gpu $script:guard $Cpu).Changed) { Save-Ini $cfg }
    $script:heapLow = $false
    $dot = [string][char]0x00B7

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'LnwZaTH'; $form.AutoScaleMode = 'None'; $form.ClientSize = & $Sz 860 600; $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false; $form.BackColor = $Theme.Bg; $form.ForeColor = $Theme.Fg; $form.Font = $Fonts.Ui
    if ($script:LnwIcon) { $form.Icon = $script:LnwIcon; $form.ShowIcon = $true }
    $form.Add_HandleCreated({ param($win) try { [LnwDwm]::Dark($win.Handle) } catch { } })

    # ---------------- header: name, one-line subtitle, TH / EN
    $header = New-Object System.Windows.Forms.Panel
    $header.Location = & $Pt 0 0; $header.Size = & $Sz 860 78; $header.BackColor = $Theme.Status
    $header.Add_Paint({ param($ctl, $ev)
            $br = New-Object System.Drawing.SolidBrush($Theme.Accent)
            $ev.Graphics.FillRectangle($br, 0, $ctl.Height - [int](2 * $script:UiK), $ctl.Width, [int](2 * $script:UiK)); $br.Dispose() })
    $form.Controls.Add($header)
    $logo = New-Label $header 26 12 300 40 $Fonts.Logo $Theme.Fg; $logo.Text = 'LnwZaTH'
    $sub = New-Label $header 29 50 600 20 $Fonts.Small $Theme.Muted; [void](Set-T $sub 'Text' 'main.subtitle')
    $langTh = New-FlatButton $header 'TH' 742 22 46 30; $langEn = New-FlatButton $header 'EN' 792 22 46 30
    foreach ($b in @($langTh, $langEn)) { $b.Font = $Fonts.Cap }

    # ---------------- this PC + health
    $pcLine = New-Label $form 28 92 804 20 $Fonts.Small $Theme.Muted
    $health = New-Object System.Windows.Forms.Panel; $health.Location = & $Pt 28 116; $health.Size = & $Sz 804 46; $health.BackColor = $Theme.Card
    $form.Controls.Add($health)
    $health.Add_Paint({ param($ctl, $ev)
            $g = $ev.Graphics; $g.SmoothingMode = 'AntiAlias'
            $col = switch ($script:healthState) { 'ok' { $Theme.Ok } 'fail' { $Theme.Bad } default { $Theme.Warn } }
            $br = New-Object System.Drawing.SolidBrush($col)
            $g.FillRectangle($br, 0, 0, [int](3 * $script:UiK), $ctl.Height)
            $d = [int](10 * $script:UiK); $g.FillEllipse($br, [int](16 * $script:UiK), [int](($ctl.Height - $d) / 2), $d, $d); $br.Dispose() })
    $healthText = New-Label $health 36 0 600 46 $Fonts.Ui $Theme.Fg; $healthText.TextAlign = 'MiddleLeft'
    $healthBtn = New-FlatButton $health '' 640 8 152 30; $healthBtn.Font = $Fonts.Small

    # ---------------- 1: game folder
    $cap1 = New-Label $form 28 176 804 22 $Fonts.H2 $Theme.Fg; [void](Set-T $cap1 'Text' 'main.step_folder')
    $fCard = New-Object System.Windows.Forms.Panel; $fCard.Location = & $Pt 28 200; $fCard.Size = & $Sz 804 76; $fCard.BackColor = $Theme.Card
    $form.Controls.Add($fCard)
    $folderPath = New-Label $fCard 20 12 570 24 $Fonts.Ui $Theme.Fg; $folderPath.AutoEllipsis = $true
    $folderState = New-Label $fCard 20 40 570 22 $Fonts.Small $Theme.Muted
    $pickBtn = New-FlatButton $fCard '' 604 18 184 40; $pickBtn.Font = $Fonts.Seg
    $pickBtn.FlatAppearance.BorderColor = $Theme.Accent; $pickBtn.ForeColor = $Theme.Fg

    # ---------------- 2: one experience
    $cap2 = New-Label $form 28 292 804 22 $Fonts.H2 $Theme.Fg; [void](Set-T $cap2 'Text' 'main.step_experience')
    $cards = @()
    for ($i = 0; $i -lt 3; $i++) {
        # A Button (not a Panel): it takes the keyboard (Tab, Enter, Space) and screen readers; Paint draws the card.
        $pn = New-Object System.Windows.Forms.Button; $pn.FlatStyle = 'Flat'; $pn.FlatAppearance.BorderSize = 0; $pn.UseVisualStyleBackColor = $false; $pn.Text = ''
        $pn.Location = & $Pt (28 + $i * 274) 316; $pn.Size = & $Sz 256 140; $pn.Cursor = 'Hand'; $pn.Tag = $null
        $pn.BackColor = $Theme.Card
        $pn.Add_Paint({ param($ctl, $ev)
                $gr = $ctl.Tag; if (-not $gr) { return }
                $k = $script:UiK; $g = $ev.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
                $on = ($cfg['experience'] -in $gr.Exps); $hover = ($script:hoverCard -and $script:hoverCard -eq $gr)
                $bg = if ($on) { $Theme.Sel } elseif ($hover) { $Theme.CardHi } else { $Theme.Card }
                $br = New-Object System.Drawing.SolidBrush($bg); $g.FillRectangle($br, $ctl.ClientRectangle); $br.Dispose()
                $pw = if ($on) { [single](2 * $k) } else { [single]1 }
                $pen = New-Object System.Drawing.Pen($(if ($on) { $Theme.Accent } else { $Theme.Line }), $pw)
                $g.DrawRectangle($pen, [int]($pw / 2), [int]($pw / 2), $ctl.Width - [int]$pw, $ctl.Height - [int]$pw); $pen.Dispose()
                if ($ctl.Focused -and $ctl.ShowFocusCues) { $fp = New-Object System.Drawing.Pen($Theme.Accent2, [single]1); $fp.DashStyle = 'Dot'; $g.DrawRectangle($fp, [int](5 * $k), [int](5 * $k), $ctl.Width - [int](11 * $k), $ctl.Height - [int](11 * $k)); $fp.Dispose() }
                $flags = [System.Windows.Forms.TextFormatFlags]'Left, WordBreak, NoPrefix, EndEllipsis'
                if ($script:expGroups.Count -eq 1) {
                    # One card for this PC: wide, centred text block, a check mark, the reason.
                    $pillTxt = if ($gr.Locked) { T 'exp.locked' } else { T 'exp.recommended' }
                    $pillSize = [System.Windows.Forms.TextRenderer]::MeasureText($pillTxt, $Fonts.Tiny)
                    $pr = New-Object System.Drawing.Rectangle(($ctl.Width - $pillSize.Width - [int](28 * $k)), [int](12 * $k), ($pillSize.Width + [int](12 * $k)), ($pillSize.Height + [int](4 * $k)))
                    $bx = [int](24 * $k); $by = [int](20 * $k); $bs = [int](26 * $k)
                    $br = New-Object System.Drawing.SolidBrush($Theme.Accent); $g.FillEllipse($br, $bx, $by, $bs, $bs); $br.Dispose()
                    $pen = New-Object System.Drawing.Pen($Theme.AccentFg, [single](2.2 * $k))
                    $g.DrawLines($pen, @((New-Object System.Drawing.Point(($bx + [int](7 * $k)), ($by + [int](13 * $k)))), (New-Object System.Drawing.Point(($bx + [int](11 * $k)), ($by + [int](17 * $k)))), (New-Object System.Drawing.Point(($bx + [int](19 * $k)), ($by + [int](9 * $k)))))); $pen.Dispose()
                    $tx = [int](64 * $k); $tw = $ctl.Width - $tx - [int](24 * $k)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, (T $gr.Title), $Fonts.CardTitle, (New-Object System.Drawing.Rectangle($tx, [int](16 * $k), ($tw - $pillSize.Width - [int](20 * $k)), [int](30 * $k))), $Theme.Fg, $flags)
                    $br = New-Object System.Drawing.SolidBrush($Theme.Accent); $g.FillRectangle($br, $pr); $br.Dispose()
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $pillTxt, $Fonts.Tiny, $pr, $Theme.AccentFg, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix')
                    if ($gr.Reason) { [System.Windows.Forms.TextRenderer]::DrawText($g, (T $gr.Reason $gpu.Name), $Fonts.Small, (New-Object System.Drawing.Rectangle($tx, [int](50 * $k), $tw, [int](36 * $k))), $Theme.Muted, $flags) }
                    $sm = $script:expSummary[$gr.Exp]
                    if ($sm) { [System.Windows.Forms.TextRenderer]::DrawText($g, "$($sm.Line1)    $dot    $($sm.Line2)", $Fonts.Seg, (New-Object System.Drawing.Rectangle($tx, [int](92 * $k), $tw, [int](26 * $k))), $Theme.Fg, $flags) }
                    return
                }
                # radio mark
                $r = [int](14 * $k); $rx = [int](16 * $k); $ry = [int](17 * $k)
                $pen = New-Object System.Drawing.Pen($(if ($on) { $Theme.Accent } else { $Theme.Muted }), [single](1.5 * $k)); $g.DrawEllipse($pen, $rx, $ry, $r, $r); $pen.Dispose()
                if ($on) { $br = New-Object System.Drawing.SolidBrush($Theme.Accent); $g.FillEllipse($br, $rx + [int](3.5 * $k), $ry + [int](3.5 * $k), $r - [int](7 * $k), $r - [int](7 * $k)); $br.Dispose() }
                [System.Windows.Forms.TextRenderer]::DrawText($g, (T $gr.Title), $Fonts.CardTitle, (New-Object System.Drawing.Rectangle([int](38 * $k), [int](10 * $k), [int](210 * $k), [int](28 * $k))), $Theme.Fg, $flags)
                [System.Windows.Forms.TextRenderer]::DrawText($g, (T $gr.Desc), $Fonts.Small, (New-Object System.Drawing.Rectangle([int](16 * $k), [int](42 * $k), [int](226 * $k), [int](40 * $k))), $Theme.Muted, $flags)
                $sm = $script:expSummary[$gr.Exp]
                if ($sm) {
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $sm.Line1, $Fonts.Small, (New-Object System.Drawing.Rectangle([int](16 * $k), [int](86 * $k), [int](226 * $k), [int](20 * $k))), $(if ($on) { $Theme.Fg } else { $Theme.Muted }), $flags)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $sm.Line2, $Fonts.Small, (New-Object System.Drawing.Rectangle([int](16 * $k), [int](106 * $k), [int](226 * $k), [int](20 * $k))), $(if ($on) { $Theme.Fg } else { $Theme.Muted }), $flags)
                }
                if ($gr.Rec) {
                    $txt = T 'exp.recommended'
                    $pillSize = [System.Windows.Forms.TextRenderer]::MeasureText($txt, $Fonts.Tiny)
                    $pr = New-Object System.Drawing.Rectangle(($ctl.Width - $pillSize.Width - [int](22 * $k)), [int](8 * $k), ($pillSize.Width + [int](12 * $k)), ($pillSize.Height + [int](4 * $k)))
                    $br = New-Object System.Drawing.SolidBrush($Theme.Accent); $g.FillRectangle($br, $pr); $br.Dispose()
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $txt, $Fonts.Tiny, $pr, $Theme.AccentFg, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix')
                }
            })
        $pn.Add_MouseEnter({ param($ctl) $script:hoverCard = $ctl.Tag; $ctl.Invalidate() })
        $pn.Add_MouseLeave({ param($ctl) $script:hoverCard = $null; $ctl.Invalidate() })
        $pn.Add_Click({ param($ctl)
                $gr = $ctl.Tag; if (-not $gr) { return }
                Set-Experience $cfg ([string]$gr.Exp) $gpu $script:guard
                try { Save-Ini $cfg } catch { }
                & $refreshMain })
        $form.Controls.Add($pn); $cards += $pn
    }
    $customNote = New-Label $form 28 460 804 18 $Fonts.Small $Theme.Warn

    # ---------------- PLAY
    $play = New-Object System.Windows.Forms.Button
    $play.Location = & $Pt 28 482; $play.Size = & $Sz 804 62; $play.FlatStyle = 'Flat'; $play.FlatAppearance.BorderSize = 0
    $play.Cursor = 'Hand'; $play.Text = ''; $play.UseVisualStyleBackColor = $false; $play.BackColor = $Theme.Accent
    $play.Add_Paint({ param($ctl, $ev)
            $g = $ev.Graphics; $g.TextRenderingHint = 'ClearTypeGridFit'; $k = $script:UiK
            $col = if ($ctl.Enabled) { $Theme.Accent } else { $Theme.Disabled }
            $br = New-Object System.Drawing.SolidBrush($col); $g.FillRectangle($br, $ctl.ClientRectangle); $br.Dispose()
            $flags = [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix'
            $ink = if ($ctl.Enabled) { $Theme.AccentFg } else { $Theme.DisabledText }
            $inkSub = if ($ctl.Enabled) { [System.Drawing.Color]::FromArgb(70, 34, 8) } else { $Theme.DisabledText }
            [System.Windows.Forms.TextRenderer]::DrawText($g, ([string][char]0x25B6 + '  ' + (T 'play.text')), $Fonts.Play, (New-Object System.Drawing.Rectangle(0, [int](4 * $k), $ctl.Width, [int](34 * $k))), $ink, $flags)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $script:playSub, $Fonts.PlaySub, (New-Object System.Drawing.Rectangle(0, [int](36 * $k), $ctl.Width, [int](22 * $k))), $inkSub, $flags)
        })
    $form.Controls.Add($play); $form.AcceptButton = $play

    # ---------------- footer: Advanced + in-game keys
    $advBtn = New-FlatButton $form '' 28 556 170 32; [void](Set-T $advBtn 'Text' 'main.advanced')
    $keysHint = New-Label $form 330 562 502 22 $Fonts.Small $Theme.Muted; $keysHint.TextAlign = 'MiddleRight'; [void](Set-T $keysHint 'Text' 'hint.keys')

    # ---------------- state
    $refreshMain = {
        $sk = if ((Get-LnwLanguage) -eq 'th') { 0 } else { 1 }
        foreach ($i in 0, 1) { $b = @($langTh, $langEn)[$i]; $b.BackColor = if ($i -eq $sk) { $Theme.Accent } else { $Theme.Field }; $b.ForeColor = if ($i -eq $sk) { $Theme.AccentFg } else { $Theme.Fg }; $b.FlatAppearance.BorderColor = if ($i -eq $sk) { $Theme.Accent } else { $Theme.Line } }
        $ramT = if ($Cpu.RamGB) { "$($Cpu.RamGB) GB RAM" } else { '' }
        $vramT = if ($gpu.VramGB) { " $($gpu.VramGB) GB" } else { '' }
        $pcLine.Text = (T 'main.pc') + "  $($gpu.Name)$vramT  $dot  $($Cpu.Name) ($($Cpu.Cores)C/$($Cpu.Threads)T)  $dot  $ramT"
        # Game folder
        $gd = [string]$cfg['game_dir']
        $okGame = Test-GameDir $gd
        if ($gd) { $folderPath.Text = $gd } else { $folderPath.Text = T 'main.no_folder' }
        $folderPath.ForeColor = if ($gd) { $Theme.Fg } else { $Theme.Muted }
        if ($okGame) { $folderState.Text = [string][char]0x2714 + '  ' + (T 'game.found' $GameExeName); $folderState.ForeColor = $Theme.Ok }
        elseif ($gd) { $folderState.Text = [string][char]0x2716 + '  ' + (T 'game.not_found' $GameExeName); $folderState.ForeColor = $Theme.Bad }
        else { $folderState.Text = T 'game.choose' $GameExeName; $folderState.ForeColor = $Theme.Muted }
        $pickBtn.Text = if ($gd) { T 'main.change_folder' } else { T 'main.pick_folder' }
        # Experiences
        $script:expSummary = @{}
        foreach ($x in $Experiences) { try { $script:expSummary[$x] = Get-ExperienceSummary $x $cfg $gpu $script:guard $Cpu } catch { } }
        $custom = ($cfg['experience'] -eq 'custom')
        if ($custom) { $customNote.Text = T 'main.custom_note'; $customNote.ForeColor = $Theme.Warn }
        elseif ($bnLine = Get-BottleneckLine $cfg $gpu $script:guard $Cpu) { $customNote.Text = $bnLine; $customNote.ForeColor = $Theme.Accent2 }
        elseif ($script:guard.CpuLimited) { $customNote.Text = T 'main.cpu_limited'; $customNote.ForeColor = $Theme.Muted }
        else { $customNote.Text = '' }
        # Cards: only the ones that run differently on this PC; laid out evenly.
        $script:expGroups = @(Get-ExperienceGroups $cfg $gpu $script:guard $Cpu)
        $nG = $script:expGroups.Count
        $cw = switch ($nG) { 1 { 804 } 2 { 394 } default { 256 } }
        $gap = switch ($nG) { 2 { 16 } default { 18 } }
        # A saved choice that merged into another card: keep it, shown as that card.
        if ($cfg['experience'] -in $Experiences) { foreach ($gr in $script:expGroups) { if ($cfg['experience'] -in $gr.Exps -and $cfg['experience'] -ne $gr.Exp) { $cfg['experience'] = $gr.Exp } } }
        if ($nG -eq 1 -and $cfg['experience'] -ne 'custom' -and $cfg['experience'] -ne $script:expGroups[0].Exp) { Set-Experience $cfg $script:expGroups[0].Exp $gpu $script:guard }
        for ($i = 0; $i -lt 3; $i++) {
            $pn = $cards[$i]
            if ($i -lt $nG) {
                $gr = $script:expGroups[$i]; $pn.Tag = $gr; $pn.Visible = $true
                $pn.Location = & $Pt (28 + $i * ($cw + $gap)) 316; $pn.Size = & $Sz $cw 140
                $pn.AccessibleName = T $gr.Title; $pn.Cursor = if ($nG -eq 1) { 'Default' } else { 'Hand' }
            } else { $pn.Tag = $null; $pn.Visible = $false }
            $pn.Invalidate()
        }
        $cap2Key = if ($nG -eq 1) { 'main.step_experience_one' } else { 'main.step_experience' }
        if ($cap2.Text -ne (T $cap2Key)) { $cap2.Text = T $cap2Key }
        # Health: the one most important thing, in plain words, with a fix where there is one.
        $exe = Find-Exe
        $script:healthFix = 'pccheck'
        if (-not $exe) { $script:healthState = 'fail'; $healthText.Text = T 'health.no_exe' }
        elseif ($script:guard.Level -eq 'unsupported') { $script:healthState = 'fail'; $healthText.Text = T 'health.unsupported' $gpu.Name }
        elseif ($script:guard.Level -ne 'ok') { $script:healthState = 'warn'; $healthText.Text = T 'health.weak' }
        elseif (-not $okGame) { $script:healthState = 'warn'; $healthText.Text = T 'health.no_game'; $script:healthFix = 'folder' }
        elseif ($script:heapLow) { $script:healthState = 'warn'; $healthText.Text = T 'health.heap' (Get-NvHeapWanted $gpu); $script:healthFix = 'heap' }
        elseif ($gpu.IsNvidia -and -not (Test-DlssDll)) { $script:healthState = 'warn'; $healthText.Text = T 'health.no_dlss' }
        elseif (-not $gpu.IsNvidia -and -not (Test-FsrDlls)) { $script:healthState = 'warn'; $healthText.Text = T 'health.no_fsr' }
        else { $script:healthState = 'ok'; $healthText.Text = T 'health.ok' }
        $healthBtn.Text = switch ($script:healthFix) { 'folder' { T 'main.pick_folder' } 'heap' { T 'health.fix_heap' } default { T 'btn.pc_check' } }
        $healthBtn.ForeColor = if ($script:healthState -eq 'ok') { $Theme.Fg } else { $Theme.Accent2 }
        $health.Invalidate()
        # PLAY
        $play.Enabled = $okGame -and [bool]$exe
        $cur = if ($custom) { Get-ExperienceSummary 'custom' $cfg $gpu $script:guard $Cpu } else { $script:expSummary[$cfg['experience']] }
        $script:playSub = if (-not $exe) { T 'status.no_exe' } elseif (-not $okGame) { T 'status.pick_folder' } elseif ($cur) { "$($cur.Line1)  $dot  $($cur.Line2)" } else { '' }
        $play.Invalidate()
    }
    $pickFolder = {
        $sel = Show-ImportGame $form ([string]$cfg['game_dir'])
        if ($sel) { $cfg['game_dir'] = $sel; try { Save-Ini $cfg } catch { } }
        & $refreshMain
    }
    $pickBtn.Add_Click({ & $pickFolder })
    $healthBtn.Add_Click({
            switch ($script:healthFix) {
                'folder' { & $pickFolder }
                'heap' {
                    $exe = Find-Exe
                    if ($exe) {
                        $ok = Set-NvShaderHeap $exe ([int](Get-NvHeapWanted $gpu))
                        if ($ok) { $script:heapLow = $false }
                        [void][System.Windows.Forms.MessageBox]::Show($(if ($ok) { T 'pc.heap_done' (Get-NvHeapWanted $gpu) } else { T 'pc.heap_failed' (Get-NvHeapWanted $gpu) $exe }), 'LnwZaTH', 'OK', $(if ($ok) { 'Information' } else { 'Warning' }))
                    }
                    & $refreshMain
                }
                default { if (Show-PcCheck $form ([string]$cfg['game_dir'])) { $script:heapLow = $false }; & $refreshMain }
            }
        })
    $setLang = { param($l)
        if ($l -eq (Get-LnwLanguage)) { return }
        [void](Set-LnwLanguage $l); $cfg['language'] = $l; try { Save-Ini $cfg } catch { }
        Update-Bindings; & $refreshMain; $form.Invalidate($true)
    }
    $langTh.Add_Click({ & $setLang 'th' })
    $langEn.Add_Click({ & $setLang 'en' })
    $advBtn.Add_Click({
            $form.Cursor = 'WaitCursor'
            try { Show-Advanced $cfg $gpu $form } finally { $form.Cursor = 'Default' }
            & $refreshMain
        })
    $script:launch = $false
    $play.Add_Click({ if ($play.Enabled) { $script:launch = $true; $form.Close() } })
    $form.Add_Shown({
            # Weak or unsupported PC: one clear message (Thai / English) per card, then the window works as usual.
            $sig = '{0}|{1}|{2}' -f $script:guard.Level, $gpu.Name, $Cpu.RamGB
            if ($script:guard.Level -ne 'ok' -and $cfg['guard_seen'] -ne $sig) {
                $icon = if ($script:guard.Level -eq 'unsupported') { 'Warning' } else { 'Information' }
                [void][System.Windows.Forms.MessageBox]::Show($form, ((T ('guard.level_' + $script:guard.Level)) + "`r`n`r`n" + (Format-GuardText $script:guard) + "`r`n`r`n" + (T 'guard.tip')), 'LnwZaTH', 'OK', $icon)
                $cfg['guard_seen'] = $sig; try { Save-Ini $cfg } catch { }
            }
            # Round 8: ask once which graphics card brand's settings to show (the detected one preselected).
            if ($cfg['gpu_vendor'] -notin 'nvidia', 'amd', 'common') {
                $pick = Show-VendorPick $form $cfg $gpu
                $cfg['gpu_vendor'] = if ($pick -in 'nvidia', 'amd', 'common') { $pick } else { Get-SettingsVendor $cfg $gpu }
                try { Save-Ini $cfg } catch { }
            }
            # NVIDIA shader heap (read-only check; it runs the engine once, so after the window shows).
            if ($gpu.IsNvidia -and $cfg['nv_heap_check'] -ne '0') {
                $exe = Find-Exe
                if ($exe) {
                    $form.Cursor = 'WaitCursor'
                    try { $h = Get-NvShaderHeap $exe; $script:heapLow = [bool]($h.Known -and $h.MB -lt (Get-NvHeapWanted $gpu)) } catch { }
                    $form.Cursor = 'Default'
                    & $refreshMain
                }
            }
        })
    & $refreshMain
    Set-FitToScreen $form
    [void]$form.ShowDialog()
    Save-Ini $cfg
    return $script:launch
}

# ================================================================ main
$firstRun = -not (Test-Path -LiteralPath $IniPath)
$cfg = Read-Ini
# Self-update is opt-in (auto_update=on in the ini, or -AutoUpdate) and never runs for tool commands.
$toolCmd = [bool]($PerfStatus -or $PerfBackup -or $PerfRollback -or $PerfRestoreIni -or $PerfResetSafeMode -or $PerfBaseline -or $ExportSettings -or $ImportSettings -or $ExportDiagnostics -or $OfflineUpdate -or $PerfBudget -or $PerfAnalyzeFrames -or $PerfCommunity -or $PerfApplyCommunity -or $PerfCalibrate -or $SysChecklist -or $ScanGame)
if (-not $toolCmd -and -not $NoAutoUpdate -and ($cfg['auto_update'] -eq 'on' -or $AutoUpdate)) {
    try {
        if (Get-Command Invoke-LnwZaTHAutoUpdate -ErrorAction SilentlyContinue) {
            $updArgs = @()
            foreach ($uk in $PSBoundParameters.Keys) {
                $uv = $PSBoundParameters[$uk]
                if ($uv -is [switch]) { if ($uv.IsPresent) { $updArgs += ('-' + $uk) } }
                elseif ($uv -is [array]) { $updArgs += ('-' + $uk); $updArgs += (($uv | ForEach-Object { [string]$_ }) -join ',') }
                else { $updArgs += ('-' + $uk); $updArgs += [string]$uv }
            }
            if ((Invoke-LnwZaTHAutoUpdate -Root $Root -AutoUpdate -NoAutoUpdate:$NoAutoUpdate -LauncherArgs $updArgs) -eq 'restart') { exit 0 }
        }
    } catch { }
}
if ($Language) { $cfg['language'] = $Language }
[void](Set-LnwLanguage $cfg['language'])
$cfg['language'] = Get-LnwLanguage
$gpu = Get-GpuInfo
# Round 8 follow-up: Get-FpsPlan reads $script:gpu for the card's frame-generation rules
# (NVIDIA RTX 40/50 vs RTX 20/30 vs AMD). It was never set, so every card got the AMD plan.
$script:gpu = $gpu
$Cpu = Get-CpuInfo
# First start: 'auto' picks the preset for this PC (RTX 4070 12 GB, AMD 16 GB, 8 GB, low-end).
if ($firstRun) { $cfg['preset'] = 'auto' }
# Round 7: one experience (smooth / balanced / quality) derives every launcher setting from this
# PC, again at every start (a new card or driver is picked up); 'custom' keeps the saved values.
$script:guard = Get-HardwareGuard $gpu $Cpu
if ($cfg['experience'] -notin ($Experiences + 'custom')) { $cfg['experience'] = Get-RecommendedExperience $gpu $script:guard }
if ($cfg['experience'] -in $Experiences) { Set-Experience $cfg $cfg['experience'] $gpu $script:guard }
if ($GameDir) { $cfg['game_dir'] = $GameDir.TrimEnd('\') }
if ($Preset) { $cfg['preset'] = Convert-LegacyPreset $Preset }
if ($Resolution) { $cfg['resolution'] = $Resolution }
if ($MaxFps) { $cfg['max_fps'] = $MaxFps }
if ($FpsMode) { $cfg['fps_mode'] = $FpsMode }
if ($FrameGen) { $cfg['frame_generation'] = $FrameGen }
if ($PerfLog) { $cfg['perf_log'] = $PerfLog }
if ($PerfMode) { $cfg['perf_mode'] = $PerfMode }

# ---- P0/P1 performance commands. Each one prints its result and exits.
$script:LnwPerfAbSet = @($PerfSet)
$script:LnwShaDiskEnabled = ([string]$cfg['sha_cache_enabled'] -ne 'off')
if ($PerfRestoreIni -or $PerfRollback -or $PerfBackup -or $PerfResetSafeMode -or $PerfStatus -or $PerfBaseline) {
    try {
        if ($PerfBackup) {
            $bk = Backup-LnwIni $IniPath 20 'manual'
            if ($bk) { Write-Host ('[perf] ini backup: ' + $bk) } else { Write-Host '[perf] no LnwZaTH.ini yet, nothing to back up' }
        }
        if ($PerfRestoreIni) {
            $which = if ($PerfRestoreIni -eq 'latest') { '' } else { $PerfRestoreIni }
            $rs = Restore-LnwIni $IniPath $which
            if ($rs.Ok) { Write-Host ('[perf] ini restored from ' + $rs.Backup) } else { Write-Host ('[perf] ini restore failed: ' + $rs.Why) -ForegroundColor Yellow; exit 1 }
        }
        if ($PerfRollback) {
            $rb = Restore-LnwPerfChanges -why 'manual-rollback'
            Write-Host ('[perf] rollback: restored {0}, failed {1}, left {2}' -f $rb.Restored, $rb.Failed, $rb.Left)
        }
        if ($PerfResetSafeMode) {
            [void](Reset-LnwCrashGuard)
            Write-Host '[perf] safe mode cleared'
        }
        if ($PerfStatus -or $PerfBaseline) {
            $pr = Resolve-LnwPerfConfig $cfg $script:LnwPerfAbSet
            Write-Host 'LnwZaTH [perf] settings (value | default)'
            foreach ($pk in $script:LnwPerfDefaults.Keys) {
                $mark = if ([string]$pr.Perf[$pk] -ne [string]$script:LnwPerfDefaults[$pk]) { ' *' } else { '' }
                Write-Host ('  {0,-22} {1,-18} {2}{3}' -f $pk, $pr.Perf[$pk], $script:LnwPerfDefaults[$pk], $mark)
            }
            foreach ($pw in $pr.Warnings) { Write-Host ('  warning: ' + $pw) -ForegroundColor Yellow }
            $pace = Get-LnwFramePacingOwner $pr.Perf $cfg $gpu
            Write-Host ('  frame pacing owner: {0}{1}' -f $pace.Owner, $(if ($pace.Notes.Count) { ' (' + ($pace.Notes -join '; ') + ')' } else { '' }))
            $gs = Read-LnwCrashGuard
            Write-Host ('  crash guard: consecutive={0} safe_mode={1} pending={2}' -f $gs['consecutive'], $gs['safe_mode'], $gs['pending'])
            Write-Host ('  pending system changes to restore: {0}' -f @(Get-LnwPendingChanges).Count)
            Write-Host ('  ini backups: {0}' -f @(Get-LnwIniBackups).Count)
            if ([string]$pr.Perf['resizable_bar_check'] -eq 'on') {
                $rbar = Get-LnwResizableBar $gpu
                Write-Host ('  resizable BAR: {0} {1}' -f $rbar.State, $rbar.Detail)
            }
            Write-Host ('  HAGS: {0} (checklist only; changing it needs admin and a reboot)' -f (Get-LnwHagsState))
            if ([string]$pr.Perf['nvidia_profile'] -eq 'checklist' -and $gpu.IsNvidia) {
                Write-Host '  NVIDIA profile checklist (set by hand in the NVIDIA control panel / a profile tool you install yourself):'
                Write-Host '    - Power management mode: Prefer maximum performance'
                Write-Host '    - Low Latency Mode: On (do not combine with Reflex)'
                Write-Host '    - Shader Cache Size: 10 GB (needs free disk space)'
                Write-Host '    - Threaded Optimization: On'
            }
            if ([string]$pr.Perf['hags_preference'] -ne 'unchanged') {
                Write-Host ('  HAGS A/B checklist: set Hardware-accelerated GPU scheduling {0} in Windows Settings > System > Display > Graphics, reboot, run the same test, then set it back.' -f $pr.Perf['hags_preference'])
            }
        }
        if ($PerfBaseline) {
            $envSnap = Get-LnwPerfEnvironment $gpu $Cpu
            $dir = New-LnwPerfDir 'logs\perf-baseline'
            $file = Join-Path $dir ('environment-{0}.json' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
            Write-LnwAtomicText $file ($envSnap | ConvertTo-Json)
            Write-Host ('[perf] environment snapshot: ' + $file)
        }
        exit 0
    } catch {
        Write-Host ('[perf] command failed: ' + $_.Exception.Message) -ForegroundColor Red
        exit 1
    }
}

# ---- P2 / P5 / P3 / P4 tool commands (settings export/import, diagnostics, offline update, budget,
# benchmark report, community presets, calibration, system checklist, read-only game scan).
if ($ExportSettings -or $ImportSettings -or $ExportDiagnostics -or $OfflineUpdate -or $PerfBudget -or $PerfAnalyzeFrames -or $PerfCommunity -or $PerfApplyCommunity -or $PerfCalibrate -or $SysChecklist -or $ScanGame) {
    try {
        if ($ExportSettings) {
            $xs = Export-LnwSettings $cfg $ExportSettings
            Write-Host ('[settings] exported: ' + $xs.Path + ' sha256=' + $xs.Sha256)
        }
        if ($ImportSettings) {
            $isr = Import-LnwSettings $cfg $ImportSettings $IniPath
            if (-not $isr.Ok) { Write-Host ('[settings] import rejected: ' + $isr.Why) -ForegroundColor Yellow; exit 1 }
            if ($isr.Changed -gt 0) { Save-Ini $cfg }
            Write-Host ('[settings] imported {0} key(s); backup: {1}' -f $isr.Changed, $isr.Backup)
            foreach ($dl in $isr.Diff) { Write-Host ('  ' + $dl) }
        }
        if ($ExportDiagnostics) {
            $dg = Export-LnwDiagnostics $ExportDiagnostics $cfg $gpu $Cpu
            Write-Host ('[diag] exported: ' + $dg.Path + ' secrets redacted: ' + $dg.Redacted)
        }
        if ($OfflineUpdate) {
            $ou = Import-LnwOfflineUpdate -ZipPath $OfflineUpdate -Root $Root -ExpectedSha256 $OfflineUpdateSha256 -Branch ([string]$script:LnwUpdBranch) -NoRestart
            Write-Host ('[update] offline import: ' + $ou)
            if ($ou -ne 'updated') { exit 1 }
        }
        if ($PerfBudget) {
            $be = Get-LnwBudgetEstimate $cfg $gpu $Cpu
            Format-LnwBudgetReport $be | ForEach-Object { Write-Host $_ }
        }
        if ($PerfAnalyzeFrames) {
            $ba = Get-LnwBenchmarkReport $PerfAnalyzeFrames $cfg $gpu $Cpu
            Format-LnwBenchmarkReport $ba | ForEach-Object { Write-Host $_ }
            if (-not $ba.Ok) { exit 1 }
        }
        if ($PerfCommunity) {
            $cl = Get-LnwCommunityPresetList $gpu
            foreach ($row in $cl) { Write-Host ('  {0} | {1} | VRAM {2}+ GB | preset {3} | confidence {4} | {5}' -f $row.id, $row.vendor, $row.vram_min_gb, $row.preset, $row.confidence, $row.note) }
            if (@($cl).Count -eq 0) { Write-Host '  (no community preset matches this GPU)' }
        }
        if ($PerfApplyCommunity) {
            $ca = Apply-LnwCommunityPreset $cfg $PerfApplyCommunity $gpu $IniPath
            if (-not $ca.Ok) { Write-Host ('[community] rejected: ' + $ca.Why) -ForegroundColor Yellow; exit 1 }
            Save-Ini $cfg
            Write-Host ('[community] applied preset ' + $ca.Preset + ' (backup: ' + $ca.Backup + ')')
        }
        if ($PerfCalibrate) {
            $cv = Set-LnwBudgetCalibration $PerfCalibrate $cfg $gpu $Cpu
            if (-not $cv.Ok) { Write-Host ('[calibrate] ' + $cv.Why) -ForegroundColor Yellow; exit 1 }
            Write-Host ('[calibrate] saved: ' + $cv.Path + ' (' + $cv.Summary + ')')
        }
        if ($SysChecklist) {
            Get-LnwSystemChecklist $cfg $gpu | ForEach-Object { Write-Host $_ }
        }
        if ($ScanGame) {
            $gdir = if ($ScanGame -eq 'auto' -or $ScanGame -eq '1') { [string]$cfg['game_dir'] } else { $ScanGame }
            $sg = Invoke-LnwGameArchiveScan $gdir $gpu
            if (-not $sg.Ok) { Write-Host ('[scan] ' + $sg.Why) -ForegroundColor Yellow; exit 1 }
            Write-Host ('[scan] read-only report: ' + $sg.Path + ' (' + $sg.Archives + ' archive(s), ' + $sg.Files + ' file(s))')
        }
        exit 0
    } catch {
        Write-Host ('[tool] command failed: ' + $_.Exception.Message) -ForegroundColor Red
        exit 1
    }
}

try {
    if ($Analyze) {
        Invoke-Analyzer (Get-LastSession) | Out-Host
        exit 0
    }
    if ($NoGui) {
        if ($ChangeFolder -or -not (Test-GameDir $cfg['game_dir'])) {
            $sel = $null
            try { $sel = Select-GameFolder $cfg['game_dir'] } catch { $sel = Read-Host (T 'folder.readhost' $GameExeName) }
            if (-not (Test-GameDir $sel)) { throw (T 'folder.not_found_throw' $GameExeName $sel) }
            $cfg['game_dir'] = $sel
        }
        Save-Ini $cfg
        exit (Start-Game $cfg $gpu $ClearCache.IsPresent)
    } else {
        if ($ChangeFolder) { $sel = Select-GameFolder $cfg['game_dir']; if ($sel) { $cfg['game_dir'] = $sel } }
        # A PC where the window cannot open (no .NET WinForms, broken display driver) falls
        # back to console mode with the same settings instead of ending with an error.
        $go = $false
        try { $go = Show-Launcher $cfg $gpu }
        catch {
            Write-Host (T 'err.gui_fallback' $_.Exception.Message) -ForegroundColor Yellow
            Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
            try {
                $errDir = Join-Path $PSScriptRoot 'logs'; New-Item -ItemType Directory -Force $errDir | Out-Null
                [IO.File]::WriteAllText((Join-Path $errDir 'launcher-error.txt'), ("{0}`r`nGUI: {1}`r`n{2}" -f (Get-Date -Format s), $_.Exception.Message, $_.ScriptStackTrace), (New-Object System.Text.UTF8Encoding($true)))
            } catch { }
            $script:NoGui = $true
            if (-not (Test-GameDir $cfg['game_dir'])) { $sel = Read-Host (T 'folder.readhost' $GameExeName); if (Test-GameDir $sel) { $cfg['game_dir'] = $sel.TrimEnd('\') } }
            $go = Test-GameDir $cfg['game_dir']
            if (-not $go) { throw (T 'folder.not_found_throw' $GameExeName $cfg['game_dir']) }
        }
        if ($go) { exit (Start-Game $cfg $gpu $ClearCache.IsPresent) }
        exit 0
    }
} catch {
    Write-Host (T 'err.prefix' $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    try {
        $errDir = Join-Path $PSScriptRoot 'logs'; New-Item -ItemType Directory -Force $errDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $errDir 'launcher-error.txt'), ("{0}`r`n{1}`r`n{2}" -f (Get-Date -Format s), $_.Exception.Message, $_.ScriptStackTrace), (New-Object System.Text.UTF8Encoding($true)))
    } catch { }
    Read-Host (T 'press_enter') | Out-Null
    exit 1
}
