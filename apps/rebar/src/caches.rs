//! `rebar caches`: the shader translations of other builds in the cache folder, and with
//! `--delete` their removal (the launcher's "Clear old caches" asks first).
//!
//! Each translator keeps its entries in a folder of its own under `shaders`
//! (`t-` and its fingerprint, `shader_cache::translator_stamp`). What is another's: the other `t-`
//! folders, the two-hex-digit folders of the builds before the stamp (every entry of theirs was
//! keyed by a translator that is not this one: such entries are never read again), and temporary
//! files a stopped write left. Nothing else is touched: not this build's folder, not `pipelines`
//! (the host library is rebuilt from what runs use, `REBAR_LIBRARY_REBUILD`), not the patched
//! images, and never the data folder, where the saves are.
//!
//! `--start-over` is prepare-again (`clear-shaders` and F1's clear do the same removal): this
//! build's shader folder (this translator writes straight into `shaders/`) and what `pipelines`
//! holds made from the record (the host library, the warm's done, failed and slow lists). The
//! record itself stays: `known-pipelines.bin`, `known-shaders.bin`, `early-pipelines*`,
//! `static-samplers.txt`. The next preload translates shaders again and rebuilds host pipelines
//! from that record.
//!
//! `--everything` (with `--start-over`): also the record, every build's translations under
//! `shaders/`, and patched images under `images/` (`rebar-image-*.dll`, `native-*`,
//! `upscaler-*`, `1080p-to-*`, `renderer-temporal`). The data folder (saves) is never touched.
//!
//! The lines it prints, for the launcher:
//! `current <stamp>`, then `other <bytes> <name>` for each (`item <bytes> <name>` with
//! `--start-over`), then `total <bytes> <count>`, with `--start-over` also `older 0 0`, and with
//! `--delete` `deleted <bytes> <count>` (and `kept <name> <why>` for one that would not go).

use std::path::{Path, PathBuf};

use anyhow::{Context, Result, ensure};

/// Whether `name` (a folder or file directly in `shaders`) is another build's.
fn others(name: &str, current: &str, dir: bool) -> bool {
    if dir {
        (name.starts_with("t-") && name != current)
            || (name.len() == 2 && name.bytes().all(|b| b.is_ascii_hexdigit()))
    } else {
        name.starts_with(".tmp-")
    }
}

/// Bytes under `path`, links not followed.
fn bytes(path: &Path) -> u64 {
    let Ok(meta) = std::fs::symlink_metadata(path) else {
        return 0;
    };
    if meta.file_type().is_symlink() {
        return 0;
    }
    if !meta.is_dir() {
        return meta.len();
    }
    std::fs::read_dir(path)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| bytes(&e.path()))
        .sum()
}

/// Whether `path` is a link or junction (a reparse point): never followed or removed through.
#[cfg(windows)]
fn reparse(meta: &std::fs::Metadata) -> bool {
    use std::os::windows::fs::MetadataExt;
    const FILE_ATTRIBUTE_REPARSE_POINT: u32 = 0x400;
    meta.file_type().is_symlink() || meta.file_attributes() & FILE_ATTRIBUTE_REPARSE_POINT != 0
}

/// A direct entry of `pipelines/` that prepare-again deletes: the host library
/// and the warm's lists. The record (`known-*.bin`, `early-pipelines*`,
/// `static-samplers.txt`) is not one of these.
pub(crate) fn is_made_pipeline(name: &str) -> bool {
    name.starts_with("host-pipelines.")
        || name == "adapters"
        || name == "warm-done.txt"
        || name == "warm-bad.txt"
        || name == "slow-pipelines.txt"
}

/// The pipeline record: removed only with `--everything`.
const RECORD: [&str; 5] = [
    "known-pipelines.bin",
    "known-shaders.bin",
    "early-pipelines.txt",
    "early-pipelines-runs.txt",
    "static-samplers.txt",
];

/// A patched image the loader wrote (`rebar_loader::prepare`).
fn image_file(name: &str) -> bool {
    name.starts_with("rebar-image-") && name.ends_with(".dll")
}

/// A folder of patched images for one output or upscaler (`run.rs`).
fn image_folder(name: &str) -> bool {
    name.starts_with("native-")
        || name.starts_with("upscaler-")
        || name.starts_with("1080p-to-")
        || name == "renderer-temporal"
}

/// Direct entries of `dir` that `pick` takes, named `<shown>/<name>`.
fn picked(dir: &Path, shown: &str, pick: impl Fn(&str, bool) -> bool) -> Vec<(PathBuf, String)> {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        let Ok(meta) = std::fs::symlink_metadata(entry.path()) else {
            continue;
        };
        if !reparse(&meta) && pick(&name, meta.is_dir()) {
            out.push((entry.path(), format!("{shown}/{name}")));
        }
    }
    out.sort_by(|a, b| a.1.cmp(&b.1));
    out
}

