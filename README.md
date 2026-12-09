# LnwZaTH

เพื่อศึกษานะครับ

LnwZaTH runs an Xbox Series title natively on Windows from game files you
supply yourself, tuned for the **AMD Radeon RX 9060 XT 16 GB** (RDNA 4).
This repository contains no game files.

![LnwZaTH launcher](assets/lnwzath-launcher-preview.png)

*Launcher preview (faithful mockup of the `LnwZaTH.ps1` window, layout pixel-matched to the WinForms code).*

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
LnwZaTH.cmd -NoGui -MaxFps 120                         & rem 60 real + FSR Frame Gen 2x
LnwZaTH.cmd -NoGui -MaxFps 144 -FrameGen 3x            & rem 48 real x 3
LnwZaTH.cmd -NoGui -MaxFps 120 -FpsMode native         & rem experimental true 120
LnwZaTH.cmd -NoGui -Preset rx9060xt16-performance -Resolution 4k
LnwZaTH.cmd -NoGui -DryRun                             & rem print the variables and command only
LnwZaTH.cmd -NoGui -ClearCache                         & rem force a fresh shader cache
```

## Max FPS: how 120 FPS is reached

**What holds the game to 30-60 FPS:**

1. **The game's own frame-rate cap.** The console settings value `video.frameRateLimit` (30 or 60) sets the game's frame interval *and* the smallest step of its game clock.
2. **The emulated console frame clock** (`engine/crates/larp-gpu/src/frame.rs`). The game waits on the console's "frame origin / vblank / flip" events, and the engine ticks them at the interval the game requests: 1/60 s, or 1/30 s in some scenes.
3. **The display-mode list** given to the game has a single 60 Hz mode (`engine/crates/larp-gpu/src/dxgi.rs`).

The PC present path is **not** a cap. Frames are presented with sync interval 0 and tearing allowed, so VRR/FreeSync works.

**Max FPS modes**

| Max FPS | Frame Gen mode (recommended) | Native mode (experimental) |
|---|---|---|
| 30 / 60 | game at 30 / 60, no frame generation | same |
| 90 | 45 real x FSR FG 2x | game at 90 |
| **120** | **60 real x FSR FG 2x** | game at 120 |
| 144 | 48 real x FSR FG 3x | game at 144 |
| Unlimited | 60 real x FSR FG 2x | game uncapped (1000) |

- **Frame Gen mode** keeps the game's simulation at its console rate (at most 60), so physics, animation and scripted scenes stay as designed. FSR frame generation multiplies the frames you see. It needs the FSR DLLs in `bin\fsr\`.
- **Native mode** sets `LARP_FRAME_RATE` to the cap. The engine's frame clock follows it, and with `LARP_HIGH_REFRESH_MODES=1` the game is also offered 120 Hz and your monitor's refresh. Console games are tuned for 30/60, so physics, animation, cutscenes or scripts may run wrong above 60. That's why this mode is labelled experimental.
- **Lift 30 FPS scenes** (`LARP_FRAME_RATE_ALL=1`, Native only, experimental) also lifts the scenes the game paces at 30.
- **Real FPS is still limited by the GPU.** The 9060 XT must reach the base rate (e.g. 60 at 1440p with FSR Quality) for the target to hold. If it can't, choose FSR Balanced or Performance.
- Use a FreeSync monitor with at least the target refresh rate. Above the monitor's refresh, extra frames tear or aren't shown.

## RX 9060 XT 16 GB tuning

| Preset | Console profile | FSR scale | Notes |
|---|---|---|---|
| RX 9060 XT 16GB - Quality (default) | Series X | Quality (0.667) | Best picture. 1440p output recommended |
| RX 9060 XT 16GB - Balanced | Series X | Balanced (0.58) | |
| RX 9060 XT 16GB - Performance | Series X | Performance (0.5) | Use for 4K output |
| 8 GB card (Series S profile) | Series S | Balanced | `--stream-budget 2500`. Picked automatically on first run if the card has under 12 GB |

What the launcher does for you:

- **FSR upscaler forced** (`LARP_UPSCALER=fsr`, `LARP_FSR_PATH=bin\fsr`). FSR 4 is picked automatically on RDNA 4.
- **1440p output by default.** The 9060 XT has 16 GB but a 128-bit / ~320 GB/s bus, so 4K output is bandwidth-bound.
- **Anti-Lag 2 on when frame generation is off** (`LARP_ANTILAG2=1`). With FG on it uses FSR frame generation with even frame pacing (`LARP_EVEN_PACING=1`), and Anti-Lag 2 stays off.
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
LnwZaTH.default.ini    default settings (your copy: LnwZaTH.ini, not committed)
build-LnwZaTH.cmd      builds engine\ into bin\
assets\                images
engine\                all source code (Rust workspace, shaders, tools, docs)
bin\ cache\ data\ logs\ mods\   created at runtime (ignored by git)
```

Engine variables and troubleshooting: `engine/docs/environment-variables.md`,
`engine/docs/troubleshooting-and-crashes.md`.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
