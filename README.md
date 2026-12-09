# LnwZaTH

เพื่อศึกษานะครับ

LnwZaTH runs an Xbox Series title natively on Windows from game files you
supply yourself, tuned for the **AMD Radeon RX 9060 XT 16 GB** (RDNA 4).
This repository contains no game files.

![LnwZaTH launcher](assets/lnwzath-launcher-preview.png)

*Launcher preview (mockup of the `LnwZaTH.ps1` window).*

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
   - Choose a preset, resolution and frame generation, then press **PLAY**.
   - Change the game folder any time with **Browse...**, or `LnwZaTH.cmd -ChangeFolder`.
4. The first start compiles shaders, which takes a while. Input is held until it
   finishes.

### Console mode (no window)

```bat
LnwZaTH.cmd -NoGui
LnwZaTH.cmd -NoGui -ChangeFolder
LnwZaTH.cmd -NoGui -Preset rx9060xt16-performance -Resolution 4k -FrameGen 2x
LnwZaTH.cmd -NoGui -DryRun        & rem print the variables and command only
LnwZaTH.cmd -NoGui -ClearCache    & rem force a fresh shader cache
```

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
- **Anti-Lag 2 on when frame generation is off** (`LARP_ANTILAG2=1`). With FG on it uses FSR frame generation, and Anti-Lag 2 stays off.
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
