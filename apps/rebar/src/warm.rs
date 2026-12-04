//! `rebar warm`: host pipelines made ahead of a run (`known_pipelines`), in
//! processes of their own: a compiler that crashes or hangs costs one pipeline.
//!
//! AMD's driver keeps what a process compiles where later runs read it only
//! for the first [`known::DRIVER_CACHE_PARTS`] processes of one executable at
//! a time. The warm used to start two thirds of the logical cores' worth of
//! processes (21 on a 32-thread processor), and what the eleventh and later
//! ones made went into caches no run reads. Now it starts at most
//! [`PROCESSES`] (fewer while other processes of this executable run), each
//! making pipelines on several threads, so as many are made at once as
//! before. `REBAR_WARM_PROCESSES=<n>` sets the number of processes.

mod stderr;

use std::collections::HashSet;
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use rebar_hle::known_pipelines as known;

/// Pipelines a process makes before another takes its place: the compiler's
/// and the translations' memory goes with it.
const AT_ONCE: usize = 40;
/// A pipeline that takes longer is taken for one the compiler hangs on.
const LONGEST: Duration = Duration::from_secs(180);

/// As the runs count one that takes long.
const SLOW_MS: f64 = 1000.0;

/// Processes at most by default: of the driver's cache parts, one is left for
/// a run (or another tool) started meanwhile and one is the warm's own.
const PROCESSES: usize = 8;

/// The processes, and the threads in each, for `jobs` pipelines at once while
/// `others` other processes of this executable run: `asked`
/// (`REBAR_WARM_PROCESSES`), else at most [`PROCESSES`] and no more than
/// the driver's cache parts left (at least one).
fn processes_and_threads(jobs: usize, others: usize, asked: Option<usize>) -> (usize, usize) {
    let jobs = jobs.max(1);
    let processes = asked
        .unwrap_or_else(|| {
            known::DRIVER_CACHE_PARTS
                .saturating_sub(1 + others)
                .min(PROCESSES)
        })
        .clamp(1, jobs);
    (processes, jobs.div_ceil(processes))
}

fn folder() -> Result<PathBuf> {
    let cfg = rebar_core::Config::load()?;
    Ok(cfg.cache_subdir("shaders")?.with_file_name("pipelines"))
}

/// The folders the game's files are in: `REBAR_TITLE_EXE`'s (the launcher
/// sets it), else the configured game folder.
fn game_folders() -> Vec<PathBuf> {
    if let Some(exe) = std::env::var_os("REBAR_TITLE_EXE").map(PathBuf::from) {
        return vec![if exe.is_dir() {
            exe
        } else {
            exe.parent().map(Path::to_path_buf).unwrap_or(exe)
        }];
    }
    crate::default_paths(Vec::new()).unwrap_or_default()
}

/// Containers in `data` the seed still wants, written into the record.
fn consider_containers(seed: &mut known::Seed, data: &[u8]) -> Result<()> {
    for source in crate::shader::sources(data) {
        let Some(bytes) = source.bytes() else {
            continue;
        };
        // A packed record as unpacked, or cut to its header's size;
        // one stored as is runs on to the end of its file.
        let whole = matches!(source, crate::shader::Source::Packed(_)).then_some(&bytes[..]);
        for container in whole.into_iter().chain(crate::shader::exact(&bytes)) {
            let hash = *blake3::hash(container).as_bytes();
            if seed.wants(&hash) {
                seed.add_shader(&hash, container)?;
            }
        }
    }
    Ok(())
}

/// The title profile's list of pipelines (its `pipelines` table; the file
/// `REBAR_PIPELINE_LIST` names in its place): the entries the record lacks
/// are added, their shaders' containers read from the game's own files, so
/// that a first start finds them made as those of earlier runs are (see
/// `known::Seed`). One line says what came of it.
fn seed(dir: &Path) -> Result<()> {
    let list = match std::env::var_os("REBAR_PIPELINE_LIST") {
        Some(file) => std::fs::read(&file)
            .with_context(|| format!("REBAR_PIPELINE_LIST {}", Path::new(&file).display()))?,
        None => {
            let Some(profile) = rebar_profile::get() else {
                return Ok(());
            };
            if !profile.table_names().contains(&"pipelines") {
                return Ok(());
            }
            profile
                .table("pipelines")
                .map_err(|e| anyhow::anyhow!("{e}"))?
        }
    };
    let began = Instant::now();
    std::fs::create_dir_all(dir)?;
    let mut seed = known::Seed::open(dir, &list);
    let mut folders = Vec::new();
    if seed.shaders().0 > 0 {
        folders = game_folders();
        'walk: for root in &folders {
            for entry in walkdir::WalkDir::new(root)
                .into_iter()
                .filter_map(Result::ok)
            {
                if !entry.file_type().is_file()
                    || !crate::translate::may_hold_shaders(entry.path())
                    || entry.metadata().map_or(0, |m| m.len()) > crate::shader::MAX_FILE
                {
                    continue;
                }
                let Ok(data) = std::fs::read(entry.path()) else {
                    continue;
                };
                consider_containers(&mut seed, &data)?;
                let (wanted, found) = seed.shaders();
                if found == wanted {
                    break 'walk;
                }
            }
        }
    }
    let (wanted, found) = seed.shaders();
    let s = seed.finish()?;
    let looked = if wanted == 0 {
        String::new()
    } else if folders.is_empty() {
        format!(" (no game folder to read their {wanted} shaders from)")
    } else {
        format!(" ({found} of {wanted} shaders found)")
    };
    let malformed = if s.malformed > 0 {
        format!(", {} that do not read", s.malformed)
    } else {
        String::new()
    };
    println!(
        "title profile pipelines: {} listed, {} in the record already, {} added, \
         {} without their shaders in the game's files{looked}{malformed}, {:.1} s",
        s.listed,
        s.there,
        s.added,
        s.without_shaders,
        began.elapsed().as_secs_f64()
    );
    Ok(())
}

/// What the pipelines made here are made for (`known::fingerprint`'s translator
/// and driver, this program's path and the card), as 16 hex digits, and the
/// card's name. The driver keeps what is made here by program path and card:
/// made by another copy of this program, or on the other card of a PC with
/// two, a pipeline is not made for this one (v2026.11.27.8 made them all on an
/// RTX 5060 Ti while the runs played on the RTX 5070 beside it: black parts in
/// the picture where the 5070 had not made a pipeline yet).
fn fingerprint() -> (String, String) {
    let card = rebar_shader::emit::host::hardware_adapter()
        .map(|(_, name, _)| name)
        .unwrap_or_default();
    let mut h = blake3::Hasher::new();
    h.update(known::fingerprint().as_bytes());
    h.update(program().as_bytes());
    h.update(card.as_bytes());
    (h.finalize().to_hex()[..16].to_owned(), card)
}

/// This program's path, lowercased: the driver keeps what it makes by it.
fn program() -> String {
    std::env::current_exe()
        .map(|p| p.to_string_lossy().to_lowercase())
        .unwrap_or_default()
}

