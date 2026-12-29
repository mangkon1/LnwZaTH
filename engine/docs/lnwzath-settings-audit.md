# LnwZaTH round 8: settings audit

Every key shown in the settings editors (Game settings / Advanced keys) and every option of the
Advanced window and the presets was checked against the engine source (`engine/crates`).
A key counts as working when the engine reads it and the value reaches code that uses it.

## Removed / hidden from the editors

The engine's own settings table says of these four: "no reader of it was found"
(`engine/crates/larp-game/src/settings.rs`). They are written into the game's settings block but
nothing in the game reads them, so changing them did nothing.

| Key | Why hidden |
|---|---|
| `desired_fps` | no reader in the game's code |
| `graphics_quality_preset` | no reader in the game's code |
| `texture_quality` | no reader in the game's code (use `texture_detail` / texture distances instead) |
| `sharpen_intensity` | no reader in the game's code (use `upscaler_sharpening`) |

They were removed from `LnwZaTH.settings-catalog.txt` and are also skipped if a `settings.ini`
already contains them (the "unknown keys" list of the Advanced keys page). Existing values in
`settings.ini` are left as they are; none of the presets or launcher modes writes these keys.

## Added to the editors (engine keys that were missing)

These are read by the engine (settings.ini / F10) but were not listed in the catalog, so they
only appeared as unknown keys:

| Key | Effect | Note |
|---|---|---|
| `hdr` | HDR10 output on an HDR display (`LARP_HDR`) | at start |
| `hdr_paper_white` | brightness of HUD/menus on HDR (`LARP_HDR_PAPER_WHITE`) | |
| `hdr_peak_nits` | peak brightness told to the game for HDR (`LARP_HDR_MAX_NITS`) | at start |
| `fov_third_on_foot`, `fov_third_vehicle`, `fov_first_on_foot`, `fov_first_vehicle` | field of view | game build 1.0.2.1 only |
| `vignette` | darkened edges off/on | game build 1.0.2.1 only |
| `film_grain`, `lens_flares` | look off/on | experimental, not yet confirmed in game |
| `weather_fix` | fixes stuck weather (`LARP_WEATHER_FIX`) | experimental, at start |

Thai labels for them were added to `lang/th-catalog.psd1`.

## Checked and kept, with limits

| Key / option | Result |
|---|---|
| `lift_30fps` (Lift 30 FPS scenes) | Works only in Native mode with a cap above 60 (`LARP_FRAME_RATE_ALL=1` is set only then). Frame-generation mode never goes above 60 real, so it has no effect there. Kept, label already says "Native only". |
| `present_queue` (Present on its own queue) | NVIDIA already presents on its own queue by default, so `=1` changes nothing on NVIDIA. On AMD it is off by default, so `=1` turns it on (`present_queue.rs`). Hidden when the chosen brand is NVIDIA. |
| `antilag2` (Anti-Lag 2) | AMD only; shown only for AMD. |
| `reflex`, `nvapi_cvv` | NVIDIA only; hidden when the chosen brand is AMD. |
| `frame_generator` | `dlss` hidden for AMD; `mvfg` hidden for NVIDIA (AMD/Intel/other use FSR or MVFG). |
| `upscaler` | `dlss` hidden for AMD unless it is the current value. |
| `sync_interval` | Only matters without a frame-rate cap (the present path allows tearing). Kept. |
| `keep_graphics_pipelines` | Only for 64 GB RAM or more; the launcher refuses it below 64 GB. Kept. |
| `language` | Engine/menu language; works. Kept. |
| All other catalog keys (picture and "untested" groups, about 95 keys) | Written into the game's settings block at the offsets in `settings.rs`; the engine does not mark them as unread. "Untested" means the effect was not measured in game by the upstream project, not that it does nothing. Kept. |

## Launcher options (LnwZaTH.ini) and presets

| Option | Engine variable / action | Result |
|---|---|---|
| preset, resolution, max_fps, fps_mode, frame_generation | writes `resolution`, `upscaler`, `upscaler_mode`, `frame_rate`, `frame_generation`, `frame_generator` | works |
| even_pacing | `LARP_EVEN_PACING` | works |
| skip_intro | `LARP_SKIP_INTRO` | works |
| display_mode | `LARP_DISPLAY_MODE` | works |
| cpu_assist | `LARP_PLAY_WORKERS`, `LARP_DSTORAGE_WORKERS`, crowd/traffic density in settings.ini | works |
| clear_cache_on_change | launcher clears the shader cache when the driver changed | works |
| compile_workers | `LARP_PRELOAD_THREADS` | works |
| play_workers | `LARP_PLAY_WORKERS` | works |
| cpu_cores | `LARP_CORES`, `LARP_BACKGROUND_CORES` | works |
| cpu_priority | Windows process priority class | works |
| dstorage_workers | `LARP_DSTORAGE_WORKERS` | works |
| fast_first_compile | `LARP_PIPELINE_HOLD_PRIORITY=normal` | works |
| card_times | `LARP_CARD_TIMES` | works (analysis only) |
| perf_log | `LARP_PERF_LOG_DIR` (+ `LARP_CARD_TIMES` when detailed) | works |
| stream_budget / card_budget | engine stream budget / `--card-budget` | works |
| pipeline_wait_ms | `LARP_PIPELINE_WAIT_MS` | works |
| kept_mips_mb / ownerless_views | `LARP_KEPT_MIPS_MB` / `LARP_OWNERLESS_VIEWS` | works |
| gpu_vendor (new) | launcher only: which brand's settings are shown | works |

All 35 `LARP_*` variable names used by the launcher scripts were found in `engine/crates`.
No miswired key (a control writing the wrong key or variable) was found.

## Round 8 frame-rate change

AMD auto frame generation now stays at 2x, like NVIDIA RTX 40/50 (see `lnwzath-viability-r8.md`).