/// What prepare-again takes from the cache folder: this build's `shaders/`
/// (the translator writes straight into it) and the host-pipeline files the
/// record is made into. The record stays unless `everything`.
pub(crate) fn prepare_again(cache: &Path) -> Vec<(PathBuf, String)> {
    prepare_again_with(cache, false)
}

/// Like [`prepare_again`]; with `everything`, also the record and patched images.
pub(crate) fn prepare_again_with(cache: &Path, everything: bool) -> Vec<(PathBuf, String)> {
    let mut items = Vec::new();
    let shaders = cache.join("shaders");
    // Rebar writes this translator's entries straight into `shaders/`: remove the folder whole.
    if std::fs::symlink_metadata(&shaders).is_ok_and(|meta| meta.is_dir() && !reparse(&meta)) {
        items.push((shaders, "shaders".to_owned()));
    }
    items.extend(picked(
        &cache.join("pipelines"),
        "pipelines",
        |name, dir| {
            // `adapters` is a folder of per-GPU host pipelines; other made entries are files.
            if name == "adapters" {
                return dir;
            }
            !dir && (is_made_pipeline(name) || (everything && RECORD.contains(&name)))
        },
    ));
    if everything {
        let images = cache.join("images");
        items.extend(picked(&images, "images", |name, dir| {
            if !dir {
                return image_file(name);
            }
            image_folder(name)
        }));
    }
    items
}

