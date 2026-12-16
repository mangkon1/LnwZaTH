# LnwZaTH: CPU work, what was done and what is planned

Target: mid-range CPUs such as the i5-12400F (6 cores / 12 threads, all alike) and hybrid
Intel parts (12600K, 12700F, 13400F, 14400F). Nothing below was run in game. The engine
passes `cargo check` for `x86_64-pc-windows-msvc`, and the shader crate's unit tests pass.

## Done in round 4

| Change | Where | Evidence |
|---|---|---|
| Engine on the AMD v1.3.1 line plus 11 CPU commits from upstream main (WaitOnAddress fence waits, heap-span cache, pipeline dedup, VRAM diagnostics, ...) | `engine/` | upstream measurements in each commit |
| PR #4413: the frame waits up to 10 ms for asked-for pipelines on AMD, and 2 compile workers are kept for them | `pipeline/make.rs` | RX 9060 XT runs in the PR |
| PR #4666: `LARP_CORES=fast` binds nothing when the fastest class has fewer than 14 hardware threads | `larp-hle/.../placement.rs` | upstream |
| PR #4297 (#1232): presents on a queue of their own, `LARP_PRESENT_QUEUE=1` (off by default on AMD) | `present_queue.rs`, `dlssfg.rs` | NVIDIA only |
| #386: shader `0a5ecfee6b79e13b` keeps WaveSize(64) when the host is forced to wave32 | `larp-shader` by_hash | #3949: 0.67 -> 0.17 ms |
| `LARP_BACKGROUND_CORES=efficient`: compile and DirectStorage workers on E-cores once in play | `placement.rs`, `make.rs`, `dstorage.rs` | none (ours) |
| `LARP_PLAY_WORKERS=<n>`: fewer compile workers once in play | `make.rs` | none (ours) |
| Release profile: opt-level 3, fat LTO, codegen-units 1 | `Cargo.toml` | #4709's own fat-LTO test showed no gain; harmless |

