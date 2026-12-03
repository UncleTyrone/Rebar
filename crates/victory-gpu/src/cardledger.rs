//! Diagnostics hook for bytes on the card by kind (full ledger not ported).
//! The stats panel VRAM bar reads [`on_card`]; hooks stay no-ops until
//! `VICTORY_CARD_LEDGER=1` thickens tracking.

use windows::Win32::Graphics::Direct3D12::ID3D12Heap;

/// What bytes of the card are for (subset; no pagebuf / heap-twin kinds).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
#[repr(u8)]
#[allow(dead_code)]
pub(crate) enum Kind {
    BufferCopy,
    BeforeTwin,
    Window,
    WindowMapped,
    BufferCopyMapped,
    RtArena,
    AheadStore,
    TextureBlockUsed,
    TextureBlockSpare,
    TextureBlockSlack,
    TextureCommitted,
    RenderTarget,
    DepthTarget,
    UavTexture,
    TiledTexture,
    AliasHeap,
    AccelStructure,
    RtScratch,
    RtLeaseSpare,
    Scratch,
    UavPool,
    Indirect,
    SwapChain,
    Streamline,
    DescriptorHeap,
    External,
    OtherMapped,
    OtherLocal,
    Shared,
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

/// Whether the ledger counts (off only with `VICTORY_CARD_LEDGER=0`).
#[allow(dead_code)] // full ledger + stats panel VRAM bar
pub(crate) fn counting() -> bool {
    !std::env::var_os("VICTORY_CARD_LEDGER").is_some_and(|v| v == "0")
}

#[allow(dead_code)]
pub(crate) fn on() -> bool {
    std::env::var_os("VICTORY_CARD_LEDGER").is_some_and(|v| v == "1")
}

/// Live bytes and count per card kind for the stats panel VRAM bar.
#[allow(dead_code)]
pub(crate) fn on_card() -> Option<Vec<(Kind, u64, u64)>> {
    counting().then(Vec::new)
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

/// Logs [`crate::resource::card_ledger_targets`] when the full ledger is on.
#[cfg(windows)]
pub(crate) fn target_lines(frame: u64) {
    if !on() || !frame.is_multiple_of(600) {
        return;
    }
    tracing::info!("{}", crate::pool::ledger_line());
    for line in crate::resource::card_ledger_targets(frame) {
        tracing::info!("{line}");
    }
}
