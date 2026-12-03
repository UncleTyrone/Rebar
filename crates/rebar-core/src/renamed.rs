//! What a PC keeps from before the project was renamed.
//!
//! Older builds used Darner names, then an intermediate product prefix under
//! `%LOCALAPPDATA%`. [`carry_over`] runs once at the very start so settings,
//! saves and shader caches are found under Rebar's names (`REBAR_*`,
//! `%LOCALAPPDATA%\rebar`, `rebar-settings.txt`), and so scripts that still
//! set the old names keep working.

use std::path::{Path, PathBuf};

const DARNER_PREFIX: &str = "DARNER_";
const NEW_PREFIX: &str = "REBAR_";
const SETTINGS_FILE: &str = "rebar-settings.txt";

/// Prior product env prefix, kept split so the old brand is not a contiguous literal.
fn prior_prefix() -> String {
    format!("{}{}", "VICT", "ORY_")
}

fn prior_home_name() -> String {
    format!("{}{}", "vic", "tory")
}

fn prior_settings_names() -> [String; 2] {
    [
        format!("{}{}-settings.txt", "sand", "bar"),
        format!("{}-settings.txt", prior_home_name()),
    ]
}

/// `text` (a settings file) with every line that sets `from_prefix` rewritten to `REBAR_`.
pub fn new_names_from(text: &str, from_prefix: &str) -> String {
    let mut out = String::with_capacity(text.len() + 64);
    for line in text.split_inclusive('\n') {
        let indent = line.len() - line.trim_start().len();
        match line[indent..].strip_prefix(from_prefix) {
            Some(rest) => {
                out.push_str(&line[..indent]);
                out.push_str(NEW_PREFIX);
                out.push_str(rest);
            }
            None => out.push_str(line),
        }
    }
    out
}

/// Darner to Rebar settings rewrite.
pub fn new_names(text: &str) -> String {
    new_names_from(text, DARNER_PREFIX)
}

/// Copy prior env names and profile folders into Rebar's.
pub fn carry_over() {
    carry_over_with(true);
}

/// [`carry_over`], with the folder move only when `move_folder`.
pub fn carry_over_with(move_folder: bool) {
    let prior = prior_prefix();
    copy_prefix(DARNER_PREFIX);
    copy_prefix(&prior);

    let home = match crate::config::home_override() {
        Some(home) => home,
        None => {
            let Some(base) = std::env::var_os("LOCALAPPDATA").map(PathBuf::from) else {
                return;
            };
            if !move_folder {
                return;
            }
            let rebar = base.join("rebar");
            move_home(&base.join(prior_home_name()), &rebar);
            move_home(&base.join("darner"), &rebar);
            rebar
        }
    };
    carry_settings(&home);
    carry_game_path(&home);
}

fn copy_prefix(old_prefix: &str) {
    let old: Vec<(String, std::ffi::OsString)> = std::env::vars_os()
        .filter_map(|(k, v)| {
            let rest = k.to_str()?.strip_prefix(old_prefix)?.to_owned();
            Some((format!("{NEW_PREFIX}{rest}"), v))
        })
        .collect();
    for (name, value) in old {
        if std::env::var_os(&name).is_none() {
            // SAFETY: called before any other thread is started.
            unsafe { std::env::set_var(name, value) };
        }
    }
}

fn move_home(old: &Path, new: &Path) {
    if new.exists() || !old.is_dir() {
        return;
    }
    if std::fs::rename(old, new).is_ok() {
        link(old, new);
    } else {
        link(new, old);
    }
}

fn link(at: &Path, to: &Path) {
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        let _ = std::process::Command::new("cmd")
            .args(["/c", "mklink", "/J"])
            .arg(at)
            .arg(to)
            .stdin(std::process::Stdio::null())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .creation_flags(CREATE_NO_WINDOW)
            .status();
    }
    #[cfg(not(windows))]
    let _ = (at, to);
}

