//! Dual-read for Foxhound A-class env stems renamed in Rebar: prefer the
//! successor `REBAR_*` name, then the old `REBAR_*` stem, then `VICTORY_*`.

fn first_var(names: &[&str]) -> Option<String> {
    names.iter().find_map(|n| std::env::var(n).ok())
}

/// `REBAR_CARD_WINDOWS_IDLE_MS`, with `REBAR_CARD_WINDOW_IDLE_MS` and
/// `VICTORY_CARD_WINDOW_IDLE_MS` as fallbacks.
pub(crate) fn card_windows_idle_ms_var() -> Option<String> {
    first_var(&[
        "REBAR_CARD_WINDOWS_IDLE_MS",
        "REBAR_CARD_WINDOW_IDLE_MS",
        "VICTORY_CARD_WINDOW_IDLE_MS",
    ])
}

/// `REBAR_PIPELINE_COMPUTE_WAIT_MS`, with `REBAR_COMPUTE_WAIT_MS` and
/// `VICTORY_COMPUTE_WAIT_MS` as fallbacks.
pub(crate) fn pipeline_compute_wait_ms_var() -> Option<String> {
    first_var(&[
        "REBAR_PIPELINE_COMPUTE_WAIT_MS",
        "REBAR_COMPUTE_WAIT_MS",
        "VICTORY_COMPUTE_WAIT_MS",
    ])
}

/// `REBAR_FRAMEGEN_X`, with `REBAR_FRAMEGEN_FRAMES` and
/// `VICTORY_FRAMEGEN_FRAMES` as fallbacks.
pub(crate) fn framegen_x_var() -> Option<String> {
    first_var(&[
        "REBAR_FRAMEGEN_X",
        "REBAR_FRAMEGEN_FRAMES",
        "VICTORY_FRAMEGEN_FRAMES",
    ])
}

/// `REBAR_FSR_FRAMEGEN`, with version stems as fallbacks (`3` → FSR 3 / `1`).
pub fn fsr_framegen_var() -> Option<String> {
    if let Ok(v) = std::env::var("REBAR_FSR_FRAMEGEN") {
        return Some(v);
    }
    for name in ["REBAR_FSR_FRAMEGEN_VERSION", "VICTORY_FSR_FRAMEGEN_VERSION"] {
        if std::env::var(name).is_ok_and(|v| v.trim() == "3") {
            return Some("1".into());
        }
    }
    None
}

/// `REBAR_FULLSCREEN` (`1` or `stretch`), with `VICTORY_DISPLAY=fullscreen`
/// as a fallback when unset.
pub fn fullscreen_var() -> Option<String> {
    if let Ok(v) = std::env::var("REBAR_FULLSCREEN") {
        return Some(v);
    }
    if std::env::var("VICTORY_DISPLAY").is_ok_and(|v| v.trim().eq_ignore_ascii_case("fullscreen")) {
        return Some("1".into());
    }
    None
}

pub fn fullscreen_os() -> Option<std::ffi::OsString> {
    fullscreen_var().map(Into::into)
}

#[cfg(test)]
mod tests {
    fn clear(names: &[&str]) {
        for name in names {
            // SAFETY: test-only single-threaded env table.
            unsafe { std::env::remove_var(name) };
        }
    }

    fn set(name: &str, value: &str) {
        // SAFETY: test-only single-threaded env table.
        unsafe { std::env::set_var(name, value) };
    }

    #[test]
    fn successor_wins_over_alias_and_victory() {
        let names = [
            "REBAR_CARD_WINDOWS_IDLE_MS",
            "REBAR_CARD_WINDOW_IDLE_MS",
            "VICTORY_CARD_WINDOW_IDLE_MS",
        ];
        clear(&names);
        set("VICTORY_CARD_WINDOW_IDLE_MS", "9000");
        set("REBAR_CARD_WINDOW_IDLE_MS", "8000");
        set("REBAR_CARD_WINDOWS_IDLE_MS", "7000");
        assert_eq!(
            super::card_windows_idle_ms_var().as_deref(),
            Some("7000")
        );
        clear(&names);
    }

    #[test]
    fn victory_display_fullscreen_maps_when_rebar_unset() {
        clear(&["REBAR_FULLSCREEN", "VICTORY_DISPLAY"]);
        set("VICTORY_DISPLAY", "fullscreen");
        assert_eq!(super::fullscreen_var().as_deref(), Some("1"));
        clear(&["REBAR_FULLSCREEN", "VICTORY_DISPLAY"]);
    }

    #[test]
    fn fsr_framegen_version_three_maps_to_one() {
        clear(&[
            "REBAR_FSR_FRAMEGEN",
            "REBAR_FSR_FRAMEGEN_VERSION",
            "VICTORY_FSR_FRAMEGEN_VERSION",
        ]);
        set("VICTORY_FSR_FRAMEGEN_VERSION", "3");
        assert_eq!(super::fsr_framegen_var().as_deref(), Some("1"));
        clear(&[
            "REBAR_FSR_FRAMEGEN",
            "REBAR_FSR_FRAMEGEN_VERSION",
            "VICTORY_FSR_FRAMEGEN_VERSION",
        ]);
    }
}