//! Test hooks that name a retail executable for display-profile tests.

use std::path::{Path, PathBuf};

/// The retail game executable for optional `native_1440p` / heap tests.
///
/// `REBAR_DISPLAY_PROFILE_TEST_IMAGE` names the file directly. Alternatively
/// `REBAR_PROFILE_TEST_DIR` + `REBAR_PROFILE_TEST_EXE` (or the `VICTORY_`
/// stems) join to the same path.
#[cfg_attr(not(test), allow(dead_code))]
pub(crate) fn display_profile_test_image() -> Option<PathBuf> {
    if let Some(path) = std::env::var_os("REBAR_DISPLAY_PROFILE_TEST_IMAGE") {
        return Some(PathBuf::from(path));
    }
    let dir = std::env::var_os("REBAR_PROFILE_TEST_DIR")
        .or_else(|| std::env::var_os("VICTORY_PROFILE_TEST_DIR"))?;
    let exe = std::env::var_os("REBAR_PROFILE_TEST_EXE")
        .or_else(|| std::env::var_os("VICTORY_PROFILE_TEST_EXE"))?;
    Some(Path::new(&dir).join(exe))
}
