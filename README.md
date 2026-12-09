# LnwZaTH

เพื่อศึกษานะครับ

LnwZaTH runs an Xbox Series title natively on Windows from game files you
supply yourself, tuned for the **AMD Radeon RX 9060 XT 16 GB** (RDNA 4).
This repository contains no game files.

![LnwZaTH launcher](assets/lnwzath-launcher-preview.png)

*Launcher preview (mockup of the `LnwZaTH.ps1` window, layout matched to the WinForms code).*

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

## Max FPS: how 120 FPS is reached

**What holds the game to 30-60 FPS:**

1. **The game's own frame-rate cap: `frame_rate` in `data\<title id>\settings.ini`** (also the F10 menu, *Frame-rate cap*). It is the title's `video.frameRateLimit` (field 0x660, `engine/crates/larp-game/src/settings.rs`): it sets the game's frame interval *and* the smallest step of its game clock. Left at `default`, the game keeps its own console value (30). This is the main cap.
2. **The emulated console frame clock** (`engine/crates/larp-gpu/src/frame.rs`). The game always asks for a 60 Hz device clock; a `frame_rate` above 60 replaces it (`setting_rate`), while 30 Hz requests from some scenes are kept.
3. **The display-mode list** given to the game has a single 60 Hz mode (`engine/crates/larp-gpu/src/dxgi.rs`).
4. **The CPU.** Measured on an RX 9060 XT: about 25-32 real FPS in the city at 1080p-1440p, and 21-24 in scenes with 10-12k draws per frame, where the CPU time *preparing* each frame dominates. No GPU setting fixes that.

The PC present path is **not** a cap: sync interval 0 with tearing allowed, so VRR/FreeSync works.

**Settings go to `settings.ini`, so the F10 menu stays usable.** The engine lets a `LARP_*` variable win over `settings.ini` *and locks that row of the F10 menu*. The launcher therefore writes `frame_rate`, `resolution`, `upscaler`, `upscaler_mode`, `frame_generation`, `frame_generator` and `antilag2` into `data\<title id>\settings.ini` just before the game starts (a one-time backup is kept as `settings.ini.lnwzath-backup`). The title id is read from `MicrosoftGame.config` (or `title_id=` in `LnwZaTH.ini`). Only engine-only options stay as variables. Changes made in F10 last until the next launch, when the launcher writes its own choices again. Set `write_game_settings=0` for the old behaviour.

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
LnwZaTH.default.ini    default settings (your copy: LnwZaTH.ini, not committed)
build-LnwZaTH.cmd      builds engine\ into bin\
assets\                images
engine\                all source code (Rust workspace, shaders, tools, docs)
bin\ cache\ data\ logs\ mods\   created at runtime (ignored by git); logs\perf\ and logs\crash\ inside logs\
```

Engine variables and troubleshooting: `engine/docs/environment-variables.md`,
`engine/docs/troubleshooting-and-crashes.md`.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