/// The names `warm-done.txt` (`text`) marks done under `marks`: lines
/// `<marks> <name>`. Lines of builds that marked by the title's key under a
/// fingerprint holding the translator are under other fingerprints.
fn done_names<'a>(text: &'a str, marks: &str) -> HashSet<&'a str> {
    text.lines()
        .filter_map(|line| {
            line.split_once(' ')
                .filter(|(of, _)| *of == marks)
                .map(|(_, name)| name)
        })
        .collect()
}

/// The pipelines of `candidates` (numbers in the file) to make: those whose
/// name (`names`, parallel to `candidates`) is not in `done` (unless
/// `again`), each name once, and those with no name (made as before: one
/// that has no host pipeline is not marked, so a warm with other switches
/// still makes it). Also how many were done already and how many shared a
/// name with an earlier one.
fn to_make(
    candidates: &[usize],
    names: &[Option<String>],
    done: &HashSet<&str>,
    again: bool,
) -> (Vec<usize>, usize, usize) {
    let (mut seen, mut all, mut reused, mut twins) = (HashSet::new(), Vec::new(), 0, 0);
    for (&n, name) in candidates.iter().zip(names) {
        match name {
            Some(name) if !again && done.contains(name.as_str()) => reused += 1,
            Some(name) if !seen.insert(name.as_str()) => twins += 1,
            _ => all.push(n),
        }
    }
    (all, reused, twins)
}

/// The keys `warm-bad.txt` (`text`) holds against `fingerprint`: a pipeline
/// that ended a process stays out until the translator, the driver, this
/// program's path or the card changes, then it is tried again. Lines are
/// `<key> fp=<fingerprint> <why>` (the key first, as the older readers of the
/// journal take it), `<fingerprint> <key>` from builds that put it first, or
/// `<key> <why>` without one from builds before: those stay out whatever
/// the fingerprint. From TaynanGT's Vice-Tay#316, adapting BlueCatsz's
/// Belobug#294.
fn bad_keys<'a>(text: &'a str, fingerprint: &str) -> HashSet<&'a str> {
    let hex = |word: &str, len| word.len() == len && word.bytes().all(|b| b.is_ascii_hexdigit());
    text.lines()
        .filter_map(|line| {
            let mut words = line.split_whitespace();
            let first = words.next()?;
            let second = words.next();
            let (key, recorded) = match second {
                Some(key) if hex(first, 16) && hex(key, 32) => (key, Some(first)),
                _ => (
                    first,
                    second
                        .and_then(|word| word.strip_prefix("fp="))
                        .filter(|fp| hex(fp, 16)),
                ),
            };
            (hex(key, 32) && recorded.is_none_or(|fp| fp.eq_ignore_ascii_case(fingerprint)))
                .then_some(key)
        })
        .collect()
}

/// The fewest pipelines an earlier run's list must hold for `preload` to warm
/// only those (`REBAR_PRELOAD_USED_MIN`). A run that reached the world
/// leaves 2,000 to 4,000; one that ended at the menu or crashed at the start
/// leaves a few, and warming only those left every other pipeline to be made
/// while playing (v2026.11.29.01 to .04: "1 to make" of 60,672, discussion
/// #3156).
const USED_LIST_MIN: usize = 1000;

/// Most passes of one warm over the pipelines a pass left unanswered.
const ROUNDS: usize = 5;

fn used_list_min() -> usize {
    std::env::var("REBAR_PRELOAD_USED_MIN")
        .ok()
        .and_then(|v| v.trim().parse().ok())
        .unwrap_or(USED_LIST_MIN)
}

fn used_list_has_pipelines(list: &str, at_least: usize) -> bool {
    list.lines()
        .filter(|line| !line.trim().is_empty())
        .take(at_least.max(1))
        .count()
        >= at_least.max(1)
}

/// Whether an earlier run left enough pipelines for `preload` to select by
/// default ([`USED_LIST_MIN`]). A missing list is normal before the first
/// run; other read errors are not silently turned into an expensive
/// all-pipeline warm-up.
pub fn used_pipelines_recorded() -> Result<bool> {
    let file = folder()?.join("early-pipelines.txt");
    match std::fs::read_to_string(&file) {
        Ok(list) => Ok(used_list_has_pipelines(&list, used_list_min())),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(false),
        Err(e) => Err(e).with_context(|| format!("reading {}", file.display())),
    }
}