pub fn run(delete: bool, start_over: bool, everything: bool) -> Result<()> {
    let cfg = rebar_core::Config::load()?;
    let current = rebar_gpu::shader_cache::translator_id();
    println!("current {current}");
    // The saves live in the data folder: refuse a cache folder that is it or holds it.
    let canon = |p: &Path| std::fs::canonicalize(p).unwrap_or_else(|_| p.to_path_buf());
    let (cache, data) = (canon(&cfg.cache_dir), canon(&cfg.data_dir));
    ensure!(
        !data.starts_with(&cache) && !cache.starts_with(&data),
        "the cache folder {} and the data folder {} overlap: nothing is removed",
        cache.display(),
        data.display()
    );
    ensure!(!everything || start_over, "--everything needs --start-over");
    if start_over {
        let mut found: Vec<(PathBuf, String, u64)> = Vec::new();
        for (path, name) in prepare_again_with(&cfg.cache_dir, everything) {
            let size = bytes(&path);
            println!("item {size} {name}");
            found.push((path, name, size));
        }
        let total: u64 = found.iter().map(|f| f.2).sum();
        println!("total {total} {}", found.len());
        println!("older 0 0");
        if !delete {
            return Ok(());
        }
        let (mut freed, mut gone) = (0u64, 0usize);
        for (path, name, size) in found {
            let there = std::fs::symlink_metadata(&path).is_ok_and(|meta| !reparse(&meta));
            if !there {
                println!("kept {name} not where it was listed");
                continue;
            }
            let removed = if path.is_dir() {
                std::fs::remove_dir_all(&path)
            } else {
                std::fs::remove_file(&path)
            };
            match removed.with_context(|| format!("removing {}", path.display())) {
                Ok(()) => {
                    freed += size;
                    gone += 1;
                }
                // (In use by a running build, or read only: left, the rest goes on.)
                Err(e) => println!("kept {name} {e:#}"),
            }
        }
        println!("deleted {freed} {gone}");
        return Ok(());
    }
    let root = cfg.cache_subdir("shaders")?;
    let Ok(entries) = std::fs::read_dir(&root) else {
        println!("total 0 0");
        return Ok(());
    };
    let mut found: Vec<(PathBuf, String, u64)> = Vec::new();
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        let Ok(meta) = std::fs::symlink_metadata(entry.path()) else {
            continue;
        };
        if reparse(&meta) || !others(&name, &current, meta.is_dir()) {
            continue;
        }
        let size = bytes(&entry.path());
        println!("other {size} {name}");
        found.push((entry.path(), name, size));
    }
    let total: u64 = found.iter().map(|f| f.2).sum();
    println!("total {total} {}", found.len());
    if !delete {
        return Ok(());
    }
    let (mut freed, mut gone) = (0u64, 0usize);
    for (path, name, size) in found {
        // (Directly in `shaders`, as listed: checked again before it goes.)
        if path.parent() != Some(root.as_path()) || name == current {
            println!("kept {name} not where it was listed");
            continue;
        }
        let removed = if path.is_dir() {
            std::fs::remove_dir_all(&path)
        } else {
            std::fs::remove_file(&path)
        };
        match removed.with_context(|| format!("removing {}", path.display())) {
            Ok(()) => {
                freed += size;
                gone += 1;
            }
            // (In use by a running build, or read only: left, the rest goes on.)
            Err(e) => println!("kept {name} {e:#}"),
        }
    }
    println!("deleted {freed} {gone}");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::{is_made_pipeline, others, prepare_again, prepare_again_with};

    #[test]
    fn only_other_builds_folders_and_stopped_writes() {
        let current = "t-0123456789abcdef";
        assert!(others("t-fedcba9876543210", current, true));
        assert!(!others(current, current, true));
        // The builds before the stamp: entries in two-hex-digit folders.
        assert!(others("3f", current, true));
        assert!(!others("3g", current, true));
        assert!(!others("pipelines", current, true));
        assert!(!others("abc", current, true));
        assert!(others(".tmp-1234-5", current, false));
        assert!(!others("t-fedcba9876543210", current, false));
        assert!(!others("notes.txt", current, false));
    }

    #[test]
    fn made_pipeline_files_are_not_the_record() {
        assert!(is_made_pipeline("host-pipelines.bin"));
        assert!(is_made_pipeline("host-pipelines.next"));
        assert!(is_made_pipeline("host-pipelines.tmp-1"));
        assert!(is_made_pipeline("host-pipelines.count"));
        assert!(is_made_pipeline("adapters"));
        assert!(is_made_pipeline("warm-done.txt"));
        assert!(is_made_pipeline("warm-bad.txt"));
        assert!(is_made_pipeline("slow-pipelines.txt"));
        assert!(!is_made_pipeline("known-pipelines.bin"));
        assert!(!is_made_pipeline("known-shaders.bin"));
        assert!(!is_made_pipeline("early-pipelines.txt"));
        assert!(!is_made_pipeline("early-pipelines-runs.txt"));
        assert!(!is_made_pipeline("static-samplers.txt"));
        assert!(!is_made_pipeline("mine.txt"));
    }

    /// Prepare again: this build's shaders and what was made from the record.
    /// The record, a player's own file and the translated title stay.
    #[test]
    fn prepare_again_keeps_the_record() {
        let base = tempfile::tempdir().unwrap();
        let p = base.path();
        for dir in ["shaders/00", "pipelines/adapters/gpu0", "images"] {
            std::fs::create_dir_all(p.join(dir)).unwrap();
        }
        for file in [
            "shaders/00/a.bin",
            "pipelines/host-pipelines.bin",
            "pipelines/host-pipelines.next",
            "pipelines/warm-done.txt",
            "pipelines/warm-bad.txt",
            "pipelines/slow-pipelines.txt",
            "pipelines/adapters/gpu0/host-pipelines.bin",
            "pipelines/known-pipelines.bin",
            "pipelines/known-shaders.bin",
            "pipelines/early-pipelines.txt",
            "pipelines/early-pipelines-runs.txt",
            "pipelines/static-samplers.txt",
            "pipelines/mine.txt",
            "images/title.dll",
        ] {
            std::fs::write(p.join(file), b"x").unwrap();
        }
        let mut names: Vec<String> = prepare_again(p).into_iter().map(|(_, name)| name).collect();
        names.sort();
        assert_eq!(
            names,
            [
                "pipelines/adapters",
                "pipelines/host-pipelines.bin",
                "pipelines/host-pipelines.next",
                "pipelines/slow-pipelines.txt",
                "pipelines/warm-bad.txt",
                "pipelines/warm-done.txt",
                "shaders",
            ]
        );
    }

    #[test]
    fn everything_also_takes_the_record_and_patched_images() {
        let base = tempfile::tempdir().unwrap();
        let p = base.path();
        for dir in ["shaders", "pipelines", "images/native-2560x1440-sdr"] {
            std::fs::create_dir_all(p.join(dir)).unwrap();
        }
        for file in [
            "pipelines/host-pipelines.bin",
            "pipelines/known-pipelines.bin",
            "pipelines/known-shaders.bin",
            "pipelines/early-pipelines.txt",
            "pipelines/early-pipelines-runs.txt",
            "pipelines/static-samplers.txt",
            "images/rebar-image-0123456789abcdef.dll",
            "images/native-2560x1440-sdr/rebar-image-fedcba9876543210.dll",
        ] {
            if let Some(parent) = p.join(file).parent() {
                let _ = std::fs::create_dir_all(parent);
            }
            std::fs::write(p.join(file), b"x").unwrap();
        }
        let mut names: Vec<String> = prepare_again_with(p, true)
            .into_iter()
            .map(|(_, name)| name)
            .collect();
        names.sort();
        assert!(names.iter().any(|n| n == "shaders"));
        assert!(names.iter().any(|n| n == "pipelines/known-pipelines.bin"));
        assert!(names.iter().any(|n| n == "pipelines/static-samplers.txt"));
        assert!(
            names
                .iter()
                .any(|n| n == "images/rebar-image-0123456789abcdef.dll")
        );
        assert!(names.iter().any(|n| n == "images/native-2560x1440-sdr"));
    }
}
