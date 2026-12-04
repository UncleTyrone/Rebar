// Ported from foxhound @ 5e44415 (H2.1).
// Edits: install dir stays %LOCALAPPDATA%\rebar\profiles. Status lines keep
// the launcher's `loaded` / `other-version` / `refused` / `not-loaded` words.
//! Finding and installing the title profile (`docs/title-profile-format.md`),
//! the same way for every process that needs it: the run, and the shader
//! commands whose translations it decides (`rebar shaders`, `rebar warm`).
//! `rebar warm` hands its children `REBAR_EXE_BLAKE3` and `REBAR_EXE_STAMP`
//! so they do not hash the executable again.

use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::sync::OnceLock;

/// The title's executable and the BLAKE3 hash of its file, once [`load`]
/// (or [`profile_for`]) has hashed it: the processes this one starts use them.
static TITLE: OnceLock<(PathBuf, [u8; 32])> = OnceLock::new();

/// The title's executable for `given`: itself, or the one executable in a
/// folder (the launcher and `rebar run <folder>` give the folder).
pub(crate) fn executable(given: &Path) -> anyhow::Result<PathBuf> {
    crate::run::title_executable(given)
}

/// The BLAKE3 hash of the file at `path`, read as a stream (an executable is
/// 100 MB and more: it is not read whole for this).
fn hash_file(path: &Path) -> std::io::Result<[u8; 32]> {
    let file = std::fs::File::open(path)?;
    let mut hasher = blake3::Hasher::new();
    hasher.update_reader(file)?;
    Ok(*hasher.finalize().as_bytes())
}

/// A file's size and last write time, which a hash handed down is tied to.
fn stamp(path: &Path) -> Option<String> {
    let meta = std::fs::metadata(path).ok()?;
    let written = meta
        .modified()
        .ok()?
        .duration_since(std::time::UNIX_EPOCH)
        .ok()?
        .as_nanos();
    Some(format!("{}:{written}", meta.len()))
}

/// The hash a parent process handed down for `exe` ([`child_env`]): only
/// for the file `REBAR_TITLE_EXE` names, and only while its size and
/// write time are still those `REBAR_EXE_STAMP` gives.
fn handed_down(exe: &Path) -> Option<[u8; 32]> {
    let named = PathBuf::from(std::env::var_os("REBAR_TITLE_EXE")?);
    let (a, b) = (
        std::fs::canonicalize(named).ok()?,
        std::fs::canonicalize(exe).ok()?,
    );
    if a != b || std::env::var("REBAR_EXE_STAMP").ok()? != stamp(exe)? {
        return None;
    }
    let hex = std::env::var("REBAR_EXE_BLAKE3").ok()?;
    let hex = hex.trim();
    if hex.len() != 64 {
        return None;
    }
    let bytes: Option<Vec<u8>> = (0..64)
        .step_by(2)
        .map(|i| u8::from_str_radix(hex.get(i..i + 2)?, 16).ok())
        .collect();
    <[u8; 32]>::try_from(bytes?).ok()
}

/// The BLAKE3 hash of the title's executable `exe`: the one a parent process
/// handed down for this same unchanged file (`REBAR_EXE_BLAKE3`), else
/// read and hashed.
pub(crate) fn exe_hash(exe: &Path) -> std::io::Result<[u8; 32]> {
    match handed_down(exe) {
        Some(hash) => Ok(hash),
        None => hash_file(exe),
    }
}

/// The variables that hand the title's executable and its hash to a process
/// this one starts, so it need not hash the file again ([`exe_hash`]). None
/// before the executable is hashed.
pub(crate) fn child_env() -> Vec<(&'static str, OsString)> {
    let Some((exe, hash)) = TITLE.get() else {
        return Vec::new();
    };
    let Some(stamp) = stamp(exe) else {
        return Vec::new();
    };
    vec![
        ("REBAR_TITLE_EXE", exe.clone().into_os_string()),
        ("REBAR_EXE_BLAKE3", rebar_profile::hex_of(hash).into()),
        ("REBAR_EXE_STAMP", stamp.into()),
    ]
}

