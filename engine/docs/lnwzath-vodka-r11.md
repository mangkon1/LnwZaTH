# LnwZaTH Round 11 — Engine Stability, NVIDIA & CPU Improvements

Round 11 brings targeted engine fixes focused on **NVIDIA RTX 4070** shader-cache behavior, **CPU bottleneck** reduction on 6–12-thread and hybrid CPUs, **drift-free frame pacing**, and **crash/streaming resilience**, reconciled cleanly with LnwZaTH Rounds 9–10 (`pacing.rs`, `qos.rs`, `drivercache.rs`, and `nvprofile.rs`).

All changes are static-CRT Windows x64 (`x86_64-pc-windows-msvc`). Subtitles/OCR are intentionally omitted.

## Ported & Integrated

1. **Async background logging (`crates/larp-core/src/logging.rs`, `apps/larp/src/main.rs`, `crates/larp-loader/src/threads.rs`, `crates/larp-hle/src/modules/{lifecycle,kernel}.rs`)**
   - Replaces synchronous per-line file writes on hot gameplay/render threads with a bounded background writer thread (`LARP_SYNC_LOG=1` escape hatch restores synchronous writes).
   - Flushes cleanly on normal exit (`LogFlushGuard`, `lifecycle.rs`, `kernel.rs`, `threads.rs`) and drains lock-free (`wait_drained_lockfree(250)`) before fatal crash dumps.

2. **Drift-free absolute frame-cap deadlines + Round 9 high-res pacing (`crates/larp-gpu/src/frame.rs`, `crates/larp-gpu/src/pacing.rs`)**
   - Combines Round 9's `CREATE_WAITABLE_TIMER_HIGH_RESOLUTION` + spin-tail (`LARP_PRECISE_PACING=1`) with absolute `Instant` deadlines (`plan_tick`, `pacing::sleep_to(deadline)`), eliminating cumulative clock drift across 30/40/60/120/240 Hz caps while keeping sub-millisecond wakeup accuracy.
   - Records actual blocked wait duration in `framewaits::slept()`.

3. **NVIDIA DXCache startup warm-map & proactive retrim (`crates/larp-gpu/src/drivercache.rs`, `crates/larp-gpu/src/pipeline/make.rs`)**
   - Automatically warms/proactively retrims the NVIDIA `DXCache` mapping at startup (`warm_at_startup`) when `adaptive && trim` is active on native Windows NVIDIA GPUs, and triggers proactive retrim (`drivercache::long_wait()`) when a pipeline compilation waits >1 s (`wait_for`), boosting the compiling worker.

4. **Audio threads on P-cores & off EcoQoS (`crates/larp-hle/src/modules/placement.rs`, `crates/larp-hle/src/modules/audio.rs`)**
   - Reconciled with Round 10 `larp_gpu::qos::hot_thread()`: XMA audio decoder threads opt out of EcoQoS, pin to the fastest core class (P-cores) on hybrid CPUs by default (`LARP_AUDIO_CORES=fast`; set `all`/`off` to disable), and keep MMCSS opt-in (`LARP_AUDIO_MMCSS=1`, default off to avoid priority inversion on 6-core/hybrid CPUs).

5. **Core-aware subrender worker counts (`apps/larp/src/subrender.rs`)**
   - Replaces the hardcoded 8-worker default with `default_workers(most, logical) = (logical / 2).clamp(BUILT + 1, most)` (**6** on ≤12-thread CPUs such as 6-core/6-thread or 6-core/12-thread CPUs, **7** on 14-thread, **8** on ≥16-thread), avoiding oversubscription on 6-core CPUs while honoring explicit `LARP_SUBRENDER_WORKERS=5..8` or `auto`.

6. **Descriptor `read_record` spin yield (`crates/larp-gpu/src/descriptor.rs`)**
   - Yields once (`std::thread::yield_now()`) near the end of the `read_record` spin budget (`spins_left == 64`) so preempted writers can finish without burning SMT sibling cores, while preserving the deterministic spin count verified by `read_tests`.

7. **DirectStorage `ERROR_NO_SYSTEM_RESOURCES` (1450) bounded retry (`crates/larp-hle/src/modules/dstorage.rs`)**
   - Retries transient Win32 error 1450 up to 3 times with 5 ms backoff in `read_from` (`read_exact_with`) so commit/paged-pool spikes during fast streaming do not immediately fail texture reads.

8. **Allocation-free `0xC0000374` (`STATUS_HEAP_CORRUPTION`) crash capture (`crates/larp-loader/src/crash.rs`)**
   - Captures `STATUS_HEAP_CORRUPTION` via a stack-only `heap_report` path (no heap allocations, no `tracing`, nested-exception guard, stack-bounds check via `GetCurrentThreadStackLimits`, raw `WriteFile` to stderr) and drains async logs lock-free before reporting fatal exceptions.

## Skipped / Not Applicable (and Why)

- **RTX 40 dark 16×16 sun-tile fix (promoted shader bindings):** **Not applicable.** LnwZaTH does not use promoted shader bindings (`unpromoted_translated` / `lean` mode do not exist in this tree); all shaders already run unpromoted, so that promoted-binding misclassification bug is not present.
- **Deferred thin-list streaming priority (`list/thin.rs`) and promoted-binding draw-path caches (`StagedMemo`, `PromotedStageCache`, `FlatBundleCache`):** **Skipped.** LnwZaTH's command-list architecture does not have `list/thin.rs` or promoted bindings; transplanting diverged draw-path rewrites without live GPU validation risks visual corruption or GPU hangs.
- **4 MiB slot-reusing copy slabs (`ownedslab.rs`), elastic pager shrink (`pager.rs`), stale RT retirement (`rt.rs`), and wait-free BLAS compaction:** **Skipped.** LnwZaTH already includes saturating pager release (Round 6), and those cross-file refactors (~800–1,100 lines each) are tightly coupled to a diverged `host.rs`/`vendor.rs`/`poolheap.rs` memory layer that cannot be safely verified without live RTX 4070 / RX 9060 XT hardware testing.
- **Out-of-scope features:** Downloaders, auto-updaters, experimental Frame Warp / runtime downloads, Linux/Tauri launcher changes, cosmetic extras (HDR sliders, Photo Mode, profiles, achievements), and shader digest tables were intentionally skipped.

## Verification Status

- **Verified (automated):** Windows x64 static-CRT release build (`cargo-xwin`, zero `vcruntime`/`msvcp` DLL imports), Wine unit tests across `larp-core`, `larp-loader`, `larp-hle`, `larp-gpu`, and `LnwZaTH`, plus PowerShell syntax/parse checks on all `.ps1`/`.psd1` files.
- **Not yet verified (requires real Windows + RTX 4070 PC):** Live in-game frame pacing, DXCache startup warm-map stutter reduction, 6–12T CPU frametime lows, DirectStorage streaming under commit pressure, and live 0xC0000374 crash logging.
