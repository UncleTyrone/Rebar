//! Diagnostics hook for aliased RT heap chunks (full ledger not ported).

use windows::Win32::Graphics::Direct3D12::ID3D12Heap;

/// What bytes of the card are for (subset used by `alias_rt`).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Kind {
    /// The heaps aliased targets get their tiles from (`crate::alias_rt`).
    AliasHeap,
}

/// No-op unless a full card ledger is ported (`VICTORY_CARD_LEDGER=1`).
pub(crate) fn heap(_heap: &ID3D12Heap, _kind: Kind) {
    let _ = _kind;
}