pub fn run(
    jobs: Option<usize>,
    limit: Option<usize>,
    again: bool,
    used: bool,
    these: Option<String>,
    threads: Option<usize>,
) -> Result<()> {
    let dir = folder()?;
    // The same title profile as the run (see `title_profile`). Children take
    // the hash handed down (`REBAR_EXE_BLAKE3`) instead of hashing again.
    crate::title_profile::load_configured(&[]);
    if let Some(these) = these {
        return make(&dir, &these, threads.unwrap_or(1));
    }
    if let Err(e) = seed(&dir) {
        println!("title profile pipelines: not added ({e:#})");
    }
    let began = Instant::now();
    // (A first preload on a PC no run has written pipelines down on yet: none known.)
    std::fs::create_dir_all(&dir).with_context(|| format!("creating {}", dir.display()))?;
    rebar_hle::known_pipelines::use_translations(dir.with_file_name("shaders"));
    // The driver keeps what is made here by program path and card: made by
    // another copy of this program, or on the other card of a PC with two, a
    // pipeline is not made for this one (v2026.11.27.8 made them all on an RTX
    // 5060 Ti while the runs played on the RTX 5070 beside it: black parts in
    // the picture where the 5070 had not made a pipeline yet).
    //
    // `REBAR_WARM_SHARED=1` (with `--used`): the pipelines are also stored in the host
    // pipeline library (`fill_library`), which is named by what is in a pipeline and not
    // by program, so the mark is made without the program's path and any copy of this
    // program with the same translator, driver, card and samplers takes it as done.
    let shared = shared_on() && used;
    // The quarantine (`warm-bad.txt`) follows the translator and its settings, as before.
    let (fingerprint, card) = fingerprint();
    // The done marks are by name (`known::names`): what is in a pipeline, so
    // a change of the translator or of its settings makes again only the
    // pipelines whose translated code or root signature it changed. Old
    // marks (by title key) are under other fingerprints and count for nothing.
    let marks = mark_fingerprint(&known::made_for(), &program(), &card, shared);
    if shared_on() && !used {
        println!(
            "REBAR_WARM_SHARED applies to `warm --used` only: this warm keeps the driver's cache, as before"
        );
    }
    let done_file = dir.join("warm-done.txt");
    let bad_file = dir.join("warm-bad.txt");
    let keys = known::keys(&dir);
    let listed = std::fs::read_to_string(&done_file).unwrap_or_default();
    // A shared mark means "stored in the library": without the library's file it is not trusted.
    let library_dir = library_folder(&dir, std::env::var_os("REBAR_LIBRARY_DIR"));
    let library_there = !shared || library_dir.join(LIBRARY_FILE).is_file();
    if !library_there {
        println!(
            "REBAR_WARM_SHARED: no {LIBRARY_FILE} in {}, earlier marks do not count",
            library_dir.display()
        );
    }
    let done = if library_there {
        done_names(&listed, &marks)
    } else {
        HashSet::new()
    };
    // `--again` and `REBAR_WARM_BAD=0`: those that ended a process are tried again too.
    let listed_bad = if again || std::env::var_os("REBAR_WARM_BAD").is_some_and(|v| v == "0") {
        String::new()
    } else {
        std::fs::read_to_string(&bad_file).unwrap_or_default()
    };
    let bad = bad_keys(&listed_bad, &fingerprint);
    let early = std::fs::read_to_string(dir.join("early-pipelines.txt")).unwrap_or_default();
    let early: HashSet<&str> = early.lines().collect();
    // Those earlier runs drew with first, the others in no order (by key).
    let mut candidates: Vec<usize> = (0..keys.len())
        .filter(|&n| {
            let key = keys[n].as_str();
            !bad.contains(key) && (!used || early.contains(key))
        })
        .collect();
    candidates.sort_by_key(|&n| (!early.contains(keys[n].as_str()), &keys[n]));
    let cores = std::thread::available_parallelism().map_or(4, |n| n.get());
    let jobs = jobs.unwrap_or(cores * 2 / 3).max(1);
    // Naming does not compile: the driver's cache parts are spent by the
    // processes below, not by these threads.
    let naming = Instant::now();
    let names = known::names(&dir, &candidates, jobs);
    let unnamed = names.iter().filter(|n| n.is_none()).count();
    let (mut all, reused, twins) = to_make(&candidates, &names, &done, again);
    all.truncate(limit.unwrap_or(usize::MAX));
    let names: std::collections::HashMap<usize, String> = candidates
        .iter()
        .copied()
        .zip(names)
        .filter_map(|(n, name)| Some((n, name?)))
        .collect();
    let others = known::others_of_this_executable();
    let asked = std::env::var("REBAR_WARM_PROCESSES")
        .ok()
        .and_then(|v| v.trim().parse::<usize>().ok());
    let (processes, threads) = processes_and_threads(jobs, others, asked);
    if processes + 1 + others > known::DRIVER_CACHE_PARTS {
        println!(
            "warning: {processes} processes with this one and {others} others of this program: past {} at once, AMD's driver keeps what a process compiles where no run reads it",
            known::DRIVER_CACHE_PARTS
        );
    }
    println!(
        "{} pipelines known, {} to warm, named in {:.1} s ({unnamed} have no host pipeline here); \
         {reused} made before by what is in them ({marks}, on {card}), {twins} the same as another, {} bad; {} to make, {processes} processes of {threads} threads ({jobs} at once; {others} other processes of this program)",
        keys.len(),
        candidates.len(),
        naming.elapsed().as_secs_f64(),
        bad.len(),
        all.len()
    );
    let total = all.len();
    let state = Mutex::new((Vec::<f64>::new(), 0usize, 0usize));
    let done_out = Mutex::new(
        std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(&done_file)?,
    );
    // (Read back by the runs: these are made beside the others, not before.)
    let made = Mutex::new(Vec::<usize>::new());
    let slow_out = Mutex::new(
        std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(dir.join("slow-pipelines.txt"))?,
    );
    let bad_out = Mutex::new(
        std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(&bad_file)?,
    );
    // Rounds: a pass leaves out the pipelines of a process that ended before it
    // answered for all of them (or never started), and the preload that comes
    // after made them (discussion #3217: "I had to run the precompilation 2-3
    // times"). Those go round again here, until every one is answered (made,
    // refused by the driver, or named in warm-bad.txt) or a round answers none.
    let mut todo = all;
    // A process that ends before it begins any pipeline (it cannot start: a
    // DLL, memory) says nothing of the pipelines: tried once more, then the
    // warm stops rather than blame pipeline after pipeline.
    let cannot_start = AtomicBool::new(false);
    for round in 1..=ROUNDS {
        if cannot_start.load(Ordering::Relaxed) {
            break;
        }
        // Replaced after AT_ONCE pipelines on each of its threads.
        let chunks: Vec<&[usize]> = todo.chunks(AT_ONCE * threads).collect();
        let next = AtomicUsize::new(0);
        let answered = Mutex::new(HashSet::<usize>::new());
        std::thread::scope(|s| {
            for _ in 0..processes.min(chunks.len()) {
                s.spawn(|| {
                    let note = |n: usize, ms: f64, there: bool| {
                        if ms >= SLOW_MS {
                            let _ = writeln!(lock(&slow_out), "\n{} {ms:.0}", keys[n]);
                        }
                        lock(&answered).insert(n);
                        let mut state = lock(&state);
                        state.0.push(ms);
                        state.1 += usize::from(!there);
                        let count = state.0.len();
                        if count.is_multiple_of(1000) {
                            println!(
                                "{count} of {}, {:.0} s",
                                total,
                                began.elapsed().as_secs_f64()
                            );
                        }
                        drop(state);
                        // One with no host pipeline was left out (a
                        // pipeline the run's switches leave out, such as
                        // `CS_RaytracingResolve` without the structure
                        // builder) or refused: not done, so that a warm
                        // with other switches still makes it.
                        // Shared: marked once the library has it (`fill_library`).
                        if there && shared {
                            lock(&made).push(n);
                        } else if there && let Some(name) = names.get(&n) {
                            let _ = writeln!(lock(&done_out), "{marks} {name}");
                        }
                    };
                    let mark_bad = |n: usize, why: &str| {
                        println!("pipeline {n} {}: {why}", keys[n]);
                        let _ = writeln!(lock(&bad_out), "{} fp={fingerprint} {why}", keys[n]);
                        lock(&answered).insert(n);
                        lock(&state).2 += 1;
                    };
                    while let Some(&chunk) = chunks.get(next.fetch_add(1, Ordering::Relaxed)) {
                        let mut rest: Vec<usize> = chunk.to_vec();
                        let mut ended_early = 0;
                        while !rest.is_empty() && !cannot_start.load(Ordering::Relaxed) {
                            let (made_now, begun, ended) = child(&rest, threads, &note);
                            let Some(why) = ended else { break };
                            rest.retain(|n| !made_now.contains(n));
                            if begun.is_empty() && made_now.is_empty() {
                                ended_early += 1;
                                if ended_early >= 2 && !cannot_start.swap(true, Ordering::Relaxed)
                                {
                                    println!(
                                        "warm processes end before they begin a pipeline ({why}): the warm stops; no pipeline is counted bad"
                                    );
                                }
                                continue;
                            }
                            ended_early = 0;
                            if begun.is_empty() {
                                // Ended between pipelines: none is to blame; the rest again.
                                continue;
                            }
                            // Those it was making: each made again alone, so that only
                            // the one the compiler fails on is counted bad.
                            rest.retain(|n| !begun.contains(n));
                            if let [n] = begun[..] {
                                mark_bad(n, &why);
                                continue;
                            }
                            for n in begun {
                                let (made_now, _, ended) = child(&[n], 1, &note);
                                if let Some(why) = ended.filter(|_| !made_now.contains(&n)) {
                                    mark_bad(n, &why);
                                }
                            }
                        }
                    }
                });
            }
        });
        let answered = answered.into_inner().unwrap_or_else(|e| e.into_inner());
        let before = todo.len();
        todo.retain(|n| !answered.contains(n));
        if todo.is_empty() {
            if round > 1 {
                println!("every pipeline to make answered after {round} rounds");
            }
            break;
        }
        if cannot_start.load(Ordering::Relaxed) || todo.len() == before || round == ROUNDS {
            println!(
                "{} pipelines were not made (their processes ended early); the next preload tries them again",
                todo.len()
            );
            break;
        }
        println!(
            "{} pipelines were not made (their processes ended early); making them again, round {} of {ROUNDS}",
            todo.len(),
            round + 1
        );
    }
    let (mut times, refused, crashed) = state.into_inner().unwrap_or_else(|e| e.into_inner());
    times.sort_by(f64::total_cmp);
    let at = |q: f64| {
        times
            .get((times.len() as f64 * q) as usize)
            .copied()
            .unwrap_or(0.0)
    };
    println!(
        "{} made in {:.0} s ({refused} have no host pipeline, {crashed} ended their process); ms each: median {:.1}, p90 {:.1}, p99 {:.1}, most {:.0}, sum {:.0} s",
        times.len(),
        began.elapsed().as_secs_f64(),
        at(0.5),
        at(0.9),
        at(0.99),
        times.last().copied().unwrap_or(0.0),
        times.iter().sum::<f64>() / 1e3
    );
    // Only after the workers are gone: this process is the library's one writer.
    if shared {
        let mut made = made.into_inner().unwrap_or_else(|e| e.into_inner());
        made.sort_unstable();
        if !made.is_empty() {
            fill_library(&dir, &names, &marks, &made, &done_out)?;
        }
    }
    Ok(())
}

