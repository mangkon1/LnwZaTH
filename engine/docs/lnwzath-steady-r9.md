# LnwZaTH round 9: steady FPS first

Goal (owner, round 9): steady frame times and few stutters at the same picture, not a higher
peak. Every change below is timing, thread or measurement work. Nothing changes what is drawn:
no preset, upscaler, resolution or settings.ini picture key was touched.

Legend: **verified** = builds (cargo-xwin, static CRT), unit-tested, or traced in code;
**unmeasured** = not yet timed in the game on a real PC.

## 1. Frame pacing

### What the engine had (audit)

- `crates/larp-gpu/src/frame.rs`: the title's frame clock. A tick grid at the selected interval
  (the title's request, or the settings' `frame_rate` above 60). Ticks are absolute, so lateness
  does not add up.
- `LARP_EVEN_PACING=1` (launcher default on): a frame begins one interval after the last began,
  never sooner to catch up after a late one.
- The wait itself was `std::thread::sleep`. Rust's std uses a high-resolution waitable timer on
  current Windows, but it still wakes a variable few hundred microseconds late (more under
  load, and 1-15.6 ms where that timer is missing), a different amount every frame.
- Presents: `Present(0, ALLOW_TEARING when supported)` from the host (`host.rs`, `dlssfg.rs`),
  so a VRR screen follows the frame clock. NVIDIA: the swap chain gets its own queue by default
  (`present_queue.rs`, issue #173: frame generation's pictures otherwise land in pairs).

### What changed

- New `crates/larp-gpu/src/pacing.rs`, used by `frame::wait`'s blocking path:
  a per-thread high-resolution waitable timer (`CreateWaitableTimerExW` +
  `CREATE_WAITABLE_TIMER_HIGH_RESOLUTION`) sleeps until 1 ms before the tick, then a spin
  (yielding while > 200 us remain) to the tick. Falls back to a plain sleep where the timer
  can't be made. `LARP_PRECISE_PACING=1` turns it on; `LARP_PRECISE_PACING_SPIN_US` (0-4000,
  default 1000) sets the tail. Cost: at most the tail of one core per frame (about 3% of a core
  at 30 FPS), mostly yielded.
- The even-pacing schedule update moved into `pacing::next_begin` (same rule, now unit-tested).
- Launcher: `precise_pacing=1` (new ini key, default on) sets `LARP_PRECISE_PACING=1` whenever
  even pacing is on. The quick toggle is now named "Steady frame lock / ล็อกเฟรมให้นิ่ง".
- Steady caps (`Get-SteadyBase` in `LnwZaTH.ps1`): the auto frame plan's 40-real-FPS rows
  (Max FPS 90/120/144 with FG 2x, NVIDIA RTX 40/50 and AMD) now start at **30 real x 2 = 60**.
  They go to 40 x 2 = 80 only after an analysed session that ran at a 40+ cap and still held
  ~40 in its slow seconds (`real_fps_p5 >= 38`, at most 6 stutters a minute). 40 stays one
  click away (Advanced, frame generation 2x). CPU assist's base now reads the same slow-second
  figure instead of the average.
- Refresh fit: the shown rate (cap x multiplier) is never above the refresh rate, and under
  100 Hz (often a fixed-refresh screen) it must divide it (60 on 60 Hz: yes; 80 on 75 Hz: no, so
  60). On 120/144/165 Hz screens VRR is assumed.
- The present queue default was left as it is (engine: on with an NVIDIA card alone, off on
  AMD). Changing it on AMD would need a measured run.

### Verified / unmeasured

| Item | Status |
|---|---|
| `pacing.rs` builds for Windows (cargo-xwin, static CRT); exe imports `CreateWaitableTimerExW` | verified |
| Unit tests: wait ends at or just after the deadline (< 3 ms worst, 20 runs); even-begin rule | verified (Linux host; the timer path is the plain-sleep fallback there) |
| Box measurement, 150 waits of 16.67 ms (Linux, not Windows): plain sleep late 66 us mean / 141 us max; timer + spin 1 us mean / 40 us max | measured on the box only |
| Frame-time spread in the game on Windows | **unmeasured** |
| Card simulation (`Get-SteadyBase`): no history = 30 x 2 = 60 on every FG card; a held-40 session = 80 on Smoothest/Balanced; 75 Hz screen stays 60 | verified (dry-run table) |

