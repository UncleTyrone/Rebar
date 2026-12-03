//! Opens the full Rebar launcher (WPF / PowerShell) on a bare double-click.
//!
//! The launcher scripts and UI assets are **embedded** in `rebar.exe` at build
//! time (see `build.rs`), extracted under `%LOCALAPPDATA%\rebar\launcher`, then
//! started with this executable as the build (`REBAR_BUILD_EXE`). The launcher
//! picks the game folder, settings, containment, then starts this same
//! `rebar.exe` with `play …`.

use std::path::{Path, PathBuf};
use std::process::Command;

use include_dir::{Dir, include_dir};

static EMBEDDED: Dir<'_> = include_dir!("$OUT_DIR/launcher_embed");

/// How the launcher session ended.
pub(crate) enum Outcome {
    /// Not used: the WPF launcher starts `play` itself when the player hits Launch.
    #[allow(dead_code)]
    Play(PathBuf),
    /// Window closed (or could not be opened).
    Quit,
}

const GAME: &str = "game_scarlett_master.exe";

/// Last game path the launcher / thin fallback saved (kept for `play` fallbacks).
pub(crate) fn saved_game() -> Option<PathBuf> {
    let file = home_dir()?.join("game_path.txt");
    let text = std::fs::read_to_string(file).ok()?;
    let path = PathBuf::from(text.trim());
    path.is_file().then_some(path)
}

fn home_dir() -> Option<PathBuf> {
    if let Some(home) = std::env::var_os("REBAR_HOME") {
        return Some(PathBuf::from(home));
    }
    std::env::var_os("LOCALAPPDATA").map(|base| PathBuf::from(base).join("rebar"))
}

fn powershell() -> PathBuf {
    std::env::var_os("SystemRoot")
        .map(|root| PathBuf::from(root).join(r"System32\WindowsPowerShell\v1.0\powershell.exe"))
        .filter(|p| p.is_file())
        .unwrap_or_else(|| PathBuf::from("powershell.exe"))
}

fn stamp() -> &'static str {
    EMBEDDED
        .get_file("EMBED_STAMP.txt")
        .and_then(|f| std::str::from_utf8(f.contents()).ok())
        .map(str::trim)
        .unwrap_or(env!("CARGO_PKG_VERSION"))
}

/// Extract embedded launcher files when missing or stamp differs.
fn ensure_extracted(dest: &Path) -> Result<(), String> {
    let stamp_path = dest.join("EMBED_STAMP.txt");
    let current = stamp();
    if stamp_path.is_file()
        && std::fs::read_to_string(&stamp_path)
            .ok()
            .is_some_and(|s| s.trim() == current)
        && dest.join("Rebar.ps1").is_file()
    {
        return Ok(());
    }
    let _ = std::fs::remove_dir_all(dest);
    std::fs::create_dir_all(dest).map_err(|e| format!("create {}: {e}", dest.display()))?;
    extract_dir(&EMBEDDED, dest)?;
    Ok(())
}

fn extract_dir(dir: &Dir<'_>, dest: &Path) -> Result<(), String> {
    for file in dir.files() {
        let path = dest.join(file.path());
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("create {}: {e}", parent.display()))?;
        }
        std::fs::write(&path, file.contents())
            .map_err(|e| format!("write {}: {e}", path.display()))?;
    }
    for sub in dir.dirs() {
        extract_dir(sub, dest)?;
    }
    Ok(())
}

fn game_beside(program: &Path) -> Option<PathBuf> {
    let dir = program.parent()?;
    let exe = dir.join(GAME);
    exe.is_file().then_some(dir.to_path_buf())
}

/// Shows the Rebar launcher and waits until it closes.
pub(crate) fn run() -> Outcome {
    #[cfg(windows)]
    {
        let Ok(program) = std::env::current_exe() else {
            eprintln!("Rebar: could not find this program's path.");
            return Outcome::Quit;
        };

        let Some(home) = home_dir() else {
            eprintln!("Rebar: LOCALAPPDATA is not set.");
            return Outcome::Quit;
        };
        let extract_root = home.join("launcher");
        if let Err(e) = ensure_extracted(&extract_root) {
            eprintln!("Rebar: could not unpack the built-in launcher: {e}");
            pause();
            return Outcome::Quit;
        }
        let script = extract_root.join("Rebar.ps1");
        if !script.is_file() {
            eprintln!(
                "Rebar: built-in launcher is missing Rebar.ps1 under {}.",
                extract_root.display()
            );
            pause();
            return Outcome::Quit;
        }

        let mut cmd = Command::new(powershell());
        cmd.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-File"])
            .arg(&script)
            .env("REBAR_BUILD_EXE", &program)
            .env("REBAR_EMBEDDED_LAUNCHER", "1");
        if let Some(game_dir) = game_beside(&program) {
            cmd.env("REBAR_GAME_DIR", game_dir);
        }

        match cmd.status() {
            Ok(code) if code.success() => Outcome::Quit,
            Ok(code) => {
                eprintln!("Rebar launcher exited with {code}.");
                Outcome::Quit
            }
            Err(e) => {
                eprintln!("Rebar launcher could not start: {e}");
                pause();
                Outcome::Quit
            }
        }
    }
    #[cfg(not(windows))]
    {
        Outcome::Quit
    }
}

fn pause() {
    let _ = Command::new("cmd")
        .args(["/C", "timeout", "/T", "8"])
        .status();
}
