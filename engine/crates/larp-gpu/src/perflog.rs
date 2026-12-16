//! LnwZaTH session performance log: a small, low-overhead record of a play
//! session for tuning (image quality against frame rate), written only when
//! `LARP_PERF_LOG_DIR` names a folder (the launcher makes one per session:
//! `logs\perf\<date>_<time>_<preset>\`). Unset, every hook is one relaxed
//! load of a `OnceLock` and returns.
//!
//! What it costs while on:
//! - each of the title's frames at the host's present ([`frame`]): one
//!   histogram increment and a push into a pre-sized buffer under an
//!   uncontended lock (the writer takes it once a second);
//! - once a second, on the present thread ([`second`]): figures the frame
//!   line already computed, the card's memory figures `crate::cardmem`
//!   already holds for the frame, and one row handed to the writer thread;
//! - the writer thread does every file write, buffered, flushing every
//!   [`FLUSH_EVERY`] seconds; the CSV stops growing at [`CSV_MAX_BYTES`].
//!
//! Files: `perf.csv` (one row a second), `summary.json` (rewritten every
//! [`SUMMARY_EVERY`] seconds and at a device removal, so a crash still
//! leaves one), nothing else. Retention of old sessions is the launcher's.

use std::io::Write;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use std::sync::mpsc::{Receiver, SyncSender, sync_channel};
use std::sync::{Mutex, OnceLock};
use std::time::{Instant, SystemTime, UNIX_EPOCH};

/// Seconds between flushes of the CSV.
const FLUSH_EVERY: u64 = 5;
/// Seconds between rewrites of the summary.
const SUMMARY_EVERY: u64 = 30;
/// The CSV is not written past this size (about a day of rows).
const CSV_MAX_BYTES: u64 = 16 << 20;
/// Frame-time histogram: 0.1 ms bins up to 250 ms, then one overflow bin.
const BINS: usize = 2501;
/// A frame this much longer than the second's average, and at least
/// [`HITCH_LEAST_MS`], is a hitch.
const HITCH_FACTOR: f32 = 2.5;
const HITCH_LEAST_MS: f32 = 50.0;
/// Events kept for the summary (the first ones; later ones are counted).
const EVENTS_KEPT: usize = 200;

struct Shared {
    /// Frame times (ms) of the second being counted.
    second: Vec<f32>,
    last: Option<Instant>,
    /// The whole session's frame-time histogram.
    hist: Vec<u32>,
    /// LnwZaTH round 9 (steadiness): the whole session's exact frame-time
    /// moments and frame-to-frame change ([`Steady`]).
    steady: Steady,
}

/// Running figures for frame-time spread: count, sum and sum of squares
/// (standard deviation), and the sum of |this frame - the last one| (how
/// much consecutive frames differ: what the eye sees as uneven).
#[derive(Clone, Copy, Default)]
struct Steady {
    n: u64,
    sum: f64,
    sum_sq: f64,
    delta_sum: f64,
    deltas: u64,
    prev_ms: Option<f32>,
}

impl Steady {
    fn add(&mut self, ms: f32) {
        let x = f64::from(ms);
        self.n += 1;
        self.sum += x;
        self.sum_sq += x * x;
        if let Some(p) = self.prev_ms.replace(ms) {
            self.delta_sum += (x - f64::from(p)).abs();
            self.deltas += 1;
        }
    }
    fn mean(&self) -> f64 {
        if self.n == 0 { 0.0 } else { self.sum / self.n as f64 }
    }
    fn std(&self) -> f64 {
        if self.n < 2 {
            return 0.0;
        }
        let m = self.mean();
        (self.sum_sq / self.n as f64 - m * m).max(0.0).sqrt()
    }
    fn mean_delta(&self) -> f64 {
        if self.deltas == 0 { 0.0 } else { self.delta_sum / self.deltas as f64 }
    }
}

/// Frames longer than twice the median frame (a stutter), from the histogram.
fn stutters(hist: &[u32]) -> u64 {
    let median = percentile(hist, 0.5);
    if median <= 0.0 {
        return 0;
    }
    let from = ((2.0 * median * 10.0).ceil() as usize).min(hist.len());
    hist[from..].iter().map(|&n| u64::from(n)).sum()
}

