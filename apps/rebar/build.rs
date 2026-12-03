//! Pack the WPF/PowerShell launcher (scripts + UI assets) into OUT_DIR so
//! `launcher_ui` can embed them in rebar.exe. Skips tests, docs, and .exe wrappers.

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

    // Top-level script + license/credits.
    for name in ["Rebar.ps1", "LICENSE", "credits.md"] {
        let from = launcher_src.join(name);
        if from.is_file() {
            copy_file(&from, &out.join(name))?;
        }
    }

    for dir in ["lib", "ui", "data"] {
        let src = launcher_src.join(dir);
        if !src.is_dir() {
            continue;
        }
        for entry in walk(&src)? {
            let rel = entry.strip_prefix(&launcher_src).unwrap();
            copy_file(&entry, &out.join(rel))?;
            println!("cargo:rerun-if-changed={}", entry.display());
        }
    }

    // Stamp so extractors know the payload version.
    fs::write(
        out.join("EMBED_STAMP.txt"),
        format!(
            "{}\n",
            env::var("CARGO_PKG_VERSION").unwrap_or_else(|_| "0".into())
        ),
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