/// The library's file in the pipelines folder (`pipeline/library.rs`).
const LIBRARY_FILE: &str = "host-pipelines.bin";

/// The folder that holds the library's file: `REBAR_LIBRARY_DIR` when it names one (a
/// library shared by several cache folders, as proposed upstream in #1583), else the
/// pipelines folder. The done marks stay in the pipelines folder either way.
fn library_folder(pipelines: &Path, shared_dir: Option<std::ffi::OsString>) -> PathBuf {
    match shared_dir {
        Some(d) if !d.is_empty() => PathBuf::from(d),
        _ => pipelines.to_path_buf(),
    }
}

/// `REBAR_WARM_SHARED=1`: `warm --used` stores what it makes in the host pipeline library
/// (`host-pipelines.bin`) and marks it done without the program's path (default: off).
fn shared_on() -> bool {
    std::env::var_os("REBAR_WARM_SHARED").is_some_and(|v| v == "1")
}

/// What a warm's done marks are made under. `shared`: the translator, driver and samplers
/// (`base`) and the card, not the program; the word keeps these marks apart from the ones
/// that mean only "the driver's cache has it". Otherwise as it always was, with the
/// program (lowercased path), since the driver keeps what it makes by program and card.
fn mark_fingerprint(base: &str, program: &str, card: &str, shared: bool) -> String {
    let mut h = blake3::Hasher::new();
    h.update(base.as_bytes());
    if shared {
        h.update(b"shared-library");
    } else {
        h.update(program.as_bytes());
    }
    h.update(card.as_bytes());
    h.finalize().to_hex()[..16].to_owned()
}

/// Makes the host pipelines of `made` (the workers' driver cache has them) in this process,
/// so that each is stored in the game's host pipeline library, and saves it. Each is marked
/// done after a save that has it, so an interrupted pass keeps its marks true.
fn fill_library(
    dir: &Path,
    names: &std::collections::HashMap<usize, String>,
    marks: &str,
    made: &[usize],
    done_out: &Mutex<std::fs::File>,
) -> Result<()> {
    /// Threads making at once (`REBAR_WARM_LIBRARY_THREADS`, 1 to 16).
    const THREADS: usize = 8;
    /// Saved (and marked) again after this many pipelines (each save is the whole file).
    const SAVE_EVERY: usize = 1000;
    let began = Instant::now();
    let cfg = rebar_core::Config::load()?;
    known::use_library(cfg.cache_subdir("shaders")?);
    let threads = std::env::var("REBAR_WARM_LIBRARY_THREADS")
        .ok()
        .and_then(|v| v.trim().parse::<usize>().ok())
        .unwrap_or(THREADS)
        .clamp(1, 16);
    let (count, stored) = (AtomicUsize::new(0), AtomicUsize::new(0));
    let pending = Mutex::new(Vec::<usize>::new());
    let flush = || {
        // Taken before the save: everything in the list was stored before it was put there.
        let taken = std::mem::take(&mut *lock(&pending));
        known::keep_library();
        let mut out = lock(done_out);
        for name in taken.iter().filter_map(|n| names.get(n)) {
            let _ = writeln!(out, "{marks} {name}");
        }
    };
    println!(
        "host pipeline library: making {} pipelines on {threads} threads",
        made.len()
    );
    std::thread::scope(|s| -> Result<()> {
        for t in 0..threads {
            let these: Vec<usize> = made.iter().copied().skip(t).step_by(threads).collect();
            let (count, stored, pending, flush) = (&count, &stored, &pending, &flush);
            spawn_library_worker(s, t, move || {
                let mut last = None;
                known::make(dir, &these, |n, came| match came {
                    None => last = Some(n),
                    Some((_, there)) => {
                        if there && last == Some(n) {
                            stored.fetch_add(1, Ordering::Relaxed);
                            lock(pending).push(n);
                        }
                        let c = count.fetch_add(1, Ordering::Relaxed) + 1;
                        if c.is_multiple_of(250) {
                            println!(
                                "{c} of {} in the library, {:.0} s",
                                made.len(),
                                began.elapsed().as_secs_f64()
                            );
                        }
                        if c.is_multiple_of(SAVE_EVERY) {
                            flush();
                        }
                    }
                });
            })?;
        }
        Ok(())
    })?;
    flush();
    println!(
        "host pipeline library: {} of {} stored and marked, {:.0} s",
        stored.load(Ordering::Relaxed),
        made.len(),
        began.elapsed().as_secs_f64()
    );
    Ok(())
}

fn library_workers(jobs: Option<usize>, pipelines: usize) -> usize {
    let requested =
        jobs.unwrap_or_else(|| std::thread::available_parallelism().map_or(4, |n| n.get()) * 2 / 3);
    requested.max(1).min(pipelines)
}

/// Name of a thread building pipelines into the host library: matches
/// `rebar_gpu::compilemem`'s `rebar-pipelines-*` worker prefix so offline
/// `warm`/`preload` threads serialize patiently under the soft physical-memory
/// floor instead of timing out after 1 s with `E_OUTOFMEMORY` (`0x8007000E`)
/// and leaving pipelines out of `host-pipelines.bin`.
fn library_worker_name(index: usize) -> String {
    format!("rebar-pipelines-warm-{index}")
}