/// LnwZaTH stability score, 0..100 (higher is steadier). Half from the 1%
/// low against the average (1.0 = the slowest frames as fast as the rest),
/// 30 points from the frame-time spread (coefficient of variation; 0.5 or
/// more scores 0), 20 points from stutters a minute (30 or more scores 0).
/// The analyzer (`LnwZaTH-Analyze.ps1`, `Get-StabilityScore`) uses the same formula.
pub(crate) fn stability_score(avg_fps: f64, low_1pct_fps: f64, mean_ms: f64, std_ms: f64, stutters_per_min: f64) -> f64 {
    if avg_fps <= 0.0 || mean_ms <= 0.0 {
        return 0.0;
    }
    let lows = (low_1pct_fps / avg_fps).clamp(0.0, 1.0);
    let spread = (1.0 - (std_ms / mean_ms) / 0.5).clamp(0.0, 1.0);
    let stut = (1.0 - stutters_per_min / 30.0).clamp(0.0, 1.0);
    (100.0 * (0.5 * lows + 0.3 * spread + 0.2 * stut)).clamp(0.0, 100.0)
}

struct Log {
    tx: SyncSender<Msg>,
    start: Instant,
    shared: Mutex<Shared>,
}

enum Msg {
    Row(Row),
    Event(&'static str, f64, String),
}

#[derive(Clone, Copy, Default)]
struct Row {
    t: f64,
    frames: u32,
    fps: f32,
    shown_fps: f32,
    avg_ms: f32,
    p99_ms: f32,
    max_ms: f32,
    hitches: u32,
    cpu_ms: f32,
    gpu_ms: f32,
    gpu_busy: f32,
    vram_used_mb: u64,
    vram_target_mb: u64,
    vram_budget_mb: u64,
    over_target: u64,
    pipelines_waiting: u64,
    draws: f32,
    dropped_draws: f32,
    fg_multiplier: u32,
    /// The second's frame-time standard deviation (ms) and frames over twice its median.
    std_ms: f32,
    stutters: u32,
}

static LOG: OnceLock<Option<Log>> = OnceLock::new();
/// The card's memory went past the layer's target (`crate::cardmem`): a
/// count of the looks that found it so, read as a difference each second.
pub(crate) static OVER_TARGET: AtomicU64 = AtomicU64::new(0);

fn log() -> Option<&'static Log> {
    LOG.get_or_init(|| {
        let dir = PathBuf::from(std::env::var_os("LARP_PERF_LOG_DIR")?);
        if dir.as_os_str().is_empty() || std::fs::create_dir_all(&dir).is_err() {
            return None;
        }
        let (tx, rx) = sync_channel(64);
        let start = Instant::now();
        let spawned = std::thread::Builder::new().name("lnwzath-perflog".into()).spawn(move || writer(dir, rx));
        if spawned.is_err() {
            return None;
        }
        tracing::info!("performance log: on (LARP_PERF_LOG_DIR), one row a second");
        Some(Log {
            tx,
            start,
            shared: Mutex::new(Shared { second: Vec::with_capacity(1024), last: None, hist: vec![0; BINS], steady: Steady::default() }),
        })
    })
    .as_ref()
}

/// One of the title's frames reached the host's present at `now`.
pub(crate) fn frame(now: Instant) {
    let Some(log) = log() else { return };
    let mut s = log.shared.lock().unwrap_or_else(|e| e.into_inner());
    if let Some(before) = s.last.replace(now) {
        let ms = (now - before).as_secs_f32() * 1000.0;
        let bin = ((ms * 10.0) as usize).min(BINS - 1);
        s.hist[bin] += 1;
        s.steady.add(ms);
        if s.second.len() < 4096 {
            s.second.push(ms);
        }
    }
}

