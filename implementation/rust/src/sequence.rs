//! The ordered sequence for `1..=N` (SPECIFICATION.md, R3).
//!
//! [`Generator`] is a small state machine. Its observable state
//! (`current`, `limit`) is the state of the Quint model in `spec/quint`.
#[cfg(verus_keep_ghost)]
use vstd::prelude::*;

use crate::classify::{classify, Classification};
#[cfg(verus_keep_ghost)]
use crate::classify::classify_spec;

#[cfg_attr(verus_keep_ghost, verus_verify)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Generator {
    /// The last number processed; 0 before the first step.
    pub current: u64,
    /// N, the last number to process.
    pub limit: u64,
}

#[cfg_attr(verus_keep_ghost, verus_verify)]
impl Generator {
    #[cfg_attr(verus_keep_ghost, verus_spec(g =>
        ensures g.current == 0, g.limit == limit,
    ))]
    pub fn new(limit: u64) -> Generator {
        Generator { current: 0, limit }
    }

    /// Process the next number, or return `None` once `limit` has been processed.
    #[cfg_attr(verus_keep_ghost, verus_spec(r =>
        requires old(self).current <= old(self).limit,
        ensures
            final(self).limit == old(self).limit,
            final(self).current <= final(self).limit,
            old(self).current < old(self).limit ==>
                final(self).current == old(self).current + 1
                && r == Some(classify_spec(final(self).current)),
            old(self).current == old(self).limit ==>
                final(self).current == old(self).current && r.is_none(),
    ))]
    pub fn step(&mut self) -> Option<Classification> {
        if self.current < self.limit {
            self.current += 1;
            Some(classify(self.current))
        } else {
            None
        }
    }
}

/// All classifications for `1..=n`, in ascending order.
#[cfg_attr(verus_keep_ghost, verus_spec(v =>
    ensures
        v.len() == n,
        forall|i: int| 0 <= i < v.len() ==> v[i] == classify_spec((i + 1) as u64),
))]
pub fn sequence(n: u64) -> Vec<Classification> {
    let mut g = Generator::new(n);
    let mut v = Vec::new();
    #[cfg_attr(verus_keep_ghost, verus_spec(
        invariant
            g.limit == n,
            g.current <= n,
            v.len() == g.current,
            forall|i: int| 0 <= i < v.len() ==> v[i] == classify_spec((i + 1) as u64),
        ensures
            g.current == n,
        decreases n - g.current,
    ))]
    while let Some(c) = g.step() {
        v.push(c);
    }
    v
}