fn spawn_library_worker<'scope, 'env>(
    scope: &'scope std::thread::Scope<'scope, 'env>,
    index: usize,
    work: impl FnOnce() + Send + 'scope,
) -> Result<()> {
    std::thread::Builder::new()
        .name(library_worker_name(index))
        .spawn_scoped(scope, work)
        .with_context(|| format!("spawning pipeline library worker {index}"))?;
    Ok(())
}

/// `REBAR_PRELOAD_SAVE_EVERY=<seconds>` (default: off, saved once at the end): `into_library`
/// also saves the host pipeline library every that many seconds while it works, so a pass
/// stopped by Play now, Quit or a crash keeps what it made and the next start loads those
/// pipelines instead of making them again. Seconds, not a pipeline count: a save writes the
/// whole file (1 to 2 GB once warm) however few pipelines were added, so a time bounds the
/// writing, where a count would write the same file more often through the quick pipelines.
/// Anything that is not a whole number of seconds, and 0, is off; less than 30 is 30.
fn save_every_from(value: Option<&str>) -> Option<Duration> {
    const LEAST_S: u64 = 30;
    let s: u64 = value?.trim().parse().ok()?;
    (s > 0).then(|| Duration::from_secs(s.max(LEAST_S)))
}

/// Counts a library worker out when its thread ends, however it ends.
struct WorkerGone<'a>(&'a AtomicUsize);

impl Drop for WorkerGone<'_> {
    fn drop(&mut self) {
        self.0.fetch_sub(1, Ordering::AcqRel);
    }
}

/// Calls `save` every `every` while any worker is alive (`alive` > 0). The workers go on
/// adding while it writes (the library's own lock holds their stores for the seconds it
/// takes), and what a save leaves out the final one at the end takes.
fn save_in_chunks(alive: &AtomicUsize, every: Duration, mut save: impl FnMut()) {
    let tick = Duration::from_millis(500).min(every);
    let mut last = Instant::now();
    while alive.load(Ordering::Acquire) > 0 {
        std::thread::sleep(tick);
        if alive.load(Ordering::Acquire) > 0 && last.elapsed() >= every {
            save();
            last = Instant::now();
        }
    }
}

/// `rebar preload`'s last step: the pipelines a run makes while it loads
/// (the early list) and those that take a second or more, made again in this
/// process and stored in the host pipeline library the runs load at their
/// start. `run` made them in processes of their own first, so the driver has
/// them and they come quickly; those that ended a process are left out. Not
/// all the known ones: one process holding the compiler's memory for 88,000
/// pipelines is what `AT_ONCE` keeps `run` from.
pub fn into_library(jobs: Option<usize>) -> Result<()> {
    let dir = folder()?;
    let cfg = rebar_core::Config::load()?;
    known::use_library(cfg.cache_subdir("shaders")?);
    let keys = known::keys(&dir);
    let read = |file: &str| std::fs::read_to_string(dir.join(file)).unwrap_or_default();
    let (bad, early, slow) = (
        read("warm-bad.txt"),
        read("early-pipelines.txt"),
        read("slow-pipelines.txt"),
    );
    // As `run` took them: one that ended a process for another translator,
    // driver or card was tried again there.
    let bad = bad_keys(&bad, &fingerprint().0);
    let early: HashSet<&str> = early.lines().collect();
    let slow: HashSet<&str> = slow
        .lines()
        .filter_map(|l| l.split(' ').next())
        .filter(|k| !k.is_empty())
        .collect();
    let mut all: Vec<usize> = (0..keys.len())
        .filter(|&n| {
            let key = keys[n].as_str();
            !bad.contains(key) && (early.contains(key) || slow.contains(key))
        })
        .collect();
    all.sort_by_key(|&n| (!early.contains(keys[n].as_str()), &keys[n]));
    let threads = library_workers(jobs, all.len());
    println!(
        "into the pipeline library: {} pipelines (loading and slow ones), {threads} threads",
        all.len()
    );
    let began = Instant::now();
    let (count, made) = (AtomicUsize::new(0), AtomicUsize::new(0));
    let (alive, save_every) = (
        AtomicUsize::new(0),
        save_every_from(std::env::var("REBAR_PRELOAD_SAVE_EVERY").ok().as_deref()),
    );
    std::thread::scope(|s| -> Result<()> {
        for t in 0..threads {
            let these: Vec<usize> = all.iter().copied().skip(t).step_by(threads).collect();
            let (count, made, total, dir, alive) = (&count, &made, all.len(), &dir, &alive);
            alive.fetch_add(1, Ordering::AcqRel);
            spawn_library_worker(s, t, move || {
                let _gone = WorkerGone(alive);
                known::make(dir, &these, |_, came| {
                    let Some((_, there)) = came else { return };
                    made.fetch_add(usize::from(there), Ordering::Relaxed);
                    let n = count.fetch_add(1, Ordering::Relaxed) + 1;
                    if n.is_multiple_of(500) {
                        println!(
                            "{n} of {total} in the library, {:.0} s",
                            began.elapsed().as_secs_f64()
                        );
                    }
                });
            })?;
        }
        if let Some(every) = save_every {
            let alive = &alive;
            std::thread::Builder::new()
                .name("rebar-pipelines-save".into())
                .spawn_scoped(s, move || save_in_chunks(alive, every, known::keep_library))
                .context("spawning the library saver")?;
        }
        Ok(())
    })?;
    known::keep_preloaded_library().context("saving the preloaded host pipeline library")?;
    println!(
        "{} of {} in the pipeline library in {:.0} s",
        made.load(Ordering::Relaxed),
        all.len(),
        began.elapsed().as_secs_f64()
    );
    Ok(())
}

