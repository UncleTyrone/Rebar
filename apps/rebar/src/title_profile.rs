// Ported from foxhound @ 5e44415 (H2.1).
// Edits: install dir stays %LOCALAPPDATA%\rebar\profiles. Status lines keep
// the launcher's `loaded` / `other-version` / `refused` / `not-loaded` words.
//! Finding and installing the title profile (`docs/title-profile-format.md`),
//! the same way for every process that needs it: the run, and the shader
//! commands whose translations it decides (`rebar shaders`, `rebar warm`).

use std::path::{Path, PathBuf};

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
    match hash_file(&exe) {
        Ok(hash) => rebar_profile::find(exe.parent(), &hash),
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

/// `rebar title-profile status|install`, for the launcher: one line each.
pub(crate) fn command(action: crate::ProfileAction) -> anyhow::Result<()> {
    let hashed = |given: &Path| -> anyhow::Result<(PathBuf, [u8; 32])> {
        let exe = executable(given)?;
        let hash = hash_file(&exe).map_err(|e| anyhow::anyhow!("{}: {e}", exe.display()))?;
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
    }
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
        if std::env::var("REBAR_TITLE_PROFILE")
            .is_ok_and(|v| v.trim().eq_ignore_ascii_case("off"))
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
}
