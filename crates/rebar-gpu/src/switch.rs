//! The `REBAR_*` on/off switches (`REBAR_D3D12_DEBUG=1` and its siblings).

use std::ffi::OsStr;

/// Whether a switch's value turns it on: it is set, and is not `0`.
///
/// A switch used to be on whenever its variable existed, so `REBAR_D3D12_WARP=0` (typed to switch it off, or left
/// over from comparing two runs) still selected the software adapter. Any other value keeps the old meaning.
fn value_is_on(value: Option<&OsStr>) -> bool {
    value.is_some_and(|v| v != "0")
}

/// Whether the environment variable `name` switches something on.
pub(crate) fn on(name: &str) -> bool {
    value_is_on(std::env::var_os(name).as_deref())
}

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

/// Whether a switch is on only when its stem is `1`.
pub(crate) fn on_if_one(stem: &str) -> bool {
    stem_os(stem).is_some_and(|v| v == "1")
}

/// Whether a switch is on unless its stem is `0`.
pub(crate) fn on_unless_zero(stem: &str) -> bool {
    stem_os(stem).is_none_or(|v| v != "0")
}

/// Like [`toggled!`](`crate::toggled!`) for `REBAR_{stem}` / `VICTORY_{stem}` (on unless `0`).
pub(crate) fn toggled_stem(stem: &str) -> bool {
    #[cfg(any(feature = "diagnostics", feature = "ab"))]
    {
        let rebar = format!("REBAR_{stem}");
        if let Some(bit) = crate::ab::bit(&rebar) {
            return crate::ab::on(bit);
        }
    }
    stem_os(stem).is_none_or(|v| v != "0")
}

/// Like [`asked_for!`](`crate::asked_for!`) for `REBAR_{stem}` / `VICTORY_{stem}` (on only if `1`).
pub(crate) fn asked_for_stem(stem: &str) -> bool {
    #[cfg(any(feature = "diagnostics", feature = "ab"))]
    {
        let rebar = format!("REBAR_{stem}");
        if let Some(bit) = crate::ab::bit(&rebar) {
            return crate::ab::on(bit);
        }
    }
    stem_os(stem).is_some_and(|v| v == "1")
}

/// A switch that is on unless its variable is `0`, read once; with
/// `REBAR_AB` naming it (diagnostics builds, `crate::ab`), on and off while
/// the title runs.
#[cfg(windows)]
#[macro_export]
#[doc(hidden)]
macro_rules! toggled {
    ($name:literal) => {{
        #[cfg(any(feature = "diagnostics", feature = "ab"))]
        {
            static BIT: std::sync::OnceLock<Result<bool, u32>> = std::sync::OnceLock::new();
            match BIT.get_or_init(|| match $crate::ab::bit($name) {
                Some(bit) => Err(bit),
                None => Ok(std::env::var_os($name).is_none_or(|v| v != "0")),
            }) {
                Ok(on) => *on,
                Err(bit) => $crate::ab::on(*bit),
            }
        }
        #[cfg(not(any(feature = "diagnostics", feature = "ab")))]
        {
            static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
            *ON.get_or_init(|| std::env::var_os($name).is_none_or(|v| v != "0"))
        }
    }};
}

/// A switch that is off unless its variable is `1`, read once; with
/// `REBAR_AB` naming it (diagnostics builds), on and off while the title
/// runs.
#[cfg(windows)]
#[macro_export]
#[doc(hidden)]
macro_rules! asked_for {
    ($name:literal) => {{
        static ASKED: std::sync::OnceLock<Result<bool, u32>> = std::sync::OnceLock::new();
        let asked = ASKED.get_or_init(|| {
            #[cfg(any(feature = "diagnostics", feature = "ab"))]
            if let Some(bit) = $crate::ab::bit($name) {
                return Err(bit);
            }
            Ok(std::env::var_os($name).is_some_and(|v| v == "1"))
        });
        match *asked {
            Ok(on) => on,
            #[cfg(any(feature = "diagnostics", feature = "ab"))]
            Err(bit) => $crate::ab::on(bit),
            #[cfg(not(any(feature = "diagnostics", feature = "ab")))]
            Err(_) => false,
        }
    }};
}

#[cfg(test)]
mod tests {
    use super::value_is_on;
    use std::ffi::OsStr;

    #[test]
    fn unset_is_off() {
        assert!(!value_is_on(None));
    }

    #[test]
    fn zero_is_off() {
        assert!(!value_is_on(Some(OsStr::new("0"))));
    }

    #[test]
    fn one_is_on() {
        assert!(value_is_on(Some(OsStr::new("1"))));
    }

    #[test]
    fn other_values_keep_their_old_meaning() {
        // Documented as `=1`; anything else that was on before stays on: only `0` is new.
        for value in ["", "true", "yes", "2", "00", " 0", "0 "] {
            assert!(value_is_on(Some(OsStr::new(value))), "{value:?}");
        }
    }
}