/// The frame line's second was counted: its per-frame figures (ms
/// preparing submissions on the CPU, ms waiting for the GPU, draws, draws
/// dropped for want of a pipeline) and the card's busy share.
pub(crate) fn second(cpu_ms: f64, gpu_ms: f64, draws: f64, dropped: f64, busy: Option<f64>) {
    let Some(log) = log() else { return };
    let mut times = {
        let mut s = log.shared.lock().unwrap_or_else(|e| e.into_inner());
        std::mem::replace(&mut s.second, Vec::with_capacity(1024))
    };
    static PRESENTS: AtomicU64 = AtomicU64::new(0);
    static LAST_AT: Mutex<Option<Instant>> = Mutex::new(None);
    static OVER_SEEN: AtomicU64 = AtomicU64::new(0);
    let now = Instant::now();
    let span = LAST_AT.lock().unwrap_or_else(|e| e.into_inner()).replace(now).map_or(1.0, |t| (now - t).as_secs_f32().max(0.001));
    let presents = crate::overlay::perf::presents();
    let shown = presents.saturating_sub(PRESENTS.swap(presents, Relaxed));
    let over = OVER_TARGET.load(Relaxed);
    let over_now = over.saturating_sub(OVER_SEEN.swap(over, Relaxed));
    let mut row = Row {
        t: log.start.elapsed().as_secs_f64(),
        frames: times.len() as u32,
        shown_fps: shown as f32 / span,
        cpu_ms: cpu_ms as f32,
        gpu_ms: gpu_ms as f32,
        gpu_busy: busy.map_or(f32::NAN, |b| b as f32),
        over_target: over_now,
        pipelines_waiting: crate::pipeline::making(),
        draws: draws as f32,
        dropped_draws: dropped as f32,
        fg_multiplier: crate::overlay::perf::shown_per_frame(),
        ..Row::default()
    };
    if !times.is_empty() {
        let sum: f32 = times.iter().sum();
        row.avg_ms = sum / times.len() as f32;
        row.fps = 1000.0 / row.avg_ms.max(0.001);
        times.sort_unstable_by(|a, b| a.total_cmp(b));
        row.max_ms = *times.last().unwrap_or(&0.0);
        let var = times.iter().map(|&ms| (ms - row.avg_ms) * (ms - row.avg_ms)).sum::<f32>() / times.len() as f32;
        row.std_ms = var.sqrt();
        let median = times[times.len() / 2];
        row.stutters = times.iter().filter(|&&ms| ms > 2.0 * median).count() as u32;
        row.p99_ms = times[((times.len() as f32 * 0.99).ceil() as usize).clamp(1, times.len()) - 1];
        let hitch = (row.avg_ms * HITCH_FACTOR).max(HITCH_LEAST_MS);
        for &ms in times.iter().rev().take_while(|&&ms| ms >= hitch) {
            row.hitches += 1;
            let _ = log.tx.try_send(Msg::Event(
                if row.pipelines_waiting > 0 { "hitch_compiling" } else { "hitch" },
                row.t,
                format!("{ms:.1}"),
            ));
        }
    }
    if let Some(f) = crate::cardmem::figures() {
        (row.vram_used_mb, row.vram_target_mb, row.vram_budget_mb) = (f.used >> 20, f.target() >> 20, f.budget >> 20);
    }
    // A full queue (the writer stalled on the disk) drops the row rather than wait.
    let _ = log.tx.try_send(Msg::Row(row));
}

/// A swap chain present failed with `hr`: the device was removed, hung or
/// reset. The summary is written at once.
pub(crate) fn device_lost(hr: i32) {
    let Some(log) = log() else { return };
    let _ = log.tx.try_send(Msg::Event("device_removed", log.start.elapsed().as_secs_f64(), format!("{:#010x}", hr as u32)));
}

/// The whole session's frame-time histogram (copied under the lock).
fn histogram() -> (Vec<u32>, Steady) {
    log().map_or_else(
        || (Vec::new(), Steady::default()),
        |l| {
            let s = l.shared.lock().unwrap_or_else(|e| e.into_inner());
            (s.hist.clone(), s.steady)
        },
    )
}

/// A percentile (0..1) of the histogram, in ms; and the mean of the slowest `share`.
fn percentile(hist: &[u32], p: f64) -> f64 {
    let total: u64 = hist.iter().map(|&n| u64::from(n)).sum();
    if total == 0 {
        return 0.0;
    }
    let want = (total as f64 * p).ceil() as u64;
    let mut seen = 0u64;
    for (i, &n) in hist.iter().enumerate() {
        seen += u64::from(n);
        if seen >= want {
            return (i as f64 + 0.5) / 10.0;
        }
    }
    (hist.len() as f64) / 10.0
}

