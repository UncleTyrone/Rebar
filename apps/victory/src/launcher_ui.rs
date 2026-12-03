//! Opens the SandBar launcher (WPF app under `launcher/`) on a bare
//! double-click. The launcher picks the game folder, settings, containment, then
//! starts this same `victory.exe` with `play …` — so this module never boots the
//! title itself.

use std::path::{Path, PathBuf};
use std::process::Command;

/// How the launcher session ended.
pub(crate) enum Outcome {
    /// Not used: the WPF launcher starts `play` itself when the player hits Launch.
    #[allow(dead_code)]
    Play(PathBuf),
    /// Window closed (or could not be opened).
    Quit,
}

/// Last game path the thin GDI launcher used to save (kept for `play` fallbacks).
pub(crate) fn saved_game() -> Option<PathBuf> {
    let file = std::env::var_os("LOCALAPPDATA")
        .map(|base| PathBuf::from(base).join("victory").join("game_path.txt"))?;
    let text = std::fs::read_to_string(file).ok()?;
    let path = PathBuf::from(text.trim());
    path.is_file().then_some(path)
}

fn powershell() -> PathBuf {
    std::env::var_os("SystemRoot")
        .map(|root| {
            PathBuf::from(root)
                .join(r"System32\WindowsPowerShell\v1.0\powershell.exe")
        })
        .filter(|p| p.is_file())
        .unwrap_or_else(|| PathBuf::from("powershell.exe"))
}

/// `launcher\SandBar.ps1` next to this exe, or the repo layout when running from `target\release`.
fn find_script(program: &Path) -> Option<PathBuf> {
    let here = program.parent()?;
    let candidates = [
        here.join("launcher").join("SandBar.ps1"),
        here.join("SandBar.ps1"),
        // target\release\victory.exe → ..\..\launcher\SandBar.ps1
        here.join("..").join("..").join("launcher").join("SandBar.ps1"),
        // target\diag\…
        here.join("..").join("..").join("..").join("launcher").join("SandBar.ps1"),
    ];
    candidates.into_iter().find(|p| p.is_file())
}

/// Shows the SandBar launcher and waits until it closes.
pub(crate) fn run() -> Outcome {
    #[cfg(windows)]
    {
        let Ok(program) = std::env::current_exe() else {
            eprintln!("SandBar: could not find this program's path.");
            return Outcome::Quit;
        };
        let Some(script) = find_script(&program) else {
            eprintln!(
                "SandBar launcher not found beside {}.\n\
                 Keep the `launcher` folder next to victory.exe (or run from the sandbar tree),\n\
                 or start the game with: victory play <path to game_scarlett_master.exe>",
                program.display()
            );
            // Brief pause so a double-click console is readable.
            let _ = Command::new("cmd")
                .args(["/C", "timeout", "/T", "8"])
                .status();
            return Outcome::Quit;
        };
        let script = std::fs::canonicalize(&script).unwrap_or(script);
        let status = Command::new(powershell())
            .args([
                "-NoProfile",
                "-ExecutionPolicy",
                "Bypass",
                "-STA",
                "-File",
            ])
            .arg(&script)
            .env("SANDBAR_BUILD_EXE", &program)
            .status();
        match status {
            Ok(code) if code.success() => Outcome::Quit,
            Ok(code) => {
                eprintln!("SandBar launcher exited with {code}.");
                Outcome::Quit
            }
            Err(e) => {
                eprintln!("SandBar launcher could not start: {e}");
                Outcome::Quit
            }
        }
    }
    #[cfg(not(windows))]
    {
        Outcome::Quit
    }
}