fn lock<T>(m: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

/// Wait until the output reader finishes or the worker goes silent.
fn watchdog_hung(
    heard: &Mutex<Instant>,
    over: &AtomicBool,
    tick: Duration,
    longest: Duration,
) -> bool {
    loop {
        std::thread::park_timeout(tick);
        if over.load(Ordering::Acquire) {
            return false;
        }
        if lock(heard).elapsed() > longest {
            return true;
        }
    }
}

#[cfg_attr(not(test), allow(dead_code))]
fn run_child(
    mut command: Command,
    count: usize,
    capture_enabled: bool,
    longest: Duration,
    mut each: impl FnMut(usize, f64, bool),
    diagnostic: impl FnOnce(u32, &str, stderr::Tail),
) -> (usize, Option<String>, Option<usize>) {
    let capture = capture_enabled
        .then(stderr::Capture::start)
        .and_then(|result| match result {
            Ok((capture, write)) => {
                command.stderr(Stdio::from(write));
                Some(capture)
            }
            Err(e) => {
                let _ = writeln!(
                    std::io::stderr().lock(),
                    "warm child stderr capture unavailable: {e}"
                );
                None
            }
        });
    if capture.is_none() {
        command.stderr(Stdio::null());
    }
    let mut capture = capture;
    let spawned = command.stdin(Stdio::null()).stdout(Stdio::piped()).spawn();
    // Release the parent's copy of the writer before waiting for any output.
    drop(command);
    let mut process = match spawned {
        Ok(process) => process,
        Err(e) => return (0, Some(format!("not started: {e}")), None),
    };
    let pid = process.id();
    let Some(out) = process.stdout.take() else {
        let _ = process.kill();
        return (0, Some("no output from the process".into()), None);
    };
    let process = Mutex::new(process);
    let (heard, over) = (Mutex::new(Instant::now()), AtomicBool::new(false));
    let hung = AtomicBool::new(false);
    let mut made = 0;
    let mut at = None;
    std::thread::scope(|s| {
        let watchdog = s.spawn(|| {
            if watchdog_hung(&heard, &over, Duration::from_millis(500), longest) {
                hung.store(true, Ordering::Relaxed);
                let _ = lock(&process).kill();
            }
        });
        for line in BufReader::new(out).lines().map_while(Result::ok) {
            *lock(&heard) = Instant::now();
            let mut words = line.split(' ');
            let word = words.next();
            if word == Some("at") {
                at = words.next().and_then(|n| n.parse::<usize>().ok());
            } else if word == Some("made")
                && let (Some(n), Some(ms), Some(there)) = (words.next(), words.next(), words.next())
                && let (Ok(n), Ok(ms)) = (n.parse(), ms.parse())
            {
                made += 1;
                at = None;
                each(n, ms, there == "1");
            }
        }
        over.store(true, Ordering::Release);
        watchdog.thread().unpark();
    });
    let status = lock(&process).wait();
    let tail = capture.as_mut().and_then(stderr::Capture::finish);
    if status.as_ref().is_ok_and(|s| s.success()) {
        return (count, None, None);
    }
    let why = if hung.load(Ordering::Relaxed) {
        format!("hung for {} s", longest.as_secs())
    } else {
        status.map_or_else(|e| e.to_string(), |s| format!("{s}"))
    };
    if let Some(tail) = tail {
        diagnostic(pid, &why, tail);
    }
    (made, Some(why), at)
}

/// Has a process make `these` on `threads` threads; those it made, those it
/// had begun and not made, and how it ended if not well (when well, every one
/// counts as made).
fn child(
    these: &[usize],
    threads: usize,
    mut each: impl FnMut(usize, f64, bool),
) -> (HashSet<usize>, Vec<usize>, Option<String>) {
    let all = || these.iter().copied().collect::<HashSet<usize>>();
    let list: Vec<String> = these.iter().map(usize::to_string).collect();
    let threads_arg = threads.max(1).to_string();
    let listed = list.join(",");
    let capture_stderr = std::env::var_os("REBAR_WARM_CAPTURE_STDERR").is_some_and(|v| v == "1");
    let spawned = std::env::current_exe().and_then(|exe| {
        use std::os::windows::process::CommandExt;
        const IDLE_PRIORITY_CLASS: u32 = 0x40;
        let mut command = Command::new(exe);
        command
            .args(["warm", "--threads", &threads_arg, "--these", &listed])
            .envs(crate::title_profile::child_env())
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .creation_flags(IDLE_PRIORITY_CLASS);
        if capture_stderr {
            match stderr::Capture::start() {
                Ok((capture, write)) => {
                    command.stderr(Stdio::from(write));
                    let child = command.spawn()?;
                    return Ok((child, Some(capture)));
                }
                Err(e) => {
                    let _ = writeln!(
                        std::io::stderr().lock(),
                        "warm child stderr capture unavailable: {e}"
                    );
                }
            }
        }
        command.stderr(Stdio::null());
        command.spawn().map(|child| (child, None))
    });
    let Ok((mut process, mut stderr_capture)) = spawned else {
        return (all(), Vec::new(), None);
    };
    let Some(out) = process.stdout.take() else {
        return (all(), Vec::new(), None);
    };
    let process = Mutex::new(process);
    let (heard, over) = (Mutex::new(Instant::now()), AtomicBool::new(false));
    let hung = AtomicBool::new(false);
    let mut made = HashSet::new();
    // In the order begun, without those made since.
    let mut begun: Vec<usize> = Vec::new();
    std::thread::scope(|s| {
        s.spawn(|| {
            while !over.load(Ordering::Relaxed) {
                std::thread::sleep(Duration::from_millis(500));
                if lock(&heard).elapsed() > LONGEST {
                    hung.store(true, Ordering::Relaxed);
                    let _ = lock(&process).kill();
                    return;
                }
            }
        });
        for line in BufReader::new(out).lines().map_while(Result::ok) {
            *lock(&heard) = Instant::now();
            let mut words = line.split(' ');
            match words.next() {
                Some("at") => {
                    if let Some(Ok(n)) = words.next().map(str::parse::<usize>) {
                        begun.push(n);
                    }
                }
                Some("made") => {
                    if let (Some(n), Some(ms), Some(there)) =
                        (words.next(), words.next(), words.next())
                        && let (Ok(n), Ok(ms)) = (n.parse::<usize>(), ms.parse())
                    {
                        begun.retain(|&b| b != n);
                        made.insert(n);
                        each(n, ms, there == "1");
                    }
                }
                _ => {}
            }
        }
        over.store(true, Ordering::Relaxed);
    });
    let status = lock(&process).wait();
    let pid = lock(&process).id();
    let tail = stderr_capture.as_mut().and_then(stderr::Capture::finish);
    let well = status.as_ref().is_ok_and(|s| s.success());
    if well {
        return (all(), Vec::new(), None);
    }
    let why = if hung.load(Ordering::Relaxed) {
        format!("hung for {} s", LONGEST.as_secs())
    } else {
        status.map_or_else(|e| e.to_string(), |s| format!("{s}"))
    };
    if let Some(mut tail) = tail {
        let bytes = tail.bytes.make_contiguous();
        let text = String::from_utf8_lossy(bytes);
        let _ = writeln!(
            std::io::stderr().lock(),
            "warm child {pid} ({why}): stderr {}/{} bytes (incomplete={}): {text:?}",
            bytes.len(),
            tail.total,
            tail.incomplete
        );
    }
    (made, begun, Some(why))
}

/// What such a process does: `these` on `threads` threads, each with every
/// `threads`-th of them (a line a pipeline begun and made, whole lines).
fn make(dir: &Path, these: &str, threads: usize) -> Result<()> {
    let these: Vec<usize> = these
        .split(',')
        .map(|n| n.parse().context("--these"))
        .collect::<Result<_>>()?;
    let cfg = rebar_core::Config::load()?;
    rebar_hle::known_pipelines::use_translations(cfg.cache_subdir("shaders")?);
    let out = Mutex::new(std::io::stdout());
    let threads = threads.clamp(1, these.len().max(1));
    std::thread::scope(|s| {
        for t in 0..threads {
            let mine: Vec<usize> = these.iter().skip(t).step_by(threads).copied().collect();
            let out = &out;
            s.spawn(move || {
                known::make(dir, &mine, |n, came| {
                    let mut out = lock(out);
                    let told = match came {
                        None => writeln!(out, "at {n}"),
                        Some((ms, there)) => writeln!(out, "made {n} {ms:.2} {}", u8::from(there)),
                    };
                    if told.and_then(|()| out.flush()).is_err() {
                        // Whoever asked is gone.
                        std::process::exit(1);
                    }
                });
            });
        }
    });
    // Without what a run's end does (nothing to save, the host's threads).
    let _ = lock(&out).flush();
    std::process::exit(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// At most eight processes, fewer while others of this program run, as many
    /// at once as asked; `REBAR_WARM_PROCESSES` wins.
    #[test]
    fn processes_keep_to_the_drivers_cache_parts() {
        assert_eq!(processes_and_threads(21, 0, None), (8, 3));
        assert_eq!(processes_and_threads(21, 3, None), (6, 4));
        assert_eq!(processes_and_threads(21, 12, None), (1, 21));
        assert_eq!(processes_and_threads(4, 0, None), (4, 1));
        assert_eq!(processes_and_threads(21, 0, Some(21)), (21, 1));
        assert_eq!(processes_and_threads(0, 0, None), (1, 1));
    }

    /// A container in a game file fills a shader the profile list asks for.
    #[test]
    fn a_game_file_supplies_a_shader_the_list_asks_for() {
        let dir = tempfile::tempdir().unwrap();
        let shader = b"DXBC\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x01\0\0\0\x20\0\0\0\0\0\0\0";
        let hash = *blake3::hash(shader).as_bytes();
        let mut entry = vec![2u8; 16];
        entry.push(1);
        entry.push(5);
        entry.extend(hash);
        entry.push(0);
        let mut list = (entry.len() as u32).to_le_bytes().to_vec();
        list.extend(&entry);
        let mut seed = known::Seed::open(dir.path(), &list);
        assert_eq!(seed.shaders(), (1, 0));
        let mut file = shader.to_vec();
        file.extend(b"carrier");
        consider_containers(&mut seed, &file).unwrap();
        assert_eq!(seed.shaders(), (1, 1));
        let done = seed.finish().unwrap();
        assert_eq!(done.added, 1);
        assert_eq!(done.without_shaders, 0);
        assert_eq!(done.listed, 1);
    }

    /// A pipeline that ended a process stays out under the fingerprint it did
    /// so under, and is tried again under another; lines without one stay out
    /// whatever the fingerprint, and those with the fingerprint first are read.
    #[test]
    fn the_quarantine_follows_the_fingerprint_and_keeps_older_lines() {
        let [current, stale, legacy, first] =
            ['1', '2', '3', '4'].map(|c| c.to_string().repeat(32));
        let fp = "1234567890abcdef";
        let other = "ffffffffffffffff";
        let listed = format!(
            "# not a key\n\n{current} fp={fp} timed out\n{stale} fp={other} ended the process\n{legacy} timed out\n{fp} {first}\n"
        );
        assert_eq!(
            bad_keys(&listed, fp),
            HashSet::from([current.as_str(), legacy.as_str(), first.as_str()])
        );
        assert_eq!(
            bad_keys(&listed, other),
            HashSet::from([stale.as_str(), legacy.as_str()])
        );
        // A fingerprint is compared without case; a word that is not one is a reason.
        assert!(
            bad_keys(&format!("{current} fp=1234567890ABCDEF x"), fp).contains(current.as_str())
        );
        assert!(bad_keys(&format!("{current} fp=nothex x"), other).contains(current.as_str()));
    }

    #[test]
    fn library_workers_each_have_a_pipeline() {
        assert_eq!(library_workers(Some(64), 0), 0);
        assert_eq!(library_workers(Some(64), 3), 3);
        assert_eq!(library_workers(Some(2), 9), 2);
        assert_eq!(library_workers(Some(0), 1), 1);
    }

    #[test]
    fn library_workers_use_the_pipeline_worker_thread_name_prefix() {
        assert_eq!(library_worker_name(0), "rebar-pipelines-warm-0");
        assert!(library_worker_name(7).starts_with("rebar-pipelines-"));
        let seen = Mutex::new(Vec::new());
        std::thread::scope(|s| -> Result<()> {
            for t in 0..2 {
                let seen = &seen;
                spawn_library_worker(s, t, move || {
                    lock(seen).push(std::thread::current().name().unwrap_or_default().to_owned());
                })?;
            }
            Ok(())
        })
        .unwrap();
        let mut names = seen.into_inner().unwrap();
        names.sort();
        assert_eq!(
            names,
            vec!["rebar-pipelines-warm-0", "rebar-pipelines-warm-1"]
        );
    }

    #[test]
    fn used_list_ignores_empty_lines() {
        assert!(!super::used_list_has_pipelines("", 1));
        assert!(!super::used_list_has_pipelines("  \n\t\n", 1));
        assert!(super::used_list_has_pipelines("0123456789abcdef\n", 1));
        assert!(super::used_list_has_pipelines("\n  \n0123456789abcdef", 1));
    }

    #[test]
    fn a_short_used_list_does_not_replace_the_full_warm_up() {
        let line = "0123456789abcdef\n";
        assert!(!super::used_list_has_pipelines(line, super::USED_LIST_MIN));
        assert!(!super::used_list_has_pipelines(
            &line.repeat(super::USED_LIST_MIN - 1),
            super::USED_LIST_MIN
        ));
        assert!(super::used_list_has_pipelines(
            &line.repeat(super::USED_LIST_MIN),
            super::USED_LIST_MIN
        ));
    }

    use std::path::Path;
    use std::thread;

    #[test]
    fn warm_stderr_fixture() {
        let Some(mode) = std::env::var_os("REBAR_TEST_WARM_STDERR_FIXTURE") else {
            return;
        };
        let mode = mode.to_str().unwrap();
        if matches!(mode, "flood" | "success") {
            let mut out = std::io::stderr().lock();
            out.write_all(&[b'x'; 96 * 1024]).unwrap();
            out.write_all(b"diagnostic\xff\x1b\n").unwrap();
            out.flush().unwrap();
            println!("at 42");
            println!("made 42 0.25 0");
            std::io::stdout().flush().unwrap();
        } else if mode == "active" {
            println!("at 42");
            std::io::stdout().flush().unwrap();
        } else if mode == "watchdog" {
            thread::sleep(Duration::from_secs(12));
        }
        std::process::exit(if mode == "success" { 0 } else { 7 });
    }

    fn fixture(mode: &str) -> Command {
        let mut command = Command::new(std::env::current_exe().unwrap());
        command
            .args(["--exact", "warm::tests::warm_stderr_fixture", "--nocapture"])
            .env("REBAR_TEST_WARM_STDERR_FIXTURE", mode);
        command
    }

    /// What a worker does after a process of its own ended with `rest` left,
    /// `ended` badly or not, and `at` the pipeline it had begun and not made.
    #[derive(Debug, PartialEq)]
    enum After {
        /// Nothing left, or it ended well.
        Done,
        /// The pipeline at this place in `rest` ended it: noted as bad, and
        /// the rest goes on after it.
        Blame(usize),
        /// It ended before it began one: no pipeline is noted, and it is tried
        /// again after a pause.
        Again,
    }

    fn after(rest: &[usize], ended: bool, at: Option<usize>) -> After {
        if !ended || rest.is_empty() {
            return After::Done;
        }
        at.and_then(|n| rest.iter().position(|&m| m == n))
            .map_or(After::Again, After::Blame)
    }

    #[test]
    fn drains_large_stderr_without_changing_stdout_protocol() {
        let mut diagnostic = None;
        let mut completed = Vec::new();
        let result = run_child(
            fixture("flood"),
            2,
            true,
            Duration::from_secs(8),
            |n, _, there| completed.push((n, there)),
            |_, _, tail| diagnostic = Some(tail),
        );
        assert_eq!(completed, [(42, false)]);
        assert_eq!(result.0, 1);
        assert!(result.1.is_some());
        assert_eq!(result.2, None);
        let mut tail = diagnostic.unwrap();
        assert_eq!(tail.bytes.len(), 8192);
        assert_eq!(tail.total, 96 * 1024 + b"diagnostic\xff\x1b\n".len() as u64);
        assert!(
            tail.bytes
                .make_contiguous()
                .ends_with(b"diagnostic\xff\x1b\n")
        );
        let escaped = format!(
            "{:?}",
            String::from_utf8_lossy(tail.bytes.make_contiguous())
        );
        assert!(!escaped.contains(['\x1b', '\n']));
    }

    #[test]
    fn stderr_capture_preserves_exit_classification() {
        let longest = Duration::from_secs(8);
        let disabled = run_child(
            fixture("early"),
            1,
            false,
            longest,
            |_, _, _| {},
            |_, _, _| panic!(),
        );
        let enabled = run_child(
            fixture("early"),
            1,
            true,
            longest,
            |_, _, _| {},
            |_, _, _| {},
        );
        assert_eq!(enabled, disabled);
        assert_eq!(after(&[42], enabled.1.is_some(), enabled.2), After::Again);

        let active = run_child(
            fixture("active"),
            1,
            true,
            longest,
            |_, _, _| {},
            |_, _, _| {},
        );
        assert_eq!(after(&[42], active.1.is_some(), active.2), After::Blame(0));
        let success = run_child(
            fixture("success"),
            1,
            true,
            longest,
            |_, _, _| {},
            |_, _, _| panic!(),
        );
        assert_eq!(success, (1, None, None));

        let failed = run_child(
            Command::new("rebar-test-missing-warm-child-b17b89.exe"),
            1,
            true,
            longest,
            |_, _, _| {},
            |_, _, _| panic!(),
        );
        assert!(failed.1.unwrap().starts_with("not started: "));
    }

    #[test]
    fn watchdog_still_cancels_silent_child_with_capture_enabled() {
        let result = run_child(
            fixture("watchdog"),
            1,
            true,
            Duration::from_secs(2),
            |_, _, _| {},
            |_, _, _| {},
        );
        assert_eq!(result, (0, Some("hung for 2 s".into()), None));
    }

    #[test]
    fn library_folder_follows_a_shared_folder_when_named() {
        let here = Path::new("pipelines");
        assert_eq!(library_folder(here, None), here);
        assert_eq!(library_folder(here, Some("".into())), here);
        assert_eq!(
            library_folder(here, Some("shared".into())),
            Path::new("shared")
        );
    }

    #[test]
    fn shared_mark_ignores_the_program() {
        let a = mark_fingerprint("base", r"e:\a\target\diag\rebar.exe", "card", true);
        let b = mark_fingerprint("base", r"e:\b\target\diag\rebar.exe", "card", true);
        assert_eq!(a, b);
    }

    #[test]
    fn shared_mark_follows_translator_driver_and_card() {
        let a = mark_fingerprint("base", "p", "card", true);
        assert_ne!(
            a,
            mark_fingerprint("base2", "p", "card", true),
            "translator, driver, samplers"
        );
        assert_ne!(a, mark_fingerprint("base", "p", "card2", true), "card");
    }

    #[test]
    fn default_mark_keeps_the_program_and_its_old_value() {
        let a = mark_fingerprint("base", r"e:\a\rebar.exe", "card", false);
        assert_ne!(
            a,
            mark_fingerprint("base", r"e:\b\rebar.exe", "card", false)
        );
        // The value as it was made before REBAR_WARM_SHARED existed.
        let mut h = blake3::Hasher::new();
        h.update(b"base");
        h.update(r"e:\a\rebar.exe".as_bytes());
        h.update(b"card");
        assert_eq!(a, h.finalize().to_hex()[..16].to_owned());
    }

    #[test]
    fn shared_and_default_marks_differ() {
        assert_ne!(
            mark_fingerprint("base", "p", "card", true),
            mark_fingerprint("base", "p", "card", false)
        );
    }

    /// Done marks are read by name under this warm's fingerprint only: those of
    /// builds that marked title keys under a fingerprint holding the
    /// translator, and those of another driver, program or card, do not count.
    #[test]
    fn done_marks_are_read_by_name_under_their_fingerprint() {
        let name_a = "a".repeat(32);
        let name_b = "b".repeat(32);
        let text = format!(
            "1111111111111111 {name_a}\n2222222222222222 {name_b}\n\nfffffffffffffff {name_b}\n"
        );
        assert_eq!(
            done_names(&text, "1111111111111111"),
            HashSet::from([name_a.as_str()])
        );
        assert!(done_names(&text, "3333333333333333").is_empty());
    }

    fn name(c: char) -> Option<String> {
        Some(c.to_string().repeat(32))
    }

    /// A pipeline whose name (what is in it) was made before is not made again;
    /// one whose translated code changed has another name and is made; the
    /// same name twice is made once; one with no name is made, as before.
    #[test]
    fn only_pipelines_whose_contents_changed_are_made_again() {
        let made_before = name('a').unwrap();
        let done = HashSet::from([made_before.as_str()]);
        // 10: unchanged; 11: its code changed (a new name); 12: the same as 11;
        // 13: no host pipeline here; 14: unchanged as 10.
        let candidates = [10, 11, 12, 13, 14];
        let names = [name('a'), name('c'), name('c'), None, name('a')];
        let (all, reused, twins) = to_make(&candidates, &names, &done, false);
        assert_eq!((all, reused, twins), (vec![11, 13], 2, 1));
        // `--again`: every name once, done or not.
        let (all, reused, twins) = to_make(&candidates, &names, &done, true);
        assert_eq!((all, reused, twins), (vec![10, 11, 13], 0, 2));
        // Nothing marked (another driver, program or card): all made, each name once.
        let (all, ..) = to_make(&candidates, &names, &HashSet::new(), false);
        assert_eq!(all, vec![10, 11, 13]);
    }

    /// The marks' fingerprint holds no translator: `known::made_for` hashes the
    /// driver and the samplers' order only, and the mark adds the program and
    /// the card. Two settings of the translator give one fingerprint, so their
    /// pipelines with the same contents share their marks.
    #[test]
    fn marks_by_name_follow_program_card_and_driver_only() {
        let a = mark_fingerprint("driver+samplers", "p", "card", false);
        assert_eq!(a, mark_fingerprint("driver+samplers", "p", "card", false));
        assert_ne!(a, mark_fingerprint("driver2+samplers", "p", "card", false));
        assert_ne!(a, mark_fingerprint("driver+samplers", "p2", "card", false));
        assert_ne!(a, mark_fingerprint("driver+samplers", "p", "card2", false));
    }
}
