//! `REBAR_*` / `VICTORY_*` stems shared with Rebar GPU and Foxhound.

use std::ffi::OsStr;

/// `REBAR_{stem}`, else `VICTORY_{stem}` when Foxhound used that name.
pub(crate) fn stem_var(stem: &str) -> Option<String> {
    let rebar = format!("REBAR_{stem}");
    std::env::var(&rebar)
        .ok()
        .or_else(|| std::env::var(format!("VICTORY_{stem}")).ok())
}

/// [`stem_var`]'s OS-string form.
pub(crate) fn stem_os(stem: &str) -> Option<std::ffi::OsString> {
    let rebar = format!("REBAR_{stem}");
    std::env::var_os(&rebar).or_else(|| std::env::var_os(format!("VICTORY_{stem}")))
}

/// Whether a switch is on unless its variable is `0`.
pub(crate) fn on_unless_zero(stem: &str) -> bool {
    stem_os(stem).is_none_or(|v| v != "0")
}

/// Whether a switch is on only when its variable is `1`.
pub(crate) fn on_if_one(stem: &str) -> bool {
    stem_os(stem).is_some_and(|v| v == "1")
}

/// Trimmed `stem_var` equals `value` (for `XMEM_USED=title`, etc.).
pub(crate) fn stem_eq(stem: &str, value: &str) -> bool {
    stem_var(stem).is_some_and(|v| v.trim() == value)
}

/// Parsed `stem_var` as `T`.
pub(crate) fn stem_parse<T: std::str::FromStr>(stem: &str) -> Option<T> {
    stem_var(stem).and_then(|v| v.trim().parse().ok())
}

/// Whether the environment variable `name` switches something on (`=1`, not `0`).
#[allow(dead_code)] // Foxhound env switch helper; stem_os/on_unless_zero cover call sites
pub(crate) fn rebar_on(name: &str) -> bool {
    std::env::var_os(name).is_some_and(|v| v != OsStr::new("0"))
}
