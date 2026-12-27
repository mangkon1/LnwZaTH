# LnwZaTH

![LnwZaTH poster](assets/lnwzath-poster.jpg)

เพื่อศึกษานะครับ

LnwZaTH runs an Xbox Series title natively on Windows from game files you
supply yourself, tuned for the **NVIDIA GeForce RTX 4070 12 GB** (Ada) and still
for the **AMD Radeon RX 9060 XT 16 GB** (RDNA 4): the launcher detects the GPU vendor
and applies the matching rules. This repository contains no game files.

> ไทย: ตัวเปิดเกมตรวจการ์ดจอให้อัตโนมัติ (NVIDIA / AMD) ปรับค่าเริ่มต้นสำหรับ RTX 4070 12GB,
> มีปุ่ม **ตรวจเครื่อง**, คำแนะนำหลังเกมแครช, โหมด **ช่วย CPU** สำหรับ CPU อ่อน + การ์ดจอแรง
> และจะไม่แครชบนเครื่องสเปกต่ำ แต่แสดงข้อความภาษาไทยบอกว่าควรแก้อะไร

![LnwZaTH launcher](assets/launcher-main.png)

*The launcher on a Windows 11 notebook (Intel UHD only, so it says the card is not supported). [Thai](assets/launcher-main-th.png), [Advanced window](assets/launcher-advanced.png). Older mockups of the Advanced tabs: [Game settings](assets/settings-preview.png), [All keys](assets/advanced-preview.png), [CPU & verdict](assets/cpu-preview.png).*

## Latest engine highlights (Round 11)

- **NVIDIA RTX 4070:** Startup `DXCache` warm-map & proactive retrim on >1 s shader compilation waits (`drivercache.rs`, `pipeline/make.rs`).
- **CPU & Audio:** Async background logging (`LARP_SYNC_LOG=1` escape hatch), core-aware subrender worker counts (6 on ≤12-thread CPUs, 7 on 14T, 8 on ≥16T), XMA audio threads pinned to P-cores & off EcoQoS (`LARP_AUDIO_CORES=fast`), and descriptor spin-yield.
- **Frame pacing & stability:** Drift-free absolute frame-cap deadlines combined with high-resolution waitable-timer pacing (`pacing.rs`, `frame.rs`), bounded DirectStorage Win32 error 1450 retries, and allocation-free `0xC0000374` (`STATUS_HEAP_CORRUPTION`) crash capture.

## Quick start (Windows 11)