Skipped from the port list: `3cc1517` and `c63f598` (they conflict in `larp-shader/src/emit/bitcode/opt.rs` with the AMD line's `heap_index_kinds` merge; a wrong merge there miscompiles shaders). Already in v1.3.1: `2fb7dd3`, `ffc5094`, `0c5a9eb`, `67f33f4`, `1243a7b`. #4261 has no upstream commit; `549b0df` (heap span cache) covers the same pass.

## Checked, already present

- v1.1.9 CPU fixes: #868 lock-free `RangeSet` (`regions.rs`), #899 AVX2 `changed_runs` (`shadow.rs`), #866 DirectStorage scratch reuse, #926 "each buffer object once per submission" (`host.rs`), #1602 heap-feed coalescing.
- #3028 (heap-view span ends) was closed in favour of #4178, which is `549b0df` (ported).
- Pipeline cache writes are already whole-file: `larp-pipeline/src/cache.rs`, `pipeline/blobs.rs` and `pipeline/manifest.rs` write to a temporary name and rename. Blobs carry tag + length + 16 bytes of blake3. A damaged blob is counted and compiled again. `pipeline/created.rs` appends records and, on reading, cuts the file back to its last whole record (`set_len`). So no engine change was needed. The launcher adds an unclean-exit marker and quarantine, and removes leftover `*.tmp` files.

## Where the CPU time goes per draw (verified in code)

1. **Every command is a call.** `list.rs`: the title's inlined code writes packets only while
   the list's put pointer is below its limits. Our `List` keeps `put: [u64; 5]` all zero, so
   every command goes through the function table (`LIST_FUNCTIONS` / `NEWER_LIST_FUNCTIONS`).
   This is true (the DeepWiki claim checks out). Each method then locks `List::state`
   (`Mutex<draw::State>`) to record. An uncontended lock and unlock costs about 20 ns, so at
   10k draws and ~10 calls per draw that is about 2 ms per frame at most (an estimate).
   *Plan:* a list is recorded by one thread at a time (D3D12 rule). Replace the mutex with a
   recording-thread check plus `UnsafeCell` behind a debug assertion. Medium risk; it needs a
   run with `LARP_*` validation. Accepting the inline packets instead (a non-zero limit and
   decoding the title's packet format in batches) would remove the call per command. That is
   very large: the packet format would have to be reverse-engineered. Not planned.
2. **View creation (#681).** `descriptor.rs`: `create_*` -> `record()` -> `write_record` ->
   `words_for` locks the global `VIEWS` mutex for views that are not inline, then `mirror()`
   writes the host slot. `placed_record` remakes host slots for placed resources.
   *Plan (not implemented: no way to test here):*
   a. A per-thread cache of `View -> words` that is checked against a generation counter
      bumped when `VIEWS` evicts. The global lock is then only taken on a miss.
   b. Skip `mirror()` when the record's bytes are unchanged. This needs care, because
      `placed_record` must still remake slots whose resource moved.
   c. vkd3d-style: for copies between descriptor heaps, copy the records with `memcpy` and
      batch the host `CopyDescriptors` calls instead of re-creating each view.
   A table-list cache (#4379) was not done: it hit 4% in the upstream measurement.
3. **Draw bind.** `draw.rs` `State::prepare` already skips unchanged heaps, root signature
   and PSO. Left: root-argument re-upload when only one table changed (measure first with
   `LARP_CARD_TIMES` + Tracy).

## Serialization points (for spreading work across cores)

- `VIEWS` (`descriptor.rs`): one global mutex for view records. See plan 2a.
- `host.rs` submission (`submit`, `SUBMISSION_US`): lists are submitted one at a time from
  the title's submitting thread, with one `ExecuteCommandLists` per list (`host.rs` ~8305,
  ~8383, ~8768). *Plan:* merge consecutive lists without a fence or wait between them into one
  `ExecuteCommandLists` call (larp-xmem does this). Low to medium risk, but it needs a check
  that no per-list fence is signalled in between.
- `SUBMIT_WINDOW` and the regions `RwLock` are short. They don't look hot in the upstream
  Tracy captures.
- Recording itself already runs on the title's own threads (one per list). The engine does
  not serialize recording beyond the locks above.

## larp-xmem techniques (Linux/RADV fork), and what applies here

| Technique | Status |
|---|---|
| Background mip texture pre-creation, non-blocking mip trim | Not ported: large and tied to its detile workers. Candidate after the v1.3.x mip changes settle |
| Merged `ExecuteCommandLists` | Planned (above) |
| Fed heap through ReBAR (GPU upload heap) | Upstream already uses GPU upload heaps on Windows 11 24H2 with Smart Access Memory |
| Spreading workers by physical core | Partly covered: `LARP_CORES` plus `LARP_BACKGROUND_CORES`. A per-physical-core spread for the compile workers is a later option |

## Intel hybrid notes

- Placement reads `EfficiencyClass` from `GetLogicalProcessorInformationEx`. The highest
  class is P-cores.
- Upstream evidence: `free` beat `fast` by 52% on a Core Ultra 245KF (#4253). With #4666, 6
  P-core parts (12 threads < 14) bind nothing under `fast` either. So on 12600K, 13400F and
  14400F, `fast` = `free` for the frame threads. Only `pe` (`LARP_BACKGROUND_CORES`) changes
  anything there: it moves compile and DirectStorage workers to the E-cores once in play.
- On a 12400F (no E-cores) the background option binds nothing. `LARP_PLAY_WORKERS=4`
  (launcher Auto) is the only placement-side change. It is a guess.

## Memory and stability (round 4, steer 4)

| Item | Status |
|---|---|
| #795 placed-view padding, `draw::Built` and `PLACED_RAW` leaks | Already in v1.3.1 (`a3e5531`) |
| #826 cap ownerless views (`LARP_OWNERLESS_VIEWS`, default 1048576) | Already in v1.3.1 (`97bf394`, `76b9084`) |
| #1450 tiered WDDM residency priorities | Already in v1.3.1 (`6308c71`) |
| #1122 auto-lower stream budget on cards under 10 GiB | Already in v1.3.1 (`a086408`) |
| #1162 gate new card copies on a host RAM floor | Already in v1.3.1 (`e15cd81`) |
| #3169 pack small host copies four to a 256 KiB heap (AMD, under 10 GB) | Already in v1.3.1 (`ea37180`) |
| #4355 fsync pipeline-cache writes; a 0-byte entry is a miss | Ported (`larp-pipeline/src/cache.rs`) |
| #4117 pause pipeline keeping when free physical RAM < 12.5% | Ported, plus a 20 s two-sample confirmation from the PR's review data |
| larp-amd #714 / #834 kept-mip cap 256 MB | Launcher default `LARP_KEPT_MIPS_MB=256` (the engine variable already exists; no engine change) |
| larp-xmem 1.5.2/1.5.3 VRAM leak (async mip / texture recorders) | Not applicable: this engine has no async mip recorder (`LARP_ASYNC_MIPS_RECORD` does not exist here) |

## Round 6: CPU assist (weak CPU + strong GPU)

Reference PC: i5-9400F (6C/6T, no SMT, no E-cores) + RTX 4070 12 GB + 32 GB. The launcher
(`Get-CpuAssist`, `Get-AssistPlan`, `Get-AssistEnv` in `LnwZaTH.ps1`) turns it on when the
CPU has <= 6 threads (or <= 8 without hybrid cores) or is Intel 2nd-9th gen / Ryzen 1000-2000,
and the GPU is supported with >= 8 GB; or when the last analysed session was CPU-bound with
the GPU under 75% busy.

- Frame plan: FG 2x over a held real cap (30, 40 or 60 from the last session; `frame_rate`
  has no 45 step). DLSS FG on Ada/Blackwell with `nvngx_dlssg.dll`, else FSR FG. MVFG only
  when chosen. Even pacing on.
- Settings mode `cpu-assist` (`$ModeSettings`): the cpu-saver CPU cuts minus the RT change,
  plus `particle_quality medium`, `crowd_density 65%`, `traffic_density 75%` (population
  hooks in `crates/larp-hle/src/population.rs`, ported). GPU-side keys untouched.
- Threads: `LARP_PLAY_WORKERS` 2 (6 threads) / 3, `LARP_DSTORAGE_WORKERS=4`; priority Normal;
  no binding on non-hybrid CPUs. Caches are not cleared.
- Restore: the `mode.<key>` bookkeeping of `Get-ModeWrites` writes the original values back
  when the mode is off. Verified with a settings.ini round trip.
- Limit: it cannot make the CPU faster; FG latency follows the real rate.


## Round 10: CPU-bound PCs (strong card, CPU as the bottleneck)

Reference PCs: RTX 4070 12 GB with an i5-9400F (6C/6T), i5-10400F, Ryzen 5 3600, Ryzen 5 5600
or i5-12400F. Goal: when the CPU is the limit, spend less CPU per frame, keep the frame's
threads on the best cores, and turn spare GPU time into picture, never the other way round.
Nothing below was run in game. Engine: the `larp-gpu` and `larp-hle` unit tests were built for
`x86_64-pc-windows-msvc` (cargo-xwin, static CRT) and run under Wine on the build box; the
new tests pass and the only failures are the two shader-compiler tests that also fail there
on round 9 (Wine has no DXC/D3DCompile back end). "Expected saving" figures are estimates
from the code, not measurements.

### Engine

| Change | Toggle (env / ini) | Launcher default | Expected CPU saving | Risk |
|---|---|---|---|---|
| Light lock on each command list's draw state (`reclock.rs`): a compare-and-swap to take it and a release store to give it back, spin then yield under contention; same exclusion as the mutex, no poison handling (a panic in a recording call already ends the title) | `LARP_LIST_LOCK=light` / `list_lock` = auto, light, std | on (auto = light) for every PC | Small: one locked instruction and the poison check less per recorded command (`list::with_state` runs for each command). Some tens of microseconds per frame at a few thousand commands; well under 1% of a 33 ms CPU frame | Low. Unit test: 8 threads x 20 000 locked updates in both modes, none lost. `std` restores the old mutex |
| Per-thread cache of descriptor view entries (`descriptor.rs`, `mod view_cache`): views of resources and samplers skip the global views lock when the thread already looked the view up; the cache is dropped when any entry leaves the table (an epoch bumped under the lock in `forget` and `free_ownerless`), at most 8192 views per thread | `LARP_VIEW_CACHE=1` / `view_cache` = auto, on, off | on for CPU-bound PCs only (auto: strong card + low/entry CPU tier, or fewer than 8 threads) | Depends on how many threads write descriptors at once: the global views lock is taken for every resource view and sampler the title makes. Saves the lock and the shared map lookup on a hit, and the waiting when threads collide. Unmeasured; estimated 0-3% of the frame's CPU time where several title threads write views | Medium-low. A hit returns the same words the locked lookup gives (argued in the module comment; a race test of the epoch rule is in `view_cache_hits_until_an_entry_leaves_the_table`). Not run in game, so it stays off on PCs that are not CPU-bound; `view_cache=on` turns it on everywhere, `off` nowhere |
| Thread QoS (`qos.rs`): the process and the frame threads (title threads, the layer's frame threads) get EcoQoS off explicitly and timer-resolution requests honoured; on hybrid Intel CPUs, compile and DirectStorage workers get EcoQoS while in play, so Windows prefers E-cores for them; a compile worker a draw waits for is raised back | `LARP_THREAD_QOS=1` / `thread_qos` = 1, 0 | on | 0 on desktop CPUs with all cores alike (nothing is set for background threads there). On hybrid CPUs and laptops: keeps the frame threads from being slowed as background work and leaves P-cores to them. Unmeasured | Low. `SetThreadInformation` / `SetProcessInformation` with `ThreadPowerThrottling` / `ProcessPowerThrottling`: per process, no admin, nothing in the system or registry; Windows drops it when the process ends. Worst case: compile in play is slower on E-cores (the waited-for worker is raised) |
| Merging the layer's own `ExecuteCommandLists` calls | none | not done | - | Not implemented. The title's lists are already sent as one call per submission (`send_lists` / `send_groups` in `host.rs`, split only at fence marks). The remaining single-list calls are the layer's upload and copy lists; each is followed by a clock `Signal`, and several rely on the state decay at an `ExecuteCommandLists` boundary ("every buffer starts it in the common state"). Merging them would move work across `Signal` / `Wait` / `UpdateTileMappings` and change resource states. No toggle was added for a change that was not made |

Threads (launcher, `Get-CpuTune` / `Get-AssistEnv`): compile workers in play (`LARP_PLAY_WORKERS`)
2 on CPUs with 6 threads or fewer, 3 on a low-tier 6-core / 12-thread CPU (i5-10400F,
Ryzen 5 3600), 4 on the other 6-core / 12-thread ones (Ryzen 5 5600, i5-12400F);
DirectStorage workers 3 on 6 threads or fewer. Hybrid Intel keeps `LARP_CORES=free`
(round 5) plus the QoS above. Risk: a scene with many new shaders compiles more slowly in
play; the frame waits up to 10 ms for a pipeline it needs (PR #4413) and that worker is raised.

### Launcher

- **CPU tier** (`Get-CpuTier`, `LnwZaTH-System.ps1`): a rough per-core speed by family from
  the name (Intel 2nd-5th gen 0.75-0.9, 6th-10th 1.0, 11th 1.15, 12th 1.35, 13th-14th 1.4,
  Core Ultra 1/2 1.35/1.45; Ryzen 1000 0.85, 2000 0.9, 3000 1.0 (APU 0.9), 4000 1.2,
  5000/6000 1.25, 7000/8000 1.4, 9000 1.5; X3D x1.15) times cores (P-cores + 0.3 x SMT threads + 0.2 x
  E-cores, each up to 8). Entry < 5, low < 8.5, mid < 12, high above. i5-9400F 6.0 low,
  i5-10400F 7.8 low, Ryzen 5 3600 7.8 low, Ryzen 5 5600 9.8 mid, i5-12400F 10.5 mid,
  i5-12600K 11.6 mid, Ryzen 7 5800X3D 15 high, 7800X3D 16.7 high. A rough class for defaults,
  not a benchmark. The tier does not turn on the CPU-assist settings cuts (those keep their
  round-6 rule); it drives the engine helpers above, the worker counts and the main-window line.
- **Bottleneck**: the analyzer writes `bottleneck` (cpu / gpu / none / mixed), `headroom`
  (up / down / hold) and a TH/EN line to `analysis.json` and the report. The main window shows
  one line: "เครื่องนี้ติดที่ CPU — ปรับให้แล้ว" / "This PC is CPU-limited - adjusted for it", with
  "...and the spare GPU now makes the picture sharper" when a step was taken, "ติดที่การ์ดจอ —
  ลดภาระการ์ดแล้ว" when GPU-bound, and before any session on a CPU-bound PC "CPU รุ่นนี้มักเป็น
  คอขวด (คะแนน n) — ปรับให้แล้ว".
- **Spare GPU into picture** (`gpu_headroom=auto`, `Update-HeadroomStep`, `Get-EffectiveScale`):
  after a session that was CPU-bound or at its cap with the GPU under 70% busy, few stutters
  and VRAM fine, the next launch takes the upscaler one step sharper (quality -> ultra quality
  -> native); a GPU-bound session (or GPU over 92% busy, or VRAM tight) takes one step back and
  that step is not tried again until the preset, resolution or card changes. Never below the
  preset's own step, so the picture only goes up. Ceiling by memory: under 24 GB RAM (or a card
  under 10 GB) it stops at 'quality', because DLAA/native with 16 GB RAM gave page-in crashes;
  'native' needs 32 GB RAM, a 12 GB+ card and the Series X profile. So a 16 GB PC gets no step
  on the balanced/quality presets (they are already at 'quality'). Not done: a higher output
  resolution (it changes the window/monitor setup, so it stays the user's choice).

What is verified: the PowerShell parses, the card simulation
(`4070 + 9400F / 10400F / 3600 / 5600 / 12400F / 12600K`, 16 and 32 GB, five sessions) gives the
values above, the engine builds and its tests pass under Wine. What is not: any frame time,
FPS or CPU-time change in game, on any of these PCs.
