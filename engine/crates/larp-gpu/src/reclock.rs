//! LnwZaTH round 10: a lighter lock for a list's draw state (`LARP_LIST_LOCK`).
//!
//! Every command the title records is a call here (`crate::list`), and each
//! takes its list's draw-state lock. A list is recorded by one thread at a
//! time (a D3D12 rule), so the lock is almost never contended; what it costs
//! is its own work: `std::sync::Mutex` takes it with one atomic
//! compare-exchange, gives it back with an atomic swap (a second locked
//! instruction, needed to see whether a waiter must be woken), and checks
//! for poisoning both ways.
//!
//! With `LARP_LIST_LOCK=light` the lock is a test-and-test-and-set lock:
//! taken with one compare-exchange (Acquire), given back with a plain
//! Release store (an ordinary `mov` on x86-64: no locked instruction), no
//! poisoning. A waiter, which should never happen, spins briefly and then
//! yields its core. It is still a full mutual-exclusion lock, so every
//! access to the state is serialized exactly as before: what is recorded,
//! and so what is drawn, cannot change. `LARP_LIST_LOCK=std` (the default)
//! keeps the standard mutex. The mode is read once per run.

use std::cell::UnsafeCell;
use std::ops::{Deref, DerefMut};
use std::sync::atomic::{AtomicBool, AtomicU8, Ordering};

/// 0: not read yet; 1: standard mutex; 2: light lock.
static MODE: AtomicU8 = AtomicU8::new(0);

/// Whether the light lock is used (`LARP_LIST_LOCK=light`), read once.
pub(crate) fn light() -> bool {
    match MODE.load(Ordering::Relaxed) {
        1 => false,
        2 => true,
        _ => {
            let on = std::env::var("LARP_LIST_LOCK").is_ok_and(|v| v.trim().eq_ignore_ascii_case("light"));
            // Every thread reading it first computes the same value from the environment.
            MODE.store(if on { 2 } else { 1 }, Ordering::Relaxed);
            if on {
                tracing::info!("list state lock: light (LARP_LIST_LOCK=light)");
            }
            on
        }
    }
}

pub(crate) struct RecLock<T> {
    held: AtomicBool,
    slow: std::sync::Mutex<()>,
    data: UnsafeCell<T>,
}

// SAFETY: access to `data` is serialized by `held` (light) or `slow` (standard), and
// the mode is fixed for the run, so the two never mix.
unsafe impl<T: Send> Send for RecLock<T> {}
// SAFETY: as above; `&RecLock` only hands out `&mut T` under the lock.
unsafe impl<T: Send> Sync for RecLock<T> {}

impl<T: Default> Default for RecLock<T> {
    fn default() -> Self {
        Self::new(T::default())
    }
}

impl<T> RecLock<T> {
    pub(crate) const fn new(value: T) -> Self {
        Self { held: AtomicBool::new(false), slow: std::sync::Mutex::new(()), data: UnsafeCell::new(value) }
    }

    /// Takes the lock (the mode chosen by [`light`]).
    #[inline]
    pub(crate) fn lock(&self) -> RecGuard<'_, T> {
        self.lock_as(light())
    }

    #[inline]
    fn lock_as(&self, light: bool) -> RecGuard<'_, T> {
        if !light {
            let g = self.slow.lock().unwrap_or_else(|e| e.into_inner());
            return RecGuard { lock: self, slow: Some(g) };
        }
        if self.held.compare_exchange_weak(false, true, Ordering::Acquire, Ordering::Relaxed).is_err() {
            self.contended();
        }
        RecGuard { lock: self, slow: None }
    }

    #[cold]
    fn contended(&self) {
        let mut spins = 0u32;
        loop {
            while self.held.load(Ordering::Relaxed) {
                if spins < 128 {
                    std::hint::spin_loop();
                    spins += 1;
                } else {
                    std::thread::yield_now();
                }
            }
            if self.held.compare_exchange_weak(false, true, Ordering::Acquire, Ordering::Relaxed).is_ok() {
                return;
            }
        }
    }
}

pub(crate) struct RecGuard<'a, T> {
    lock: &'a RecLock<T>,
    slow: Option<std::sync::MutexGuard<'a, ()>>,
}

impl<T> Deref for RecGuard<'_, T> {
    type Target = T;
    fn deref(&self) -> &T {
        // SAFETY: the guard holds the lock.
        unsafe { &*self.lock.data.get() }
    }
}

impl<T> DerefMut for RecGuard<'_, T> {
    fn deref_mut(&mut self) -> &mut T {
        // SAFETY: the guard holds the lock, exclusively.
        unsafe { &mut *self.lock.data.get() }
    }
}

impl<T> Drop for RecGuard<'_, T> {
    #[inline]
    fn drop(&mut self) {
        if self.slow.take().is_none() {
            self.lock.held.store(false, Ordering::Release);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;

    fn hammer(light: bool) -> u64 {
        let lock = Arc::new(RecLock::new((0u64, 0u64)));
        let threads: Vec<_> = (0..8)
            .map(|_| {
                let lock = lock.clone();
                std::thread::spawn(move || {
                    for _ in 0..20_000 {
                        let mut g = lock.lock_as(light);
                        // Two fields updated non-atomically: a missed exclusion shows as a mismatch.
                        let (a, b) = *g;
                        assert_eq!(a, b);
                        *g = (a + 1, b + 1);
                    }
                })
            })
            .collect();
        for t in threads {
            t.join().unwrap();
        }
        let g = lock.lock_as(light);
        assert_eq!(g.0, g.1);
        g.0
    }

    #[test]
    fn both_modes_exclude_and_count_every_update() {
        assert_eq!(hammer(true), 160_000);
        assert_eq!(hammer(false), 160_000);
    }

    #[test]
    fn a_guard_gives_the_lock_back() {
        let lock = RecLock::new(1u32);
        {
            let mut g = lock.lock_as(true);
            *g += 1;
        }
        assert_eq!(*lock.lock_as(true), 2);
        assert!(!lock.held.load(Ordering::Relaxed));
    }
}
