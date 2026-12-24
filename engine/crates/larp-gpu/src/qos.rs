//! LnwZaTH round 10: Windows quality-of-service hints per thread
//! (`LARP_THREAD_QOS=1`). Per process only: no admin rights, no system
//! setting, no registry; Windows drops them when the process ends.
//!
//! - Hot threads (the title's threads, the layer's frame threads): EcoQoS is
//!   turned off explicitly ("high QoS"). On a hybrid Intel CPU (P- and
//!   E-cores) Windows 11's scheduler then keeps them on P-cores, and Windows
//!   never slows them as background work (e.g. when the window loses focus).
//! - The process: EcoQoS off, and timer-resolution requests honoured (the
//!   precise frame wait of `crate::pacing` keeps its resolution).
//! - Background threads (pipeline compile workers, DirectStorage workers)
//!   while the title is in play, on a hybrid CPU only: EcoQoS on, so Windows
//!   prefers E-cores for them and the P-cores stay free for the hot threads.
//!   A compile worker a draw waits for is raised back (`pipeline::make`), and
//!   while the title is held at its menu they run with no hint, so the first
//!   compile keeps every core. On a CPU whose cores are all alike nothing is
//!   set for background threads (EcoQoS there would only lower their clock).
//!
//! Timing and placement only: nothing drawn changes. Calls that fail (an
//! older Windows) change nothing.

use std::sync::atomic::{AtomicBool, AtomicU8, AtomicU64, Ordering};

static MODE: AtomicU8 = AtomicU8::new(0);
static HYBRID: AtomicBool = AtomicBool::new(false);
/// Hints set: hot threads, background threads put on EcoQoS, refused calls.
pub static COUNTS: [AtomicU64; 3] = [const { AtomicU64::new(0) }; 3];

/// Whether `LARP_THREAD_QOS=1`, read once.
pub fn on() -> bool {
    match MODE.load(Ordering::Relaxed) {
        1 => false,
        2 => true,
        _ => {
            let on = std::env::var("LARP_THREAD_QOS").is_ok_and(|v| v.trim() == "1");
            MODE.store(if on { 2 } else { 1 }, Ordering::Relaxed);
            on
        }
    }
}

/// The host has cores of more than one efficiency class (set by the thread
/// placement, `larp-hle`, before title code runs).
pub fn set_hybrid(hybrid: bool) {
    HYBRID.store(hybrid, Ordering::Relaxed);
}

pub fn hybrid() -> bool {
    HYBRID.load(Ordering::Relaxed)
}

/// What a thread's EcoQoS state should be.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Hint {
    /// EcoQoS off, explicitly.
    High,
    /// EcoQoS on.
    Eco,
    /// No hint: Windows decides.
    Free,
}

/// The `(ControlMask, StateMask)` of `THREAD_POWER_THROTTLING_STATE` for a hint.
pub fn masks(hint: Hint) -> (u32, u32) {
    const EXECUTION_SPEED: u32 = 1;
    match hint {
        Hint::High => (EXECUTION_SPEED, 0),
        Hint::Eco => (EXECUTION_SPEED, EXECUTION_SPEED),
        Hint::Free => (0, 0),
    }
}

/// The hint a background thread gets: EcoQoS in play on a hybrid CPU, else none.
pub fn background_hint(in_play: bool, hybrid: bool) -> Hint {
    if in_play && hybrid { Hint::Eco } else { Hint::Free }
}

#[cfg(windows)]
fn set_thread(thread: windows_sys::Win32::Foundation::HANDLE, hint: Hint) -> bool {
    use windows_sys::Win32::System::Threading::{
        SetThreadInformation, THREAD_POWER_THROTTLING_CURRENT_VERSION, THREAD_POWER_THROTTLING_STATE,
        ThreadPowerThrottling,
    };
    let (control, state_mask) = masks(hint);
    let state = THREAD_POWER_THROTTLING_STATE { Version: THREAD_POWER_THROTTLING_CURRENT_VERSION, ControlMask: control, StateMask: state_mask };
    // SAFETY: a thread handle with THREAD_SET_INFORMATION (or a pseudo handle) and a
    // state of the size given.
    let ok = unsafe {
        SetThreadInformation(thread, ThreadPowerThrottling, (&raw const state).cast(), size_of::<THREAD_POWER_THROTTLING_STATE>() as u32)
    } != 0;
    if !ok {
        COUNTS[2].fetch_add(1, Ordering::Relaxed);
    }
    ok
}