fn slowest_mean(hist: &[u32], share: f64) -> f64 {
    let total: u64 = hist.iter().map(|&n| u64::from(n)).sum();
    let mut left = ((total as f64 * share).ceil() as u64).max(1);
    let (mut sum, mut count) = (0.0, 0u64);
    for (i, &n) in hist.iter().enumerate().rev() {
        let take = u64::from(n).min(left);
        sum += take as f64 * (i as f64 + 0.5) / 10.0;
        count += take;
        left -= take;
        if left == 0 {
            break;
        }
    }
    if count == 0 { 0.0 } else { sum / count as f64 }
}

#[derive(Default)]
struct Totals {
    rows: u64,
    frames: u64,
    seconds_over_target: u64,
    seconds_compiling: u64,
    hitches: u64,
    compile_hitches: u64,
    device_removed: u64,
    vram_peak_mb: u64,
    vram_budget_mb: u64,
    gpu_ms_sum: f64,
    cpu_ms_sum: f64,
    draws_sum: f64,
    draws_peak: f32,
    gpu_busy_sum: f64,
    gpu_busy_n: u64,
    shown_fps_sum: f64,
    fg_multiplier: u32,
    events: Vec<(&'static str, f64, String)>,
    events_dropped: u64,
}

fn writer(dir: PathBuf, rx: Receiver<Msg>) {
    let csv_path = dir.join("perf.csv");
    let Ok(file) = std::fs::File::create(&csv_path) else { return };
    let mut csv = std::io::BufWriter::with_capacity(64 << 10, file);
    let _ = writeln!(
        csv,
        "t_s,frames,fps,shown_fps,avg_ms,p99_ms,max_ms,hitches,cpu_ms,gpu_wait_ms,gpu_busy_pct,vram_used_mb,vram_target_mb,vram_budget_mb,over_target_looks,pipelines_waiting,draws,dropped_draws,fg_x,std_ms,stutters"
    );
    let mut written: u64 = 256;
    let mut t = Totals::default();
    let started = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
    let mut last_flush = 0u64;
    let mut last_summary = 0u64;
    while let Ok(msg) = rx.recv() {
        match msg {
            Msg::Row(r) => {
                t.rows += 1;
                t.frames += u64::from(r.frames);
                t.hitches += u64::from(r.hitches);
                t.seconds_over_target += u64::from(r.over_target > 0);
                t.seconds_compiling += u64::from(r.pipelines_waiting > 0);
                t.vram_peak_mb = t.vram_peak_mb.max(r.vram_used_mb);
                t.vram_budget_mb = t.vram_budget_mb.max(r.vram_budget_mb);
                t.gpu_ms_sum += f64::from(r.gpu_ms);
                t.cpu_ms_sum += f64::from(r.cpu_ms);
                t.draws_sum += f64::from(r.draws);
                t.draws_peak = t.draws_peak.max(r.draws);
                t.shown_fps_sum += f64::from(r.shown_fps);
                t.fg_multiplier = t.fg_multiplier.max(r.fg_multiplier);
                if r.gpu_busy.is_finite() {
                    t.gpu_busy_sum += f64::from(r.gpu_busy);
                    t.gpu_busy_n += 1;
                }
                if written < CSV_MAX_BYTES {
                    let line = format!(
                        "{:.0},{},{:.1},{:.1},{:.2},{:.2},{:.1},{},{:.2},{:.2},{},{},{},{},{},{},{:.0},{:.1},{},{:.2},{}\n",
                        r.t, r.frames, r.fps, r.shown_fps, r.avg_ms, r.p99_ms, r.max_ms, r.hitches, r.cpu_ms, r.gpu_ms,
                        if r.gpu_busy.is_finite() { format!("{:.0}", r.gpu_busy) } else { String::new() },
                        r.vram_used_mb, r.vram_target_mb, r.vram_budget_mb, r.over_target, r.pipelines_waiting, r.draws, r.dropped_draws, r.fg_multiplier, r.std_ms, r.stutters,
                    );
                    written += line.len() as u64;
                    let _ = csv.write_all(line.as_bytes());
                }
                let secs = r.t as u64;
                if secs >= last_flush + FLUSH_EVERY {
                    last_flush = secs;
                    let _ = csv.flush();
                }
                if secs >= last_summary + SUMMARY_EVERY {
                    last_summary = secs;
                    write_summary(&dir, &t, started, r.t);
                }
            }
            Msg::Event(kind, at, detail) => {
                match kind {
                    "hitch_compiling" => t.compile_hitches += 1,
                    "device_removed" => t.device_removed += 1,
                    _ => {}
                }
                if t.events.len() < EVENTS_KEPT {
                    t.events.push((kind, at, detail));
                } else {
                    t.events_dropped += 1;
                }
                if kind == "device_removed" {
                    let _ = csv.flush();
                    write_summary(&dir, &t, started, at);
                }
            }
        }
    }
}

/// An environment variable for the summary (quotes and backslashes made
/// plain): the first of `names` that is set. The launcher names its choices
/// in `LNWZATH_*` (the game's own settings go to `settings.ini`, so the F10
/// menu stays free); a `LARP_*` variable set by hand wins.
fn env(names: &[&str]) -> String {
    names
        .iter()
        .find_map(|n| std::env::var(n).ok().filter(|v| !v.trim().is_empty()))
        .unwrap_or_default()
        .replace(['"', '\\'], "_")
}

fn write_summary(dir: &std::path::Path, t: &Totals, started: u64, duration: f64) {
    let (hist, steady) = histogram();
    let n = t.rows.max(1) as f64;
    let frames: u64 = hist.iter().map(|&c| u64::from(c)).sum();
    let mean = if frames == 0 { 0.0 } else { duration * 1000.0 / frames as f64 };
    let fps = |ms: f64| if ms > 0.0 { 1000.0 / ms } else { 0.0 };
    let stutter_count = stutters(&hist);
    let minutes = (duration / 60.0).max(1.0 / 60.0);
    let score = stability_score(fps(mean), fps(slowest_mean(&hist, 0.01)), steady.mean(), steady.std(), stutter_count as f64 / minutes);
    let steady_json = format!(
        "\"steadiness\": {{\"frame_ms_mean\": {:.2}, \"frame_ms_std\": {:.2}, \"frame_ms_p99\": {:.1}, \"frame_to_frame_ms\": {:.2}, \"stutters\": {}, \"stutters_per_min\": {:.1}, \"stability_score\": {:.0}, \"precise_pacing\": {}, \"even_pacing\": \"{}\"}}",
        steady.mean(),
        steady.std(),
        percentile(&hist, 0.99),
        steady.mean_delta(),
        stutter_count,
        stutter_count as f64 / minutes,
        score,
        crate::pacing::on(),
        env(&["LARP_EVEN_PACING"]),
    );
    let events = t
        .events
        .iter()
        .map(|(k, at, d)| format!("{{\"kind\":\"{k}\",\"t_s\":{at:.1},\"detail\":\"{d}\"}}"))
        .collect::<Vec<_>>()
        .join(",");
    let json = format!(
        "{{\n  \"schema\": \"lnwzath-perf-1\",\n  \"started_unix\": {started},\n  \"duration_s\": {duration:.0},\n  \
         \"build\": \"{build}\",\n  \"settings\": {{\"preset\": \"{preset}\", \"max_fps\": \"{max_fps}\", \"fps_mode\": \"{mode}\", \
         \"frame_rate_cap\": \"{cap}\", \"frame_rate_applied\": {applied}, \"frame_generation\": \"{fg}\", \"frame_generator\": \"{fgen}\", \"upscaler\": \"{up}\", \"upscaler_scale\": \"{scale}\", \
         \"resolution\": \"{res}\", \"console\": \"{console}\", \"stream_budget\": \"{stream}\"}},\n  \
         \"frames\": {frames},\n  \"avg_fps\": {:.1},\n  \"shown_fps\": {:.1},\n  \"fg_multiplier_seen\": {},\n  \
         \"frame_ms\": {{\"p50\": {:.1}, \"p95\": {:.1}, \"p99\": {:.1}, \"p999\": {:.1}}},\n  \
         \"low_1pct_fps\": {:.1},\n  \"low_01pct_fps\": {:.1},\n  \"cpu_ms_avg\": {:.2},\n  \"gpu_wait_ms_avg\": {:.2},\n  \"draws_avg\": {:.0},\n  \"draws_peak\": {:.0},\n  \
         \"gpu_busy_pct_avg\": {},\n  \"vram_peak_mb\": {},\n  \"vram_budget_mb\": {},\n  \"seconds_over_vram_target\": {},\n  \
         \"seconds_compiling_shaders\": {},\n  \"hitches\": {},\n  \"hitches_while_compiling\": {},\n  \"device_removed\": {},\n  \
         {steady_json},\n  \"events\": [{events}],\n  \"events_not_kept\": {}\n}}\n",
        fps(mean),
        t.shown_fps_sum / n,
        t.fg_multiplier,
        percentile(&hist, 0.50),
        percentile(&hist, 0.95),
        percentile(&hist, 0.99),
        percentile(&hist, 0.999),
        fps(slowest_mean(&hist, 0.01)),
        fps(slowest_mean(&hist, 0.001)),
        t.cpu_ms_sum / n,
        t.gpu_ms_sum / n,
        t.draws_sum / n,
        t.draws_peak,
        if t.gpu_busy_n > 0 { format!("{:.0}", t.gpu_busy_sum / t.gpu_busy_n as f64) } else { "null".to_owned() },
        t.vram_peak_mb,
        t.vram_budget_mb,
        t.seconds_over_target,
        t.seconds_compiling,
        t.hitches,
        t.compile_hitches,
        t.device_removed,
        t.events_dropped,
        build = crate::host::build_name(),
        preset = env(&["LNWZATH_PRESET"]),
        max_fps = env(&["LNWZATH_MAX_FPS"]),
        mode = env(&["LNWZATH_FPS_MODE"]),
        cap = env(&["LARP_FRAME_RATE", "LNWZATH_FRAME_RATE"]),
        applied = crate::frame::setting_rate_now(),
        fg = env(&["LARP_FRAME_GENERATION", "LNWZATH_FRAME_GENERATION"]),
        fgen = env(&["LARP_FRAME_GENERATOR", "LNWZATH_FRAME_GENERATOR"]),
        up = env(&["LARP_UPSCALER", "LNWZATH_UPSCALER"]),
        scale = env(&["LARP_UPSCALER_SCALE", "LNWZATH_UPSCALER_MODE"]),
        res = env(&["LARP_RESOLUTION", "LNWZATH_RESOLUTION"]),
        console = env(&["LNWZATH_CONSOLE"]),
        stream = env(&["LNWZATH_STREAM_BUDGET"]),
    );
    // Written whole beside, then moved over the last one: a reader never sees half.
    let tmp = dir.join("summary.json.tmp");
    if std::fs::write(&tmp, json).is_ok() {
        let _ = std::fs::rename(&tmp, dir.join("summary.json"));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn percentiles_and_lows_follow_the_histogram() {
        let mut hist = vec![0u32; BINS];
        hist[166] = 99; // 16.65 ms
        hist[500] = 1; // 50.05 ms
        assert!((percentile(&hist, 0.5) - 16.65).abs() < 1e-9);
        assert!((percentile(&hist, 0.999) - 50.05).abs() < 1e-9);
        assert!((slowest_mean(&hist, 0.01) - 50.05).abs() < 1e-9);
        assert_eq!(percentile(&vec![0u32; BINS], 0.99), 0.0);
    }

    #[test]
    fn stutters_count_frames_over_twice_the_median() {
        let mut hist = vec![0u32; BINS];
        hist[333] = 97; // 33.35 ms
        hist[600] = 2; // 60.05 ms: under 2 x 33.35 = 66.7
        hist[700] = 1; // 70.05 ms: a stutter
        assert_eq!(stutters(&hist), 1);
        assert_eq!(stutters(&vec![0u32; BINS]), 0);
    }

    #[test]
    fn steady_spread_and_frame_to_frame_change() {
        let mut s = Steady::default();
        for ms in [30.0f32, 36.0, 30.0, 36.0] {
            s.add(ms);
        }
        assert!((s.mean() - 33.0).abs() < 1e-9);
        assert!((s.std() - 3.0).abs() < 1e-9);
        assert!((s.mean_delta() - 6.0).abs() < 1e-9);
    }

    #[test]
    fn stability_score_rewards_even_frames() {
        // A locked 30: lows equal the average, tiny spread, no stutters.
        let locked = stability_score(30.0, 29.5, 33.3, 0.5, 0.0);
        assert!(locked > 95.0, "{locked}");
        // Same average with a ragged spread and stutters scores far lower.
        let ragged = stability_score(30.0, 12.0, 33.3, 14.0, 20.0);
        assert!(ragged < 50.0, "{ragged}");
        assert_eq!(stability_score(0.0, 0.0, 0.0, 0.0, 0.0), 0.0);
    }
}
