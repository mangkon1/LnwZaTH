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

