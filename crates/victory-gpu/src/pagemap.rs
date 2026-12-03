//! Cardpool glue stub: Darner's page map is Wave D / not dual-enabled with cardpool.
//! `texres` defrag refuses to run when [`on`] is true; keep off forever here.

/// Whether the Darner page map is active. Always false in Sandbar (cardpool era).
pub(crate) fn on() -> bool {
    false
}

/// Stub: full map is Wave D. Ram trim checks [`on`] and skips title idle runs.
pub(crate) fn idle_runs(
    _from: usize,
    _frame: u64,
    _idle: u32,
    _most: usize,
) -> (Vec<(u64, u64)>, usize) {
    (Vec::new(), 0)
}

/// No-op while the page map stays stubbed.
pub(crate) fn cpu_wrote(_at: u64, _len: u64, _frame: u64) {}