#[cfg(not(windows))]
fn set_thread(_thread: *mut core::ffi::c_void, _hint: Hint) -> bool {
    false
}

#[cfg(windows)]
fn current() -> windows_sys::Win32::Foundation::HANDLE {
    // SAFETY: a plain call.
    unsafe { windows_sys::Win32::System::Threading::GetCurrentThread() }
}
#[cfg(not(windows))]
fn current() -> *mut core::ffi::c_void {
    std::ptr::null_mut()
}

/// Once, at start: the process's EcoQoS off and timer resolution honoured.
pub fn process_start() {
    if !on() {
        return;
    }
    #[cfg(windows)]
    {
        use windows_sys::Win32::System::Threading::{
            GetCurrentProcess, PROCESS_POWER_THROTTLING_CURRENT_VERSION, PROCESS_POWER_THROTTLING_EXECUTION_SPEED,
            PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION, PROCESS_POWER_THROTTLING_STATE, ProcessPowerThrottling,
            SetProcessInformation,
        };
        let state = PROCESS_POWER_THROTTLING_STATE {
            Version: PROCESS_POWER_THROTTLING_CURRENT_VERSION,
            ControlMask: PROCESS_POWER_THROTTLING_EXECUTION_SPEED | PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION,
            StateMask: 0,
        };
        // SAFETY: our own process's pseudo handle and a state of the size given.
        let ok = unsafe {
            SetProcessInformation(GetCurrentProcess(), ProcessPowerThrottling, (&raw const state).cast(), size_of::<PROCESS_POWER_THROTTLING_STATE>() as u32)
        } != 0;
        tracing::info!(ok, hybrid = hybrid(), "thread QoS: process EcoQoS off, timer resolution honoured (LARP_THREAD_QOS=1)");
    }
}

/// The calling thread does a frame's work (a title thread, a layer frame thread).
pub fn hot_thread() {
    if on() && set_thread(current(), Hint::High) {
        COUNTS[0].fetch_add(1, Ordering::Relaxed);
    }
}

/// [`hot_thread`] for a title thread just created (its handle).
#[cfg(windows)]
pub fn hot_thread_handle(thread: windows_sys::Win32::Foundation::HANDLE) {
    if on() && !thread.is_null() && set_thread(thread, Hint::High) {
        COUNTS[0].fetch_add(1, Ordering::Relaxed);
    }
}

/// The calling background thread: EcoQoS in play on a hybrid CPU, no hint otherwise.
pub fn background(in_play: bool) {
    if !on() || !hybrid() {
        return;
    }
    let hint = background_hint(in_play, true);
    if set_thread(current(), hint) && hint == Hint::Eco {
        COUNTS[1].fetch_add(1, Ordering::Relaxed);
    }
}

/// A background thread a draw waits for (its handle, with THREAD_SET_INFORMATION):
/// no hint, so it is not kept on a slow core while the frame waits.
#[cfg(windows)]
pub fn raise_handle(thread: windows_sys::Win32::Foundation::HANDLE) {
    if on() && hybrid() && !thread.is_null() {
        set_thread(thread, Hint::Free);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hints_and_masks() {
        assert_eq!(masks(Hint::High), (1, 0));
        assert_eq!(masks(Hint::Eco), (1, 1));
        assert_eq!(masks(Hint::Free), (0, 0));
        assert_eq!(background_hint(true, true), Hint::Eco);
        assert_eq!(background_hint(false, true), Hint::Free);
        assert_eq!(background_hint(true, false), Hint::Free);
    }
}