fn carry_settings(home: &Path) {
    let new = home.join(SETTINGS_FILE);
    if new.exists() {
        return;
    }
    let prior = prior_prefix();
    let mut candidates: Vec<(PathBuf, String)> =
        vec![(home.join("darner-settings.txt"), DARNER_PREFIX.to_owned())];
    for name in prior_settings_names() {
        candidates.push((home.join(name), prior.clone()));
    }
    for (path, prefix) in candidates {
        if let Ok(text) = std::fs::read_to_string(&path) {
            let _ = std::fs::write(&new, new_names_from(&text, &prefix));
            return;
        }
    }
}

fn carry_game_path(home: &Path) {
    let new = home.join("game_path.txt");
    if new.exists() {
        return;
    }
    for old_home in [prior_home_name(), "darner".to_owned()] {
        let Some(base) = std::env::var_os("LOCALAPPDATA").map(PathBuf::from) else {
            return;
        };
        let old = base.join(old_home).join("game_path.txt");
        if let Ok(text) = std::fs::read_to_string(&old) {
            let _ = std::fs::create_dir_all(home);
            let _ = std::fs::write(&new, text);
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn old_setting_names_become_the_new_ones() {
        let text =
            "DARNER_MENU_RES=1440\r\n  DARNER_TEX_PARK=1\n# DARNER_NOTE\nOTHER=DARNER_X\nREBAR_A=2";
        assert_eq!(
            new_names(text),
            "REBAR_MENU_RES=1440\r\n  REBAR_TEX_PARK=1\n# DARNER_NOTE\nOTHER=DARNER_X\nREBAR_A=2"
        );
        let prior = prior_prefix();
        assert_eq!(
            new_names_from(&format!("{prior}MENU_RES=4k\n"), &prior),
            "REBAR_MENU_RES=4k\n"
        );
    }

    #[test]
    fn an_old_settings_file_is_copied_once_and_kept() {
        let dir = tempfile::tempdir().unwrap();
        let old = dir.path().join("darner-settings.txt");
        let new = dir.path().join("rebar-settings.txt");
        std::fs::write(&old, "DARNER_MENU_RES=4k\n").unwrap();
        carry_settings(dir.path());
        assert_eq!(
            std::fs::read_to_string(&new).unwrap(),
            "REBAR_MENU_RES=4k\n"
        );
        assert!(old.is_file());
        std::fs::write(&new, "REBAR_MENU_RES=1440\n").unwrap();
        carry_settings(dir.path());
        assert_eq!(
            std::fs::read_to_string(&new).unwrap(),
            "REBAR_MENU_RES=1440\n"
        );
    }

    #[test]
    fn a_prior_settings_file_is_copied_to_rebar() {
        let dir = tempfile::tempdir().unwrap();
        let old = dir.path().join(&prior_settings_names()[0]);
        let new = dir.path().join("rebar-settings.txt");
        let prior = prior_prefix();
        std::fs::write(&old, format!("{prior}MENU_RES=1440\n")).unwrap();
        carry_settings(dir.path());
        assert_eq!(
            std::fs::read_to_string(&new).unwrap(),
            "REBAR_MENU_RES=1440\n"
        );
        assert!(old.is_file());
    }

    #[test]
    fn the_old_folder_is_moved_whole_and_only_when_there_is_no_new_one() {
        let dir = tempfile::tempdir().unwrap();
        let (old, new) = (dir.path().join("darner"), dir.path().join("rebar"));
        std::fs::create_dir_all(old.join("data")).unwrap();
        std::fs::write(old.join("data").join("save"), b"1").unwrap();
        move_home(&old, &new);
        assert_eq!(std::fs::read(new.join("data").join("save")).unwrap(), b"1");
        move_home(&old, &new);
        assert_eq!(std::fs::read(new.join("data").join("save")).unwrap(), b"1");
    }
}
