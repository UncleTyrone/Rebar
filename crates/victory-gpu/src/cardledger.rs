//! Diagnostics hook for aliased RT heap chunks (full ledger not ported).

use windows::Win32::Graphics::Direct3D12::ID3D12Heap;

/// What bytes of the card are for (subset used by `alias_rt`).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Kind {
    /// The heaps aliased targets get their tiles from (`crate::alias_rt`).
    AliasHeap,
    /// Card buffer made ahead of list recording ([`crate::host::reserve`]).
    AheadStore,
    /// Packed hash slots (`crate::pack`); ledger no-op until full card ledger.
    #[allow(dead_code)]
    BeforeTwin,
}

/// How a shared buffer is used when [`shared_use`] is called.
#[derive(Clone, Copy)]
pub(crate) enum Use {
    ListScratch,
  #[allow(dead_code)]
    TitleCopy,
  #[allow(dead_code)]
    CardRefused,
  #[allow(dead_code)]
    SecondSide,
  #[allow(dead_code)]
    CopyOf,
  #[allow(dead_code)]
    RtSpill,
  #[allow(dead_code)]
    TitleView,
}

/// No-op unless a full card ledger is ported (`VICTORY_CARD_LEDGER=1`).
pub(crate) fn heap(_heap: &ID3D12Heap, _kind: Kind) {
    let _ = _kind;
}

/// No-op ledger hook for shared buffer reuse paths.
pub(crate) fn shared_use(_object: &impl windows::core::Interface, _usage: Use) {}

/// No-op ledger hook when a buffer's role changes.
pub(crate) fn retag(_object: &impl windows::core::Interface, _kind: Kind) {}

/// No-op until full card ledger (`crate::pack`).
#[allow(dead_code)]
pub(crate) fn asked(_object: &impl windows::core::Interface, _bytes: u64) {
    let _ = _bytes;
}

/// No-op until full card ledger (`crate::pack`).
#[allow(dead_code)]
pub(crate) fn asked_by(_kind: Kind, _plus: u64, _minus: u64) {
    let _ = (_kind, _plus, _minus);
}