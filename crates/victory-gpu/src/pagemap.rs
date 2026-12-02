//! Cardpool glue stub: Darner's page map is Wave D / not dual-enabled with cardpool.
//! `texres` defrag refuses to run when [`on`] is true; keep off forever here.

/// Whether the Darner page map is active. Always false in Sandbar (cardpool era).
pub(crate) fn on() -> bool {
    false
}