## 2. Stutter sources (audit)

| Source | State in this engine | Round 9 |
|---|---|---|
| Shader / pipeline compiles | Persistent pipeline cache on disk, written whole and fsync'd (`larp-pipeline/src/cache.rs`, `pipeline/blobs.rs`); a warm manifest of last run's pipelines (`pipeline/manifest.rs`, `warm-manifest-v1.bin`) so the next start passes over pipelines already on disk; compiles run on background workers (`LARP_PRELOAD_THREADS`, `LARP_PLAY_WORKERS` in play) at below-normal priority; a pause of pipeline keeping under RAM pressure | Already there; no change. The analyzer still splits hitches "while compiling" from the rest |
| DirectStorage / streaming | Workers capped by RAM (4 at <= 16 GB ... 24), below-normal priority, placed on E-cores with `LARP_BACKGROUND_CORES`; launcher uses 4 on <= 8-thread CPUs | Already there; no change |
| Per-command `List::state` mutex | `list.rs` | **Not changed**: the safe version (UnsafeCell + recording-thread check) can't be proven race-free without a run |
| One `ExecuteCommandLists` per list | `host.rs` | **Not changed**: merging needs proof that no fence is signalled between lists; a mistake shows as corruption |
| Global `VIEWS` mutex | `descriptor.rs` | **Not changed**: per-thread cache needs a generation counter and a run to verify |

These three CPU items stay in `lnwzath-cpu-plan.md` as candidates for a round with a measured
A/B on the user's PC.

## 3. Measurement

- Engine (`perflog.rs`): every real frame's time is now also added to exact running moments.
  `summary.json` gets a `steadiness` block: `frame_ms_mean`, `frame_ms_std`, `frame_ms_p99`,
  `frame_to_frame_ms` (mean |frame - previous frame|), `stutters` (frames over 2x the median),
  `stutters_per_min`, `stability_score`, `precise_pacing`, `even_pacing`. It already had
  `avg_fps`, `low_1pct_fps`, `low_01pct_fps` and p50/p95/p99/p99.9. `perf.csv` gains `std_ms`
  and `stutters` per second (new columns at the end).
- Stability score 0-100 = 50 x (1% low / average) + 30 x (1 - CV / 0.5) + 20 x (1 - stutters a
  minute / 30), each part clamped to 0..1. A locked 30 with 0.5 ms spread scores ~98; a ragged
  run of the same average scores ~34 (tests and box sample).
- Analyzer (`LnwZaTH-Analyze.ps1`): a steadiness table in every report, and an A/B:
  `-Compare <session|csv>` and `-FrameTimes <csv>` (PresentMon / CapFrameX `MsBetweenPresents`,
  or `frame_ms` / `FrameTime`). For a fair comparison with another build, capture both runs with
  the same tool (e.g. PresentMon) in the same scene. `analysis.json` gains `real_fps_p5`,
  `low_01pct_fps`, `frame_ms_std`, `frame_ms_p99`, `stutters_per_min`, `stability_score`.

## 4. UI

- Main window subtitle: "... Steady frame lock: even FPS, same picture." /
  "... · ล็อกเฟรมให้นิ่ง ภาพสวยเท่าเดิม".
- Cards: "Steady 60 FPS · Frame Gen 2x" / "นิ่ง 60 FPS" when even pacing is on (it is for every
  experience); "Up to ..." only when the user turned it off.
- Quick toggle: "Steady frame lock (even pacing, precise timer)" / "ล็อกเฟรมให้นิ่ง (เกลี่ยเฟรม + จับเวลาละเอียด)".