/// The title profile for `given` (an executable or its folder), if one is
/// there; `None`, with a line, if the executable cannot be found or read.
pub(crate) fn profile_for(given: &Path) -> Option<rebar_profile::Profile> {
    let exe = match executable(given) {
        Ok(exe) => exe,
        Err(e) => {
            eprintln!("no title profile: {e}");
            return None;
        }
    };
    match exe_hash(&exe) {
        Ok(hash) => {
            let _ = TITLE.set((exe.clone(), hash));
            rebar_profile::find(exe.parent(), &hash)
        }
        Err(e) => {
            eprintln!(
                "the executable {} could not be read for its title profile ({e}): none",
                exe.display()
            );
            None
        }
    }
}

/// Finds and installs the run's title profile for `given`, once a process,
/// before anything asks it.
pub(crate) fn load(given: &Path) {
    rebar_profile::install(profile_for(given));
}

/// The BCPack format's table file for the run (it is not part of this
/// repository, `docs/asset-policy.md`): the file `REBAR_BCPACK_TABLES`
/// names, else the title profile's `bcpack` table (checked against the hash
/// the profile gives); else why there is none. After [`load`].
#[allow(dead_code)] // Rebar dstorage still uses built-in tables; profile path later
pub(crate) fn bcpack_tables() -> Result<Vec<u8>, String> {
    if let Some(path) = std::env::var_os("REBAR_BCPACK_TABLES") {
        let path = PathBuf::from(path);
        return std::fs::read(&path).map_err(|e| {
            format!(
                "the BCPack table file {} (REBAR_BCPACK_TABLES): {e}",
                path.display()
            )
        });
    }
    match rebar_profile::get() {
        Some(profile) => profile.table("bcpack").map_err(|e| format!("{e}")),
        None => Err("no BCPack table file: none in a title profile (table \"bcpack\") and REBAR_BCPACK_TABLES not set; \
                     textures packed with BCPack are not decoded"
            .into()),
    }
}

/// [`load`] for the shader commands: `REBAR_TITLE_EXE`, else the first
/// folder they are given to search, else the configured title folder.
/// Without any, none.
pub(crate) fn load_configured(paths: &[PathBuf]) {
    // `REBAR_TITLE_EXE` (the launcher sets it): the executable itself, so
    // that a folder of several needs no guess.
    let given = std::env::var_os("REBAR_TITLE_EXE")
        .map(PathBuf::from)
        .or_else(|| paths.first().cloned())
        .or_else(|| rebar_core::Config::load().ok().and_then(|cfg| cfg.game_dir));
    match given {
        Some(given) => load(&given),
        None => rebar_profile::install(None),
    }
}

/// `rebar title-profile status|install|pipelines`, for the launcher: one line each
/// (`pipelines` writes the record and prints a `[[table]]` stanza).
pub(crate) fn command(action: crate::ProfileAction) -> anyhow::Result<()> {
    let hashed = |given: &Path| -> anyhow::Result<(PathBuf, [u8; 32])> {
        let exe = executable(given)?;
        let hash = exe_hash(&exe).map_err(|e| anyhow::anyhow!("{}: {e}", exe.display()))?;
        Ok((exe, hash))
    };
    match action {
        crate::ProfileAction::Status { exe } => {
            let (exe, hash) = hashed(&exe)?;
            match rebar_profile::status(exe.parent(), &hash) {
                rebar_profile::Status::Loaded(report) => {
                    let folder = report
                        .file
                        .parent()
                        .map(|d| d.display().to_string())
                        .unwrap_or_default();
                    if report.exe_differs {
                        println!("loaded {folder} exe=differs");
                    } else {
                        println!("loaded {folder}");
                    }
                }
                rebar_profile::Status::Refused(path, why) => {
                    // `REBAR_PROFILE_ANY_EXE=0` refuses a mismatched executable whole.
                    if why.contains("not for this one") {
                        println!("other-version {}", path.display());
                    } else {
                        println!("refused {}: {why}", path.display());
                    }
                }
                rebar_profile::Status::NotLoaded(_) => println!("not-loaded"),
            }
        }
        crate::ProfileAction::Install { profile, exe } => {
            let (_, hash) = hashed(&exe)?;
            let into = rebar_profile::installed_place(&hash)
                .ok_or_else(|| anyhow::anyhow!("LOCALAPPDATA is not set"))?;
            match rebar_profile::install_file(&profile, &hash, &into) {
                Ok(dir) => println!("loaded {}", dir.display()),
                Err(rebar_profile::Refused::Image { .. }) => {
                    println!("other-version {}", profile.display())
                }
                Err(e) => println!("refused {}: {e}", profile.display()),
            }
        }
        #[cfg(windows)]
        crate::ProfileAction::Pipelines { out } => pipelines_table(&out)?,
    }
    Ok(())
}