1. Build once with **`build-LnwZaTH.cmd`** (puts `LnwZaTH.exe` in `bin\`), or unzip a
   ready Windows x64 build (a prerelease zip of this repository has `bin\LnwZaTH.exe` and
   `bin\shader-replace\`, statically linked: no Visual C++ runtime needed).
2. A release zip of this repository includes `bin\SDL3.dll` (zlib license, `bin\SDL3-LICENSE.txt`) so a controller works. It does not include NVIDIA or AMD DLLs.
   **NVIDIA:** copy `nvngx_dlss.dll` (and, for DLSS frame generation on RTX 40/50,
   `nvngx_dlssg.dll`) into **`bin\dlss\`**. Without them FSR is used instead.
   **AMD (and as fallback on NVIDIA):** copy the AMD FSR runtime DLLs (`amd_fidelityfx_loader_dx12.dll`,
   `amd_fidelityfx_upscaler_dx12.dll`, `amd_fidelityfx_framegeneration_dx12.dll`)
   into **`bin\fsr\`**. Without them FSR 4 upscaling and frame generation are off.
   Missing runtime files are fetched for you: before PLAY the launcher checks the files your
   chosen mode needs (DLSS / DLSS-FG / Streamline / FSR / SDL3) and downloads only the
   missing ones from their official HTTPS sources (NVIDIA DLSS and Streamline releases,
   GPUOpen FidelityFX-SDK, SDL releases), verified against pinned SHA-256 hashes (size too).
   Existing files are never overwritten; a file with a different hash is only reported.
   `auto_runtimes=0` in `LnwZaTH.ini` keeps the check without downloading; PC check has a
   **Download runtime files...** button. The game itself is never downloaded.
3. Double-click **`LnwZaTH.cmd`**.
   - First run: a folder picker opens. Choose the title's folder (any drive or path).
     It is checked and saved in `LnwZaTH.ini`.
   - Pick one card, **Smoothest**, **Balanced** or **Best looking** (the one marked
     *Recommended* fits your PC), then press **PLAY**. Everything else is set for you.
   - Change the game folder any time with **Change folder**, or `LnwZaTH.cmd -ChangeFolder`.
4. The first start compiles shaders, which takes a while. Input is held until it
   finishes.

### Console mode (no window)

```bat
LnwZaTH.cmd -NoGui
LnwZaTH.cmd -NoGui -ChangeFolder
LnwZaTH.cmd -NoGui -MaxFps 120                         & rem 40 real x MVFG 3x
LnwZaTH.cmd -NoGui -MaxFps 120 -FrameGen 2x            & rem 60 real x FSR FG 2x (if 60 real holds)
LnwZaTH.cmd -NoGui -MaxFps 120 -FpsMode native         & rem experimental: game cap 120
LnwZaTH.cmd -NoGui -Preset rtx4070-12-performance -Resolution 4k   & rem AMD: rx9060xt16-*
LnwZaTH.cmd -NoGui -Preset lowend                      & rem weak PC / notebook
LnwZaTH.cmd -NoGui -PerfLog detailed                   & rem perf log + per-pass GPU times
LnwZaTH.cmd -Analyze                                   & rem analyze the last session
LnwZaTH.cmd -NoGui -DryRun                             & rem print settings.ini values, variables and command
LnwZaTH.cmd -NoGui -ClearCache                         & rem force a fresh shader cache
```

## One choice: the experience (ลื่นที่สุด / สมดุล / สวยที่สุด)

The main window shows only what a player needs: the game folder, one choice of three
cards, a big **PLAY** button, one line about the PC and one health line ("Your PC is ready
to play", or the single most important thing to fix, with a button that fixes it where
that is possible). The card sets every launcher setting from the detected GPU, VRAM,
screen and CPU, again at every start (a new card or driver is picked up):

| | Smoothest | Balanced | Best looking |
|---|---|---|---|
| Preset (NVIDIA / AMD) | rtx4070-12- / rx9060xt16-**performance** | **balanced** | **quality** |
| Output | 1440p on a 1440p+ screen, else 1080p | same | 4K on a 4K screen with 16 GB VRAM, else as the others |
| Max FPS (with frame generation) | 120 on a 110 Hz+ screen, else 60 | 90 on an 85 Hz+ screen, else 60 | 60 |
| Performance mode | CPU saver | Auto | GPU max (16 GB), else Balanced |

Under 11 GB VRAM every card uses the `lowvram-8gb` preset at 1080p; a PC the hardware
guard calls weak or unsupported uses `lowend`, 1080p, 30 FPS, frame generation off.
All cards: frame generation engine, CPU assist, workers, CPU cores and DirectStorage on
*auto*, even frame pacing on, borderless, a fresh shader cache after a driver change,
the high-performance GPU for the game, a light performance log. The card is saved as
`experience=smooth|balanced|quality` in `LnwZaTH.ini`. Command-line options still win
for one run.

**Weak PCs and CPU-limited PCs.** The safest locked settings (low-end preset, 1080p,
30 FPS, one card) are used only when the graphics card is unsupported or very weak, RAM is
under 12 GB, or the CPU is truly low (under 4 cores, no AVX2, or a very old generation:
before Intel 4th gen Core, AMD before Ryzen). A supported, strong GPU with a CPU under
8 threads, such as an i5-9400F (6 cores / 6 threads) with an RTX 4070 12 GB, is
**CPU-limited**, not weak: the three cards keep the GPU-side picture and differ as usual,
CPU assist is on (frame generation over the cap the CPU holds, CPU-side cuts such as crowd
and traffic density), and the main window says "CPU is the limit on this PC. LnwZaTH eases
the CPU load automatically and keeps the picture quality."

**No duplicate cards.** The launcher works out what each of the three choices would
really run on this PC. Choices that come out the same are shown as one card, so two
cards never look alike:
- a PC the hardware guard calls weak or unsupported shows one wide card,
  **Recommended for your PC** (แนะนำสำหรับเครื่องคุณ), marked *Fixed*, with the reason
  (the graphics card or the PC is below the specs, so the settings are fixed to the safest option);
- an 8 GB card on a 60 Hz screen also gets one card, because all three choices run the same;
- on an 8 GB card with a 90 Hz screen, Smoothest and Best looking both give 60 FPS, so they share one card (two cards in all).

Each card's first line is the frame rate and frame generation ("Up to 80 FPS · Frame Gen 2x",
"30 FPS · No Frame Gen"), the second the output size and picture (Lighter / Good / Sharp /
Sharpest picture). A merged card is named after what it gives: the highest frame rate is
Smoothest, the best picture Best looking.

**Advanced / ขั้นสูง** opens the round-6 window with everything else: manual tuning (Max
FPS, preset, resolution, frame generation, toggles, performance mode, performance log,
analyzer, PC check), the game settings editor with backup / undo / restore all to
original, every settings.ini key, and the CPU tab. Changing a derived value there makes
the main window show *Custom* (`experience=custom`) and keeps your values; clicking a
card returns to automatic.

## Language (ไทย / English)

The **TH / EN** buttons in the header switch the whole window between Thai and English right away (no restart). The choice is saved as `language=th` or `language=en` in `LnwZaTH.ini`; when it is empty, the launcher uses Thai if the Windows display language is Thai, else English. `-Language th|en` on the command line overrides it for one run. Console messages, dialogs, Auto-mode reasons and the analyzer report use the same language. Technical terms (FPS, FSR, VRAM, CPU, RT) stay in English. The text uses Leelawadee UI (Tahoma if it is missing). All texts are in `lang\th.psd1` and `lang\en.psd1`.

### Thai language packs (แพ็กภาษา)

The **Language** card on the main window offers Thai text for the title:

- **Menu:** *Thai* or *English* (`menu_lang=auto|th|en`; `auto` follows the launcher language).
- **Subtitles:** *In-game* (the title's own languages) or *Thai* (L1 only, original tone, full profanity) (`sub_lang=original|th-l1`).
- **Load language / โหลดภาษา** downloads the packs the choice needs from `github.com/mangkon1/LnwZaTHSUB` (raw HTTPS, pinned in `LnwZaTH-LangPack.ps1`; `lang_pack_source` can name another `https://` base or a local folder that has `packs\index.json`), checks the size and SHA-256 of `pack.json` and every file against the catalog, keeps a verified copy under `langpacks\<pack>\` and stages a copy under `<game folder>\LnwZaTH_LangPacks\<pack>\`. When Thai is selected it also downloads and installs the `th-mod` bundle (verified loader, Thai font and string table) under `<launcher>\mods\` automatically, so one click loads both the packs and the in-game Thai mod. The status line lists the installed packs and versions. Game archives are never edited; with Menu English and Subtitles In-game the button reports that there is nothing to load. **Remove packs / ลบแพ็กภาษา** deletes only `langpacks\`, `LnwZaTH_LangPacks\` and the installed `th-mod` files.
- Packs sit side by side and stay until removed. The overlay files hold only Thai lines (`<table>.zldbmt`, key hash, Thai text); no original text is redistributed. `th-mod` carries the loader/font/string table needed by the game (Thai menu, UI and subtitles work immediately after Load language).

Limits: the packs now cover 100% of translatable text (menu 36,027, subtitles 321,042, story 249,738 entries) and the installed `th-mod` bundle supplies the Thai font and runtime hooks, so no manual archive copy step is needed. Game archives are never modified; the mod lives under `<launcher>\mods\` and is loaded by LnwZaTH.exe at launch. Close the game before pressing Load language.

## Import game (นำเข้าเกม)

**Choose game folder** on the main window (and **Import game...** in Advanced) checks a game folder you already have and shows a checklist (pass / fail / warning):

- required: the title executable, at least one `.rpf` archive, `data\ttdb\graphics\ttdb_graphics.ttpf` (34,411,776 bytes in a complete folder), and a readable folder;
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

*Round 8:* with **Frame generation = auto** both NVIDIA RTX 40/50 and AMD (RX 9060 XT) now stay at **2x** (real cap 30 or 40, so up to 60 or 80 displayed). Public reports for the RX 9060 XT show about 21-32 real FPS and about 39-60 displayed with 2x, so 90 or 120 displayed is not a realistic target; 3x/4x (MVFG) stay available as a manual choice. *Round 8 test 2:* the frame plan read the card from a variable that was never set, so every card, NVIDIA included, got the AMD plan (3x for 90/120 before round 8). It now reads the detected card, so RTX 40/50 use their own 2x plan and RTX 20/30 leave frame generation off with auto. The card labels say "Up to" because the real cap is not always held. See `engine/docs/lnwzath-viability-r8.md`.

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

## Steady FPS (round 9)

LnwZaTH aims for **steady** frame times at the same picture rather than a higher peak:

- **Steady frame lock** (quick toggle, on): even frame pacing plus a precise frame wait in the engine (high-resolution timer and a short spin, `LARP_PRECISE_PACING`), so frames begin on time.
- **Caps the PC holds**: auto frame generation starts at 30 real FPS x 2 = 60 shown. It moves to 40 x 2 = 80 only after a logged session showed 40 held in its slow seconds. The shown rate never goes above the screen's refresh, and on screens under 100 Hz it divides it. Advanced, frame generation 2x still picks 40 x 2 by hand.
- **Numbers to compare**: the analyzer reports average FPS, 1% and 0.1% lows, frame-time std and p99, stutters (frames over 2x the median) and a 0-100 stability score. A/B two runs: `LnwZaTH-Analyze.ps1 -Compare <session or PresentMon csv>`, or two captures: `-FrameTimes a.csv -Compare b.csv`.

Details, the audit and what is measured or not: `engine/docs/lnwzath-steady-r9.md`.

## CPU-bound PCs: strong card, CPU as the bottleneck (round 10)

Many PCs pair a strong card (RTX 4070, RX 9060 XT) with a CPU that limits the frame rate (i5-9400F, i5-10400F, Ryzen 5 3600/5600, i5-12400F). LnwZaTH tries to use such a PC well without lowering the picture:

- **Less CPU per frame** in the engine: a lighter lock on each command list (`LARP_LIST_LOCK`, on) and, on CPU-bound PCs, a per-thread cache of descriptor views (`LARP_VIEW_CACHE`).
- **Threads**: the frame's threads are kept off Windows' power throttling and, on hybrid Intel CPUs, background work goes to E-cores while you play (`LARP_THREAD_QOS`, per process, no admin). CPUs with 6 threads or fewer get fewer background workers in play.
- **Spare GPU into picture**: when the last analysed session was CPU-bound with the GPU under 70% busy, the next launch makes the upscaler one step sharper (never below the preset's own step; one step back if the card then becomes the limit). Under 24 GB RAM it stops at Quality, because DLAA/native with 16 GB gave crashes.
- **One line in the main window**: e.g. "เครื่องนี้ติดที่ CPU — ปรับให้แล้ว" / "This PC is CPU-limited - adjusted for it". The analyzer writes the bottleneck (CPU / GPU / none) for each session.

Toggles: Advanced > CPU tab (light list lock, view cache, game threads at full speed, spare GPU -> sharper picture) or `list_lock`, `view_cache`, `thread_qos`, `gpu_headroom` in `LnwZaTH.ini`. Not measured in game yet; details, expected savings and risks: `engine/docs/lnwzath-cpu-plan.md` ("Round 10").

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

`perf.csv` columns: `t_s, frames, fps, shown_fps, avg_ms, p99_ms, max_ms, hitches, cpu_ms` (CPU preparing), `gpu_wait_ms, gpu_busy_pct, vram_used_mb, vram_target_mb, vram_budget_mb, over_target_looks` (stream-budget hits), `pipelines_waiting` (shaders compiling), `draws, dropped_draws, fg_x, std_ms, stutters` (round 9).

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
| Compile workers in play | `LARP_PLAY_WORKERS` (auto = 2 on 6 threads or fewer, 3 on a low-tier 6-core / 12-thread CPU, 4 on other 6-core / 12-thread CPUs) | `engine/crates/larp-gpu/src/pipeline/make.rs` |
| Profile GPU passes | `LARP_CARD_TIMES=1` | per-pass GPU times in `console.log` |
| Present on its own queue | `LARP_PRESENT_QUEUE=1` (experimental) | `engine/crates/larp-gpu/src/present_queue.rs` |
| Light list lock | `LARP_LIST_LOCK=light` (on) | `engine/crates/larp-gpu/src/reclock.rs` |
| View cache | `LARP_VIEW_CACHE=1` (auto: CPU-bound PCs) | `engine/crates/larp-gpu/src/descriptor.rs` |
| Game threads at full speed | `LARP_THREAD_QOS=1` (on) | `engine/crates/larp-gpu/src/qos.rs` |
| DirectStorage workers | `LARP_DSTORAGE_WORKERS` | `engine/crates/larp-hle/src/modules/dstorage.rs` |
| Faster first compile | `LARP_PIPELINE_HOLD_PRIORITY=normal` | `engine/crates/larp-gpu/src/pipeline/make.rs` |
| Process priority Normal / Above normal / High | Windows priority class, set by the launcher on `LnwZaTH.exe` once it starts. Keep Normal: the engine sets its own thread priorities, and a higher class lifts the compile workers too | `LnwZaTH.ps1` |

What is measured and what is not:

- `free` vs `fast` on hybrid Intel: `free` was 52% faster on a Core Ultra 245KF in an upstream report. On 6 P-core parts (12600K, 13400F, 14400F) `fast` binds nothing anyway (the engine binds only when the P-cores have 14+ threads), so the two are the same there.
- **P/E** mode and **Compile workers in play** are LnwZaTH's own and untested. Use the performance log to A/B test them (same place, same settings, a few minutes each).
- Wave size: the engine runs wave64 on RDNA cards. Don't set `env.LARP_HOST_MAX_WAVE=32` (wave32 is slower on RDNA4). The launcher warns if it's set.

**Unclean exit.** The launcher writes `cache\.lnwzath-running` while the game runs. If it's still there at the next start (power loss, or the game was killed), the launcher offers to move the shader cache aside to `cache.quarantine-<date>` (it keeps the last two) and removes leftover `*.tmp` files. The engine already writes its cache files whole (temporary file, then rename; blobs carry a length and hash), so keeping the cache is normally fine. `unclean_exit_check=0` turns the question off.

**Memory defaults.** The launcher sets `LARP_KEPT_MIPS_MB=256` (unused mip levels kept on the card; a 50-minute test on a 12 GB card took the 1% low from 13.9 to 21.1 FPS, at a slightly longer median frame) and `LARP_OWNERLESS_VIEWS=1048576` (the engine's cap on view entries nothing frees, stated explicitly). `stream_budget=auto` leaves the streaming budget to the engine (it sizes it on cards under 10 GB) unless the preset has one. It never sets `LARP_KEEP_GRAPHICS_PIPELINES`, and drops it from `env.*` on PCs with less than 64 GB of RAM. The engine also stops keeping new pipelines when free RAM stays under 12.5% for 20 seconds. The launcher warns when the game folder is on a hard disk, a USB drive or a network share (`disk_check=0` turns that off). All of these can be changed in `LnwZaTH.ini`.

## NVIDIA RTX 4070 12 GB tuning

> ไทย: ค่าเริ่มต้นสำหรับ RTX 4070 12GB คือพรีเซ็ต **สมดุล** (โปรไฟล์ Series S + DLSS Quality),
> 1440p, Frame Gen 2x (DLSS FG ถ้ามี DLL ไม่งั้น FSR FG) และ Shader heap ของ NVIDIA 2048 MiB

| Preset | Console profile | Upscaler | Notes |
|---|---|---|---|
| RTX 4070 12GB - Quality | Series X | DLSS Quality | `stream_budget 3000` (Series X on 12 GB needs a budget). Best picture, more VRAM pressure |
| RTX 4070 12GB - Balanced (auto default) | Series S | DLSS Quality | The most stable profile on 10-12 GB cards in the engine docs and in user reports |
| RTX 4070 12GB - Performance | Series S | DLSS Balanced | For 4K output or heavy scenes |
| Auto | picked at start | | NVIDIA 12 GB+ -> Balanced, AMD 16 GB -> RX Quality, under 11 GB -> 8 GB preset, weak PC -> Low-end |

What the launcher does on an NVIDIA card:

- **GPU vendor detection** (PCI vendor id, then the name): NVIDIA rules on NVIDIA, the AMD rules (wave64, the 8-worker compile cap, Anti-Lag 2, FSR 4) only on AMD. An AMD preset on an NVIDIA card is swapped for the matching RTX preset and the other way round.
- **DLSS** when `bin\dlss\nvngx_dlss.dll` is there (`LARP_DLSS_PATH`), else FSR. Reflex stays on (engine default).
- **Frame generation:** RTX 40 has DLSS frame generation **2x only** (no multi frame generation). Auto uses DLSS FG 2x (needs `nvngx_dlssg.dll` and Hardware-accelerated GPU scheduling) over a real cap of 30 or 40; 3x/4x use the engine's MVFG. Community reports on RTX 4070: 2x is stable, more than 2x is not.
- **NVIDIA shader heap check.** The driver keeps compiled pipelines in a 512 MiB heap by default; filling it ends in `0x887A0005` (device removed) crashes. The launcher reads it (`LnwZaTH.exe nv-profile`, no admin) and warns when it is under 2048 MiB (1024 under 11 GB); **PC check -> Set heap** fixes it with one admin prompt. It also warns about duplicate game profiles in NVIDIA Profile Inspector (a reported cause of crashes 1-2 minutes in).
- **NVIDIA DXCache working-set trimmer** (engine, ported): after bursts of pipeline creation (and a few times in the first minutes, or early when free RAM stays under 2 GiB) the driver's mapped shader-cache pages are handed back from the working set; the files stay on disk. This keeps 16 GB PCs away from paging stalls. `LARP_DRIVER_CACHE_TRIM=0` turns it off, `report` only logs.
- **Memory:** `LARP_KEPT_MIPS_MB=256` stays (it was measured on a 12 GB card). `nv_heap_check=0` turns the heap check off.

## CPU assist (weak CPU + strong GPU)

> ไทย: โหมด **ช่วย CPU** สำหรับ CPU อ่อนแต่การ์ดจอแรง (เช่น i5-9400F 6 คอร์ 6 เธรด + RTX 4070)
> เปิดเองอัตโนมัติ ใช้ Frame Gen 2x บนเพดานเฟรมจริงที่ CPU รับไหว ลดเฉพาะงานของ CPU
> (ระยะการแสดงผล, จำนวนคนและรถ, เงาไกล, กระจก/การสะท้อน, พาร์ติเคิล) ไม่ลดภาพฝั่งการ์ดจอ
> ปิดโหมดแล้วค่าที่เปลี่ยนจะกลับเป็นเดิม **โหมดนี้ทำให้ CPU เร็วขึ้นไม่ได้ แค่ซ่อนและกระจายภาระ**

Toggle **CPU assist** on the main tab (`cpu_assist=auto|on|off`). **Auto** turns it on when the CPU has 6 threads (or 8 without hybrid cores), or is an older generation (Intel Core 2nd-9th gen, Ryzen 1000/2000), *and* the GPU is a supported card with 8 GB or more; also when the last analysed session was CPU-bound with the GPU under 75% busy.

| Part | What it does | Why |
|---|---|---|
| Frame plan | Frame generation 2x over a real cap the CPU holds: 30, or 40/60 when the last session held it (the game's cap has 30/40/60 steps, no 45). DLSS FG on RTX 40/50 with the DLL, else FSR FG. 3x/4x (MVFG) only when you pick it. Never above your Max FPS | The visible rate comes from the GPU; a locked, held cap paces better than a cap the CPU misses |
| Pacing | Even frame pacing on (`LARP_EVEN_PACING=1`) | Frame pacing over raw FPS |
| Settings mode `cpu-assist` | `object_detail_distance 0.75`, `grass_lod 0.5`, grass/long shadows down, local shadows, reflections and mirrors medium, `vehicle_hd_count 2`, `particle_quality medium`, **crowd density 65%**, **traffic density 75%** | Only CPU-side work: fewer draws, shadow casters and scene re-renders, fewer peds/cars to simulate. Textures, resolution, upscaler, RT and volumetrics are not touched |
| Crowd / traffic density | New F10 rows *Crowd density* / *Traffic density* (`crowd_density`, `traffic_density`, live; game build 1.0.2.1 only, elsewhere they stay at 100%) | Ported engine hooks on the title's population density getters |
| Threads | `LARP_PLAY_WORKERS=2` on 6 threads (3 on 8), `LARP_DSTORAGE_WORKERS=4`; priority stays Normal; no core binding on non-hybrid CPUs | Fewer background threads competing with the game's frame threads; a higher priority class would lift the compile workers too |
| Caches | Nothing is cleared; the shader cache is reset only when the exe or the driver changes, as before | A warm cache avoids compile stutter |

Turning it off (or Auto deciding it is not needed) puts every changed `settings.ini` value back to what it was before (the same mode bookkeeping as the performance modes; F10 changes you made since are kept). The frame plan and thread variables are per launch only.

Honest limits: it cannot create CPU performance. Frame generation hides the low real rate (input latency still follows the real rate), the cuts remove CPU work in busy streets, and the thread changes spread the remaining load. Scenes with 10-12k draws per frame stay CPU-bound.

## PC check, crash advice and weak PCs

> ไทย: ปุ่ม **ตรวจเครื่อง** แสดงการ์ดจอ ไดรเวอร์ HAGS Shader heap DLL ของ DLSS/FSR RAM pagefile
> AVX2 Windows พื้นที่ดิสก์ และโอเวอร์เลย์ที่อาจชนกัน หลังเกมแครชจะมีคำแนะนำภาษาไทยและบันทึกไว้ใน logs\crash
> เครื่องสเปกต่ำหรือการ์ดจอไม่รองรับ ตัวเปิดเกมจะยังเปิดได้และบอกเหตุผล ไม่แครช

- **PC check** (main tab): GPU and other GPUs, driver, Hardware-accelerated GPU scheduling, NVIDIA shader heap and duplicate profiles, DLSS / DLSS-FG / FSR / SDL3 files (presence, size and SHA-256 against pinned versions, with **Download runtime files...** for missing ones), `bin\shader-replace`, RAM and pagefile, AVX2, CPU, Windows build, free disk space, game disk, overlays and input tools known to conflict (RTSS, Afterburner, DS4Windows, reWASD, Overwolf, x360ce).
- **Pre-flight before PLAY:** the launcher checks the files the chosen settings need and the game folder (title executable, `.rpf` archives, `data\ttdb\graphics\ttdb_graphics.ttpf`, read-only). Missing runtime files are downloaded to a temporary file, hash-checked and only then moved into place; a failed download asks before starting the game. Log: `logs\runtimes.log`.
- **Crash advice:** after a crash the console shows what the exit code usually means (device removed, access violation, out of memory, ...) and what to try, and saves it as `logs\crash\<time>-advice.txt`.
- **Weak or unsupported PCs** (integrated or old GPU, under 12 GB RAM, under 8 threads, no AVX2): the launcher still opens, shows one Thai/English message and uses the **Low-end** preset (Series S, performance upscaling, no frame generation, 30 FPS). An unsupported GPU asks before starting. If the window cannot open, the launcher falls back to console mode.

**Community-reported fixes** (technical reports only):

- RTX 4070 12 GB: Series S profile, DLSS Quality/Balanced, frame generation 2x, 30 FPS lock when it crashes, shader heap 2048 MiB.
- Crashes after 1-2 minutes: shader heap 2048, delete duplicate Profile Inspector profiles, or FG off + 30 cap; check temperatures.
- 16 GB RAM with DLAA/native: page-in crashes. Use an upscaler and keep the pagefile system managed.
- Artifacts after an update: a stale pipeline cache. LnwZaTH resets the cache when the exe or the driver changes.
- Black boxes on RTX 40 with *promoted bindings*: that engine option is not used here.
- RTX 4070 *laptop* (8 GB): use the 8 GB preset (Auto picks it).

## RX 9060 XT 16 GB tuning (AMD)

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
LnwZaTH-System.ps1     GPU vendor/arch detection, hardware guard, PC check, NVIDIA heap, crash advice
LnwZaTH-Runtimes.ps1   pre-flight runtime check (SHA-256) and verified download of missing runtime files
LnwZaTH-LangPack.ps1   language packs (mangkon1/LnwZaTHSUB): catalog, SHA-256 verified download, staging under <game folder>\LnwZaTH_LangPacks\, removal
LnwZaTH.settings-catalog.txt   every settings.ini option (generated)
LnwZaTH.default.ini    default settings (your copy: LnwZaTH.ini, not committed)
build-LnwZaTH.cmd      builds engine\ into bin\ (release profile: opt-level 3, fat LTO, 1 codegen unit; slower to build)
assets\                images
tools\rpf\             scripts to export and repack text in .rpf archives (see tools\rpf\README.md; outputs stay out of git)
engine\                all source code (Rust workspace, shaders, tools, docs)
bin\ cache\ data\ logs\ mods\   created at runtime (ignored by git); logs\perf\ and logs\crash\ inside logs\
```

Engine variables and troubleshooting: `engine/docs/environment-variables.md`,
`engine/docs/troubleshooting-and-crashes.md`.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
