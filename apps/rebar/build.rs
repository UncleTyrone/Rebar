//! Pack the WPF/PowerShell launcher (scripts + UI assets) into OUT_DIR so
//! `launcher_ui` can embed them in rebar.exe. Skips tests, docs, and .exe wrappers.
//!
//! `EMBED_STAMP.txt` is `CARGO_PKG_VERSION` plus a content hash of every packed
//! file so a launcher UI change re-extracts under `%LOCALAPPDATA%\rebar\launcher`
//! even when the package version is unchanged.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::{env, fs, io};

fn main() -> io::Result<()> {
    let manifest = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    let launcher_src = manifest.join("../../launcher");
    let out = PathBuf::from(env::var("OUT_DIR").unwrap()).join("launcher_embed");
    let _ = fs::remove_dir_all(&out);
    fs::create_dir_all(&out)?;

    println!("cargo:rerun-if-changed={}", launcher_src.display());

    let copy_file = |from: &Path, to: &Path| -> io::Result<()> {
        if let Some(parent) = to.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::copy(from, to)?;
        Ok(())
    };

    let mut hashed: BTreeMap<String, Vec<u8>> = BTreeMap::new();

    // Top-level scripts the UI elevates or ships beside Rebar.ps1, plus license/credits.
    for name in [
        "Rebar.ps1",
        "Set-RebarContainment.ps1",
        "Install-Rebar.ps1",
        "LICENSE",
        "credits.md",
    ] {
        let from = launcher_src.join(name);
        if from.is_file() {
            let bytes = fs::read(&from)?;
            hashed.insert(name.to_owned(), bytes.clone());
            copy_file(&from, &out.join(name))?;
            println!("cargo:rerun-if-changed={}", from.display());
        }
    }

    for dir in ["lib", "ui", "data"] {
        let src = launcher_src.join(dir);
        if !src.is_dir() {
            continue;
        }
        for entry in walk(&src)? {
            let rel = entry.strip_prefix(&launcher_src).unwrap();
            let key = rel.to_string_lossy().replace('\\', "/");
            let bytes = fs::read(&entry)?;
            hashed.insert(key, bytes);
            copy_file(&entry, &out.join(rel))?;
            println!("cargo:rerun-if-changed={}", entry.display());
        }
    }

    // Stamp: version for Get-RebarVersion, hash so UI edits force re-extract.
    let version = env::var("CARGO_PKG_VERSION").unwrap_or_else(|_| "0".into());
    let digest = {
        use std::collections::hash_map::DefaultHasher;
        use std::hash::{Hash, Hasher};
        let mut h = DefaultHasher::new();
        for (path, bytes) in &hashed {
            path.hash(&mut h);
            bytes.hash(&mut h);
        }
        format!("{:016x}", h.finish())
    };
    fs::write(
        out.join("EMBED_STAMP.txt"),
        format!("{version}+{digest}\n"),
    )?;

    Ok(())
}

fn walk(dir: &Path) -> io::Result<Vec<PathBuf>> {
    let mut out = Vec::new();
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.is_dir() {
            out.extend(walk(&path)?);
        } else {
            out.push(path);
        }
    }
    Ok(out)
}