/// `title-profile pipelines <out>`: the record as a profile's `pipelines`
/// table (`known::list`), the pipelines runs drew with first.
#[cfg(windows)]
fn pipelines_table(out: &Path) -> anyhow::Result<()> {
    let dir = rebar_core::Config::load()?
        .cache_subdir("shaders")?
        .with_file_name("pipelines");
    let mut first = std::collections::HashSet::new();
    for file in ["early-pipelines-runs.txt", "early-pipelines.txt"] {
        let text = std::fs::read_to_string(dir.join(file)).unwrap_or_default();
        first.extend(
            text.lines()
                .filter_map(|l| l.split_whitespace().next())
                .map(str::to_owned),
        );
    }
    let (bytes, n, drawn) = rebar_hle::known_pipelines::list(&dir, &first);
    anyhow::ensure!(
        n > 0,
        "no pipelines whose shaders it holds in the record in {}",
        dir.display()
    );
    std::fs::write(out, &bytes)?;
    let name = out.file_name().map_or_else(
        || out.display().to_string(),
        |n| n.to_string_lossy().into_owned(),
    );
    println!(
        "{n} pipelines ({drawn} drawn with first), {} bytes, written to {}",
        bytes.len(),
        out.display()
    );
    println!(
        "[[table]]\nname = \"pipelines\"\nfile = \"{name}\"\nblake3 = \"{}\"",
        blake3::hash(&bytes).to_hex()
    );
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A folder given in place of the executable: the profile beside the
    /// executable in it is found, and checked against that executable.
    #[test]
    fn a_folder_finds_the_profile_of_the_executable_in_it() {
        let dir = tempfile::tempdir().unwrap();
        let exe = dir.path().join("game.exe");
        std::fs::write(&exe, b"made-up executable bytes").unwrap();
        let hash = blake3::hash(b"made-up executable bytes");
        std::fs::write(
            dir.path().join(rebar_profile::FILE),
            format!("format = 1\n[image]\nblake3 = \"{}\"\n", hash.to_hex()),
        )
        .unwrap();
        assert_eq!(hash_file(&exe).unwrap(), *hash.as_bytes());
        if std::env::var("REBAR_TITLE_PROFILE").is_ok_and(|v| v.trim().eq_ignore_ascii_case("off"))
        {
            assert!(profile_for(dir.path()).is_none());
            return;
        }
        let found = profile_for(dir.path()).expect("the profile beside the executable");
        assert_eq!(found.image(), hash.as_bytes());
        // Another executable's bytes: roles and tables still apply, groups do not
        // (`REBAR_PROFILE_ANY_EXE=0` refuses the profile whole).
        std::fs::write(&exe, b"other bytes").unwrap();
        let any = std::env::var_os("REBAR_PROFILE_ANY_EXE").is_none_or(|v| v != "0");
        if any && std::env::var_os("REBAR_TITLE_PROFILE_DIR").is_none() {
            let again = profile_for(dir.path()).expect("a mismatched profile still applies");
            if again.exe_differs() {
                assert!(again.group_names().is_empty());
            }
        }
    }

    #[test]
    fn a_hash_handed_down_is_used_only_for_the_same_unchanged_file() {
        let dir = tempfile::tempdir().unwrap();
        let exe = dir.path().join("game.exe");
        std::fs::write(&exe, b"made-up executable bytes").unwrap();
        // Nothing handed down (the tests run without the variables): hashed.
        if std::env::var_os("REBAR_TITLE_EXE").is_none() {
            assert!(handed_down(&exe).is_none());
            assert_eq!(
                exe_hash(&exe).unwrap(),
                *blake3::hash(b"made-up executable bytes").as_bytes()
            );
        }
        assert!(stamp(&exe).is_some_and(|s| s.starts_with("24:")));
        if std::env::var("REBAR_TITLE_PROFILE").is_ok_and(|v| v.trim().eq_ignore_ascii_case("off"))
        {
            return;
        }
        let _ = profile_for(&exe);
        let env = child_env();
        if !env.is_empty() {
            assert_eq!(env.len(), 3);
            assert_eq!(
                [env[0].0, env[1].0, env[2].0],
                ["REBAR_TITLE_EXE", "REBAR_EXE_BLAKE3", "REBAR_EXE_STAMP"]
            );
            assert_eq!(env[1].1.len(), 64);
        }
    }
}
