//! LnwZaTH: a precise frame wait for the frame clock (`crate::frame`).
//!
//! A plain sleep ends somewhere after its time: the default Windows timer
//! ticks every 15.6 ms, and even a high-resolution one wakes a few hundred
//! microseconds late, by a different amount every frame. Frames that should
//! begin 33.3 ms apart then begin 33.1, 34.0, 33.6 ms apart, which frame
//! generation turns into uneven pictures. Here the wait is a
//! high-resolution waitable timer (`CREATE_WAITABLE_TIMER_HIGH_RESOLUTION`,
//! Windows 10 1803 and later; a plain sleep elsewhere) set to end a short
//! "spin tail" before the deadline, then a yielding spin to the deadline.
//!
//! `LARP_PRECISE_PACING=1` turns it on (the launcher sets it with even
//! pacing); `LARP_PRECISE_PACING_SPIN_US` sets the tail (default 1000,
//! 0..=4000). The spin yields the core while more than 200 us are left, so
//! another ready thread still runs; it costs at most the tail per frame.
//! Nothing here changes what is drawn: only when a frame begins.

use std::sync::OnceLock;
use std::time::{Duration, Instant};

/// Default spin tail.
const SPIN_TAIL_US: u64 = 1_000;
/// Below this much left, spin without yielding.
const HOT_SPIN: Duration = Duration::from_micros(200);

struct Config {
    on: bool,
    tail: Duration,
}

fn config() -> &'static Config {
    static C: OnceLock<Config> = OnceLock::new();
    C.get_or_init(|| {
        let on = std::env::var("LARP_PRECISE_PACING").is_ok_and(|v| v.trim() == "1");
        let tail = std::env::var("LARP_PRECISE_PACING_SPIN_US")
            .ok()
            .and_then(|v| v.trim().parse::<u64>().ok())
            .map_or(SPIN_TAIL_US, |us| us.min(4_000));
        if on {
            tracing::info!(spin_tail_us = tail, "frame pacing: precise wait (high-resolution timer + spin tail)");
        }
        Config { on, tail: Duration::from_micros(tail) }
    })
}

/// Whether the precise wait is on (`LARP_PRECISE_PACING=1`).
pub(crate) fn on() -> bool {
    config().on
}

/// Waits until absolute `deadline`: precisely when on ([`on`]), else a plain sleep.
/// Returns the actual duration spent waiting (survives preemption between planning and waiting
/// without adding drift).
pub(crate) fn sleep_to(deadline: Instant) -> Duration {
    let began = Instant::now();
    let left = deadline.saturating_duration_since(began);
    if left.is_zero() {
        return Duration::ZERO;
    }
    if !on() {
        std::thread::sleep(left);
    } else {
        sleep_until(deadline, config().tail);
    }
    began.elapsed()
}

/// Sleeps on the timer until `tail` before `deadline`, then spins to it.
pub(crate) fn sleep_until(deadline: Instant, tail: Duration) {
    let coarse = deadline.saturating_duration_since(Instant::now()).saturating_sub(tail);
    if !coarse.is_zero() {
        timer_sleep(coarse);
    }
    loop {
        let left = deadline.saturating_duration_since(Instant::now());
        if left.is_zero() {
            break;
        }
        if left > HOT_SPIN {
            std::thread::yield_now();
        } else {
            std::hint::spin_loop();
        }
    }
}

/// A high-resolution waitable timer of this thread (made once; `None` where
/// the system has none), and a sleep on it.
#[cfg(windows)]
fn timer_sleep(d: Duration) {
    use windows_sys::Win32::Foundation::HANDLE;
    use windows_sys::Win32::System::Threading::{
        CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, CreateWaitableTimerExW, INFINITE, SetWaitableTimer, TIMER_ALL_ACCESS,
        WaitForSingleObject,
    };
    struct Timer(HANDLE);
    impl Drop for Timer {
        fn drop(&mut self) {
            // SAFETY: a handle this thread made and owns.
            unsafe { windows_sys::Win32::Foundation::CloseHandle(self.0) };
        }
    }
    thread_local! {
        static TIMER: Option<Timer> = {
            // SAFETY: no attributes, no name; a null result is checked.
            let h = unsafe {
                CreateWaitableTimerExW(std::ptr::null(), std::ptr::null(), CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS)
            };
            if h.is_null() { None } else { Some(Timer(h)) }
        };
    }
    let waited = TIMER.with(|t| {
        let Some(t) = t else { return false };
        // Relative due time: negative, in 100 ns units.
        let due = -i64::try_from(d.as_nanos() / 100).unwrap_or(i64::MAX).max(1);
        // SAFETY: a valid timer handle; no completion routine.
        unsafe {
            SetWaitableTimer(t.0, &due, 0, None, std::ptr::null(), 0) != 0 && WaitForSingleObject(t.0, INFINITE) == 0
        }
    });
    if !waited {
        std::thread::sleep(d);
    }
}

#[cfg(not(windows))]
fn timer_sleep(d: Duration) {
    std::thread::sleep(d);
}

/// The next even-pacing begin: kept on the schedule (`last + interval`) when
/// the frame began within `slack` of it, else moved to `now` (a late frame
/// does not make the next ones begin sooner to catch up).
pub(crate) fn next_begin(last: Option<Instant>, now: Instant, interval: Duration, slack: Duration) -> Instant {
    let target = last.map_or(now, |b| b + interval);
    if now.saturating_duration_since(target) < slack { target } else { now }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn precise_wait_ends_at_or_just_after_the_deadline() {
        // Generous bounds: a shared test machine may preempt the thread.
        let mut worst = Duration::ZERO;
        for _ in 0..20 {
            let start = Instant::now();
            let deadline = start + Duration::from_millis(5);
            sleep_until(deadline, Duration::from_micros(1_000));
            let end = Instant::now();
            assert!(end >= deadline, "woke before the deadline");
            worst = worst.max(end - deadline);
        }
        assert!(worst < Duration::from_millis(3), "late by {worst:?}");
    }

    #[test]
    fn even_begins_stay_on_schedule_and_late_ones_move_to_now() {
        let t0 = Instant::now();
        let iv = Duration::from_micros(33_333);
        let slack = Duration::from_millis(2);
        assert_eq!(next_begin(None, t0, iv, slack), t0);
        // On time (slightly over): stays on the schedule, so drift does not add up.
        assert_eq!(next_begin(Some(t0), t0 + iv + Duration::from_micros(400), iv, slack), t0 + iv);
        // Late by more than the slack: the schedule restarts from now.
        let late = t0 + iv + Duration::from_millis(10);
        assert_eq!(next_begin(Some(t0), late, iv, slack), late);
    }
}
