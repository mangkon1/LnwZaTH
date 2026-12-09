# LnwZaTH

เพื่อศึกษานะครับ

LnwZaTH runs an Xbox Series title natively on Windows from game files you
supply yourself, tuned for the **AMD Radeon RX 9060 XT 16 GB** (RDNA 4).
This repository contains no game files.

![LnwZaTH launcher](assets/lnwzath-launcher-preview.png)

*Launcher preview (mockup of the `LnwZaTH.ps1` window, layout matched to the WinForms code). Other tabs: [Game settings](assets/settings-preview.png), [Advanced (all keys)](assets/advanced-preview.png), [CPU & verdict](assets/cpu-preview.png).*

## Quick start (Windows 11)

1. Build once with **`build-LnwZaTH.cmd`** (puts `LnwZaTH.exe` in `bin\`), or put a
   ready build of `LnwZaTH.exe` into `bin\`.
2. Copy the AMD FSR runtime DLLs (`amd_fidelityfx_loader_dx12.dll`,
   `amd_fidelityfx_upscaler_dx12.dll`, `amd_fidelityfx_framegeneration_dx12.dll`)
   into **`bin\fsr\`**. Without them FSR 4 upscaling and frame generation are off.
3. Double-click **`LnwZaTH.cmd`**.
   - First run: a folder picker opens. Choose the folder that contains
     `game_scarlett_master.exe` (any drive or path). It is checked and saved in
     `LnwZaTH.ini`.
   - Pick **Max FPS** (30 / 60 / 90 / 120 / 144 / Unlimited) and the mode (Frame Gen or Native), plus preset, resolution and quick toggles, then press **PLAY**.
   - Change the game folder any time with **Browse...**, or `LnwZaTH.cmd -ChangeFolder`.
4. The first start compiles shaders, which takes a while. Input is held until it
   finishes.

### Console mode (no window)

```bat
LnwZaTH.cmd -NoGui
LnwZaTH.cmd -NoGui -ChangeFolder
LnwZaTH.cmd -NoGui -MaxFps 120                         & rem 40 real x MVFG 3x
LnwZaTH.cmd -NoGui -MaxFps 120 -FrameGen 2x            & rem 60 real x FSR FG 2x (if 60 real holds)
LnwZaTH.cmd -NoGui -MaxFps 120 -FpsMode native         & rem experimental: game cap 120
LnwZaTH.cmd -NoGui -Preset rx9060xt16-performance -Resolution 4k
LnwZaTH.cmd -NoGui -PerfLog detailed                   & rem perf log + per-pass GPU times
LnwZaTH.cmd -Analyze                                   & rem analyze the last session
LnwZaTH.cmd -NoGui -DryRun                             & rem print settings.ini values, variables and command
LnwZaTH.cmd -NoGui -ClearCache                         & rem force a fresh shader cache
```

## Language (ไทย / English)

The dropdown in the header (between the edition tag and the GPU/CPU badge) switches the whole window between Thai and English right away (no restart). The choice is saved as `language=th` or `language=en` in `LnwZaTH.ini`; when it is empty, the launcher uses Thai if the Windows display language is Thai, else English. `-Language th|en` on the command line overrides it for one run. Console messages, dialogs, Auto-mode reasons and the analyzer report use the same language. Technical terms (FPS, FSR, VRAM, CPU, RT) stay in English. The text uses Leelawadee UI (Tahoma if it is missing). All texts are in `lang\th.psd1` and `lang\en.psd1`.

## Import game (นำเข้าเกม)

**Import game...** in the Game folder card checks a game folder you already have and shows a checklist (pass / fail / warning):

- required: `game_scarlett_master.exe`, at least one `.rpf` archive, `data\ttdb\graphics\ttdb_graphics.ttpf` (34,411,776 bytes in a complete folder), and a readable folder;
- title id from `MicrosoftGame.config`: 7952987A is supported; any other title id fails the check, and other ids found are listed;
- information and warnings: free space on the game drive and the LnwZaTH drive, drive type (NVMe SSD / SSD / HDD / USB / network), non-ASCII characters in the path (for example Thai letters), long paths, a read-only folder, and OneDrive or other sync folders.

**Use this folder** is enabled, and saves the folder as the game folder, only when every required check passes. Import game only checks a folder on your PC; it does not download anything.

## Max FPS: how 120 FPS is reached

**What holds the game to 30-60 FPS:**

1. **The game's own frame-rate cap: `frame_rate` in `data\<title id>\settings.ini`** (also the F10 menu, *Frame-rate cap*). It is the title's `video.frameRateLimit` (field 0x660, `engine/crates/larp-game/src/settings.rs`): it sets the game's frame interval *and* the smallest step of its game clock. Left at `default`, the game keeps its own console value (30). This is the main cap.
2. **The emulated console frame clock** (`engine/crates/larp-gpu/src/frame.rs`). The game always asks for a 60 Hz device clock; a `frame_rate` above 60 replaces it (`setting_rate`), while 30 Hz requests from some scenes are kept.
3. **The display-mode list** given to the game has a single 60 Hz mode (`engine/crates/larp-gpu/src/dxgi.rs`).
4. **The CPU.** Measured on an RX 9060 XT: about 25-32 real FPS in the city at 1080p-1440p, and 21-24 in scenes with 10-12k draws per frame, where the CPU time *preparing* each frame dominates. No GPU setting fixes that.

The PC present path is **not** a cap: sync interval 0 with tearing allowed, so VRR/FreeSync works.

**Settings go to `settings.ini`, so the F10 menu stays usable.** The engine lets a `LARP_*` variable win over `settings.ini` *and locks that row of the F10 menu*. The launcher therefore writes `frame_rate`, `resolution`, `upscaler`, `upscaler_mode`, `frame_generation`, `frame_generator` and `antilag2` into `data\<title id>\settings.ini` just before the game starts (a one-time backup is kept as `settings.ini.lnwzath-backup`). The title id is read from `MicrosoftGame.config` (or `title_id=` in `LnwZaTH.ini`). Only engine-only options stay as variables. PLAY writes an option only when you changed that choice in the launcher since its last write (`game_settings_policy=changed`), so a value you set in F10 or the **Game settings** tab is kept, and the console shows `kept : key = value`. `always` / `never` are the other policies. Set `write_game_settings=0` for the old env-variable behaviour (locks the F10 rows).

**Max FPS modes (honest numbers: shown = real x N)**

| Max FPS | Frame Gen mode (recommended) | Native mode (experimental) |
|---|---|---|
| 30 | real cap 30, no frame generation | game cap 30 |
| 60 | real cap 30 x FSR FG 2x | game cap 60 |
| 90 | real cap 30 x MVFG 3x | game cap 90 |
| **120** | **real cap 40 x MVFG 3x** (or `-FrameGen 2x`: 60 x FSR 2x) | game cap 120 |
| 144 | real cap 40 x MVFG 4x (160, shown up to the monitor's 144) | game cap 144 |
| Unlimited | real cap 60 x FSR FG 2x | game cap 240 |

- **FSR frame generation makes one frame between two (2x only).** 3x and 4x use the engine's own generator (MVFG), which runs on any card and needs no DLL. `fg_engine=fsr` in `LnwZaTH.ini` forces FSR (2x), `fg_engine=mvfg` forces MVFG.
- **120 is frame-generated, not real.** It is reached as 40 real x 3 or 60 real x 2, and only where that real cap holds. With 30 real FPS in a busy scene, 3x shows 90.
- **Native mode** writes the cap to `frame_rate` and sets `LARP_HIGH_REFRESH_MODES=1`, so the game is also offered 120 Hz and your monitor's refresh. Console games are tuned for 30/60, so physics, animation, cutscenes or scripts may run wrong above 60. That's why this mode is labelled experimental.
- **Lift 30 FPS scenes** (`LARP_FRAME_RATE_ALL=1`, Native only, experimental) also lifts the scenes the game paces at 30.
- Use a FreeSync monitor with at least the target refresh rate. Above the monitor's refresh, extra frames tear or aren't shown.

## Performance log and analyzer

Turn on **Performance log** in the launcher (on by default, *Light*), play, then press **Analyze last session** (or run `LnwZaTH.cmd -Analyze`).

```
logs\perf\20261209_213000_rx9060xt16-quality\
    launch.json     what was launched: preset, resolution, FSR mode, real cap, FG, GPU, driver, exit code
    perf.csv        one row per second (see below)
    summary.json    whole session: frame-time percentiles, 1% / 0.1% lows, hitches, VRAM peak, device removals
    console.log     the engine's console output for this session
    analysis.txt    the analyzer's report
logs\crash\         crash bundles (zip-logs) and the console log of the run that crashed
```

`perf.csv` columns: `t_s, frames, fps, shown_fps, avg_ms, p99_ms, max_ms, hitches, cpu_ms` (CPU preparing), `gpu_wait_ms, gpu_busy_pct, vram_used_mb, vram_target_mb, vram_budget_mb, over_target_looks` (stream-budget hits), `pipelines_waiting` (shaders compiling), `draws, dropped_draws, fg_x`.

Low overhead by design: the engine notes each frame's time in memory and writes one row a second from its own thread, buffered (flush every 5 s, summary every 30 s and on a device removal). No per-frame disk writes, the CSV is capped at 16 MB, and only the last `perf_log_keep` sessions (10) are kept. *Detailed* adds per-pass GPU times to `console.log` every 5 s (`LARP_CARD_TIMES=1`), which costs a little more.

The analyzer (`LnwZaTH-Analyze.ps1`) skips the first 30 s and load screens, then reports:

- real and shown FPS, 1% low, p99 frame time, draws per frame, VRAM peak, hitches;
- **what limits the frame rate** each second: *at cap*, *GPU-bound* (GPU busy 90%+), or *CPU/draw-call-bound* (GPU idle while the CPU prepares the frame, typical at 10k+ draws);
- suggestions: raise or lower the preset (FSR quality) or resolution, choose a real cap that actually holds and let frame generation multiply it, change `stream_budget` / texture detail on VRAM pressure, or warm the shader cache when hitches come from compiles.

## Game settings editor (every key of settings.ini)

The **Game settings** tab lists every option of `data\<title id>\settings.ini` that the engine knows, as friendly dropdowns with the engine's own values: frame-rate cap, resolution, upscaler and mode, frame generation and generator, texture detail, Anti-Lag 2, gamma, all quality levels, `rt_*` shadows, `bvh_quality`, LOD / texture distances, the `[layer]` options. The list is `LnwZaTH.settings-catalog.txt`, generated from `engine/crates/larp-game/src/settings.rs` by `engine/tools/lnwzath/gen_settings_catalog.py`. The **Advanced (all keys)** tab shows keys in the file that the catalog doesn't know, every known key as free text, and *Add key*.

- **Nothing is lost on write.** Only the value part of a changed line is replaced. Comments, blank lines, order, spacing, inline comments, line endings and the file's encoding (UTF-8, UTF-8 BOM, UTF-16) stay as they were. A key that isn't in the file yet is added to its own section. The file is written beside the original and then moved over it.
- **Original copy.** `settings.ini.original` is made once, before LnwZaTH's first write. An older `settings.ini.lnwzath-backup` is renamed to it. If there was no file, a marker is stored and *Restore original* removes the file so the game makes a fresh one.
- **Backups.** `data\<title id>\lnwzath-backups\settings-<time>.ini` is copied before every write (PLAY, Save, Restore). The newest `settings_backup_keep` (20) are kept.
- **Buttons.** *Save changes* writes only the rows marked ●. *Reset* (on each row) puts that row back to its value in the original copy, or removes it if the original didn't have it. *Undo last change* puts the newest backup back and drops it, so pressing it again goes further back. *Restore original (all)* puts the original copy back (the current file is backed up first, so Undo can bring it back). *Reload* and *Open folder* do what they say. Unsaved rows are offered for saving when the window closes or PLAY is pressed.
- `(not set)` means the key isn't in the file. `default` means the game's own value.

## Performance mode

**Auto / CPU-saver / Balanced / GPU-max**, on the main tab (or `-PerfMode`, `perf_mode=`). Honest semantics: **no setting can move the CPU's draw preparation onto the GPU.**

| Mode | What it changes |
|---|---|
| CPU-saver | Cuts draws and CPU work per frame: `object_detail_distance 0.75`, `grass_lod 0.5`, `shadow_grass_shadows low`, `shadow_long_shadows off`, `local_shadow_quality`, `reflection_quality` and `mirror_quality` medium, `vehicle_hd_count 2`, `rt_dynamic_shadows off` (ray-traced moving shadows). Also 4 compile workers if left on auto. It no longer raises the process priority. |
| Balanced | The game's own values. Keys a mode changed go back to the original file's values (unless F10 changed them since). |
| GPU-max | Spends spare GPU time on picture: `texture_detail full`, `texture_distance_all 1.5`, ultra volumetrics and soft shadows, RT sun and local shadows high. For CPU-bound runs, where the CPU sets the FPS anyway. |
| Auto | Reads the last analysed session. CPU-bound with GPU < 75% busy picks GPU-max; CPU-bound with a busy GPU picks CPU-saver; GPU-bound picks Balanced with `rt_dynamic_shadows off` (ray-traced moving shadows cost ~30% FPS while driving or in close-ups on RDNA4) and suggests a lower preset; holding the cap with GPU < 70% picks GPU-max. It also suggests a Max FPS (the real cap that held × frame generation, button **Use FPS**) and shows why. When the analyzer saw VRAM near the card's size, or climbing through the session (a known engine issue), the reason adds a texture-detail or resolution suggestion. |

The mode keys are on the engine's *Untested* page: the game reads them, but their effect isn't verified. They're written with the same rules as the launcher choices (only on change, F10 changes kept, backups first).

## CPU

The header shows the CPU, cores/threads and RAM. The **CPU & verdict** tab shows the CPU class the launcher detected (P-cores and E-cores from Windows' efficiency classes, e.g. *6P + 4E hybrid (12600K / 13400F / 14400F class)* or *6 cores / 12 threads, all alike (i5-12400F class)*) and what **Auto** sets for it. It also shows the last session's verdict (*CPU / draw-call bound*, *GPU bound*, *holding the cap*, *mixed*) with the share of seconds for each, and the CPU options. Only engine options that exist are offered:

| Option | Engine | Where |
|---|---|---|
| Shader-compile workers 2–8 | `LARP_PRELOAD_THREADS` | `engine/crates/larp-gpu/src/pipeline/make.rs` (worker count; the AMD cap of 8 applies only to the default, so the launcher clamps to 8 and to the engine's RAM cap) |
| Game thread placement | `LARP_CORES` = fast / free / ccd / title; **P/E** = fast + `LARP_BACKGROUND_CORES=efficient` (compile and DirectStorage workers on E-cores once in play). Auto = free on hybrid Intel, else the engine default | `engine/crates/larp-hle/src/modules/placement.rs` |
| Compile workers in play | `LARP_PLAY_WORKERS` (auto = 4 on 6-core / 12-thread CPUs) | `engine/crates/larp-gpu/src/pipeline/make.rs` |
| Profile GPU passes | `LARP_CARD_TIMES=1` | per-pass GPU times in `console.log` |
| Present on its own queue | `LARP_PRESENT_QUEUE=1` (experimental) | `engine/crates/larp-gpu/src/present_queue.rs` |
| DirectStorage workers | `LARP_DSTORAGE_WORKERS` | `engine/crates/larp-hle/src/modules/dstorage.rs` |
| Faster first compile | `LARP_PIPELINE_HOLD_PRIORITY=normal` | `engine/crates/larp-gpu/src/pipeline/make.rs` |
| Process priority Normal / Above normal / High | Windows priority class, set by the launcher on `LnwZaTH.exe` once it starts. Keep Normal: the engine sets its own thread priorities, and a higher class lifts the compile workers too | `LnwZaTH.ps1` |

What is measured and what is not:

- `free` vs `fast` on hybrid Intel: `free` was 52% faster on a Core Ultra 245KF in an upstream report. On 6 P-core parts (12600K, 13400F, 14400F) `fast` binds nothing anyway (the engine binds only when the P-cores have 14+ threads), so the two are the same there.
- **P/E** mode and **Compile workers in play** are LnwZaTH's own and untested. Use the performance log to A/B test them (same place, same settings, a few minutes each).
- Wave size: the engine runs wave64 on RDNA cards. Don't set `env.LARP_HOST_MAX_WAVE=32` (wave32 is slower on RDNA4). The launcher warns if it's set.

**Unclean exit.** The launcher writes `cache\.lnwzath-running` while the game runs. If it's still there at the next start (power loss, or the game was killed), the launcher offers to move the shader cache aside to `cache.quarantine-<date>` (it keeps the last two) and removes leftover `*.tmp` files. The engine already writes its cache files whole (temporary file, then rename; blobs carry a length and hash), so keeping the cache is normally fine. `unclean_exit_check=0` turns the question off.

**Memory defaults.** The launcher sets `LARP_KEPT_MIPS_MB=256` (unused mip levels kept on the card; a 50-minute test on a 12 GB card took the 1% low from 13.9 to 21.1 FPS, at a slightly longer median frame) and `LARP_OWNERLESS_VIEWS=1048576` (the engine's cap on view entries nothing frees, stated explicitly). `stream_budget=auto` leaves the streaming budget to the engine (it sizes it on cards under 10 GB) unless the preset has one. It never sets `LARP_KEEP_GRAPHICS_PIPELINES`, and drops it from `env.*` on PCs with less than 64 GB of RAM. The engine also stops keeping new pipelines when free RAM stays under 12.5% for 20 seconds. The launcher warns when the game folder is on a hard disk, a USB drive or a network share (`disk_check=0` turns that off). All of these can be changed in `LnwZaTH.ini`.

## RX 9060 XT 16 GB tuning

| Preset | Console profile | FSR scale | Notes |
|---|---|---|---|
| RX 9060 XT 16GB - Quality (default) | Series X | Quality (0.667) | Best picture. 1440p output recommended |
| RX 9060 XT 16GB - Balanced | Series X | Balanced (0.58) | |
| RX 9060 XT 16GB - Performance | Series X | Performance (0.5) | Use for 4K output |
| 8 GB card (Series S profile) | Series S | Balanced | `--stream-budget 2500`. Picked automatically on first run if the card has under 12 GB |

What the launcher does for you:

- **FSR upscaler** (`upscaler = fsr` in `settings.ini`, runtime from `bin\fsr` via `LARP_FSR_PATH`). FSR 4 is picked automatically on RDNA 4.
- **1440p output by default.** The 9060 XT has 16 GB but a 128-bit / ~320 GB/s bus, so 4K output is bandwidth-bound.
- **Anti-Lag 2 on when frame generation is off** (`antilag2 = on`). With FG on, even frame pacing (`LARP_EVEN_PACING=1`) is used and Anti-Lag 2 stays off.
- **Shader-compile workers stay at the engine's AMD-safe default.** `LARP_PRELOAD_THREADS` is never forced, so the AMD cap of 8 workers (avoids `amdxc64.dll` crashes) stays in effect.
- **Cache reset on driver or build change.** `cache\` moves to `cache.prev\` when the Radeon driver version or `LnwZaTH.exe` changes, so stale translated shaders are never fed to a new driver.
- **High-performance GPU preference.** `LnwZaTH.exe` is registered as "High performance" (per-user Windows Graphics setting), so a Ryzen iGPU is never used.
- **Warnings** when the FSR DLLs are missing, or when Windows is older than 11 24H2 (D3D12 GPU upload heaps need 24H2 and Smart Access Memory on).
- **Clean variables.** Inherited `LARP_*` variables are cleared, and extras can be added in `LnwZaTH.ini` as `env.LARP_NAME=value`.

Also recommended: enable **Smart Access Memory / Resizable BAR** in the BIOS,
use the newest AMD Software: Adrenalin Edition driver, and keep the game on an NVMe SSD.

## Layout

```
LnwZaTH.cmd            double-click to play (window or -NoGui)
LnwZaTH.ps1            the launcher
LnwZaTH-Analyze.ps1    performance-session analyzer
LnwZaTH-Settings.ps1   settings.ini reader/writer, backups, restore
LnwZaTH.settings-catalog.txt   every settings.ini option (generated)
LnwZaTH.default.ini    default settings (your copy: LnwZaTH.ini, not committed)
build-LnwZaTH.cmd      builds engine\ into bin\ (release profile: opt-level 3, fat LTO, 1 codegen unit; slower to build)
assets\                images
engine\                all source code (Rust workspace, shaders, tools, docs)
bin\ cache\ data\ logs\ mods\   created at runtime (ignored by git); logs\perf\ and logs\crash\ inside logs\
```

Engine variables and troubleshooting: `engine/docs/environment-variables.md`,
`engine/docs/troubleshooting-and-crashes.md`.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
