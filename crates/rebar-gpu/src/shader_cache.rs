//! Translated shaders kept on disk (decision 0003): under the configured
//! cache folder, keyed by the container's content and by the translator
//! (the BLAKE3 of its sources) and its settings, so a changed translator
//! never serves an old translation. Entries go through
//! `rebar-pipeline`'s content-addressed cache, which writes them
//! atomically; an entry that does not read back is translated again.
//!
//! The entry is our own encoding of [`HostShader`]: a field added to it
//! must be added to `encode` and `decode` too, and [`FORMAT`] raised.

use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Condvar, Mutex, OnceLock};

use rebar_pipeline::{Cache, CacheKey, Converter};
use rebar_shader::emit::{HostShader, StaticSampler, UserData};
use rebar_shader::resource::RootIndexedView;
use rebar_shader::{HwStage, RootType};

/// The form of an entry. This file is not part of the translator's
/// fingerprint (`build.rs`), so a change to `encode` or `decode` that old
/// entries do not read back right must raise it.
pub(crate) const FORMAT: u32 = 1;

static CACHE: OnceLock<Cache> = OnceLock::new();
static HITS: AtomicU64 = AtomicU64::new(0);
static MISSES: AtomicU64 = AtomicU64::new(0);

/// Keeps translated shaders in `dir` from now on.
/// `REBAR_SHADER_CACHE_DAYS=n`: entries not used for `n` days are removed,
/// on a thread of their own (a folder kept every translation each translator
/// change made: 77,082 entries, 2.7 GB).
pub fn use_shader_cache(dir: PathBuf) {
    #[cfg(windows)]
    crate::pipeline::samplers::use_folder(dir.with_file_name("pipelines"));
    match Cache::open(dir) {
        Ok(cache) => {
            let days = std::env::var("REBAR_SHADER_CACHE_DAYS")
                .ok()
                .and_then(|v| v.parse::<u64>().ok());
            if let Some(days) = days.filter(|&d| d > 0) {
                let cache = cache.clone();
                let max_age = std::time::Duration::from_secs(days * 24 * 60 * 60);
                let _ = std::thread::Builder::new()
                    .name("shader cache prune".into())
                    .spawn(move || {
                        cache.prune(max_age);
                    });
            }
            let _ = CACHE.set(cache);
        }
        Err(e) => tracing::warn!(error = %e, "no shader cache"),
    }
}

/// What this build translates shaders with: the hash of the translator's
/// sources and the entry form. A cache made under another one holds nothing
/// this build reads (every key differs), so play mode clears it at the start.
pub fn translator_id() -> String {
    format!("{} {FORMAT}", env!("REBAR_TRANSLATOR"))
}

/// Whether translations are kept on disk: what is let go in memory can be
/// read again ([`crate::pipeline::Shader::let_dxil_go`]).
pub(crate) fn open() -> bool {
    CACHE.get().is_some()
}

/// Shaders found in the cache and translated since the start.
pub(crate) fn counts() -> (u64, u64) {
    (HITS.load(Ordering::Relaxed), MISSES.load(Ordering::Relaxed))
}

/// The switches that pick the form of a translation, by name and value in its
/// key. Without them there, a run with `REBAR_WAVE_WIDE=0` was served the
/// translations an earlier run of the same executable had cached with the
/// switch unset. Runs with `REBAR_LOOPS_WAVE=0`, `REBAR_LDS_FIRST_INIT=0`
/// (the water light's tests, #739), `REBAR_LDS_INIT_HOIST=0`,
/// `REBAR_HDR_CLAMP=0`, `REBAR_SAMPLED_MARKS=1` or `REBAR_DEFRAG=0` still
/// were. The other switches the translator reads are in the key another way or
/// change no translation: the tests check each of them.
const KEYED: [&str; 82] = [
    "REBAR_EXACT64",
    "REBAR_VIEW_START_REMAINDER",
    "REBAR_WAVE_WIDE",
    "REBAR_WATER_VOLUME_PORTALS",
    "REBAR_WATER_ALL_WRITE",
    "REBAR_WATER_LOCAL_PLAIN",
    "REBAR_WATER_TILE_APPEND",
    "REBAR_WAVE_DEEP_SKIPS",
    "REBAR_WAVE_OWN_BITS",
    "REBAR_WAVE_LOCAL",
    "REBAR_LDS_WRITE_ONLY_OK",
    "REBAR_LDS_LAST_RESORT",
    "REBAR_LDS_ISOLATED_ADD",
    "REBAR_WAVE_WIDE_FALLBACK",
    "REBAR_WAVE_WIDE_FALLBACK_SKIP",
    "REBAR_WAVE_WIDE_REFUSED",
    "REBAR_WAVE_WIDE_GENERIC",
    "REBAR_FAULT_NOTES_WAVE",
    "REBAR_CUT_LANE_COUNT",
    "REBAR_HWRT_MIN_T",
    "REBAR_F16_NEAREST",
    "REBAR_FILTER_3D",
    "REBAR_HELPER_OWN",
    "REBAR_FIRSTLANE_OWN",
    "REBAR_FIRST_HALF",
    "REBAR_STRICT_JOINS",
    "REBAR_UNIFORM_LOADS",
    "REBAR_MESH_OUTPUT_STRICT",
    "REBAR_BVH_FENCES",
    "REBAR_BVH_BOUNDS",
    "REBAR_BVH_MISS",
    "REBAR_HW_RT_CENSUS",
    "REBAR_SHADOW_RAYS_LIT",
    "REBAR_NAN_SCRUB",
    "REBAR_NAN_GUARD",
    "REBAR_MEMORY_NEAR",
    "REBAR_MESH_LINK",
    "REBAR_QUAD_DIVERGENT",
    "REBAR_THREAD_TICKET",
    "REBAR_LDS_LOOP_ATOMICS",
    "REBAR_LDS_BOUNDS",
    "REBAR_LDS_BOUNDS_EXEMPT",
    "REBAR_LDS_MESH_FREE",
    "REBAR_LDS_UNBOUNDED",
    "REBAR_MEET_LOWERING",
    "REBAR_RAW_HIGH",
    "REBAR_LOOPS_WAVE",
    "REBAR_LDS_FIRST_INIT",
    "REBAR_LDS_INIT_HOIST",
    "REBAR_HDR_CLAMP",
    "REBAR_SAMPLED_MARKS",
    "REBAR_DEFRAG",
    "REBAR_SAFE_SINGLE_WAVE",
    "REBAR_CODE_TABLE_AFTER",
    "REBAR_WAVE_FOLDED",
    "REBAR_WAVE_FOLDED_ONLY",
    "REBAR_WAVE_FOLDED_SKIP",
    "REBAR_WAVE_FOLDED_FIRST",
    "REBAR_WAVE_PAIR",
    "REBAR_WAVE_PAIR_NOT",
    "REBAR_MINMAX_NONZERO",
    "REBAR_MED3_CLAMP",
    "REBAR_VMEM_ALIGN4",
    "REBAR_LEGACY_MUL_FORMS",
    "REBAR_GUARD_LIVENESS",
    "REBAR_LDS_BATCH",
    "REBAR_PAIR_FIRST",
    "REBAR_LEGACY_FINITE",
    "REBAR_MOVREL_WATERFALL",
    "REBAR_LICM_CBUF",
    "REBAR_ATOMIC_SUB_LOOP",
    "REBAR_NULL_VIEW",
    "REBAR_TYPED_STORE_BASE",
    "REBAR_HEAP_VIEW_ADDRESSES",
    "REBAR_HOST_FLOAT",
    "REBAR_INT_NATIVE",
    "REBAR_AMD_DIMS_APART",
    "REBAR_AMD_FOLD_BITS",
    "REBAR_USER_NODE",
    "REBAR_GLASS_DITHER_OFF",
    "REBAR_GLASS_DIRT_OPACITY",
    "REBAR_KILL_CONTINUE",
];

/// What identifies a translation beside its container: the translator
/// (the BLAKE3 of its sources, `build.rs`), the settings it runs with, and
/// what it was told of the host. Not our executable: a rebuild of anything
/// else used to translate every shader again.
fn build() -> [u8; 32] {
    // The view heap's null slot differs by host GPU: a translation cached
    // without the clamp must not be served (`host_settings` below).
    crate::descriptor::host::probe_view_limit();
    static FIXED: OnceLock<Vec<u8>> = OnceLock::new();
    let fixed = FIXED.get_or_init(|| {
        let limit = rebar_shader::emit::loop_limit();
        if limit != rebar_shader::emit::DEFAULT_LOOP_LIMIT {
            tracing::warn!(
                limit,
                "REBAR_SHADER_LOOP_LIMIT: translated loops stop sooner"
            );
        }
        let mut bytes = env!("REBAR_TRANSLATOR").as_bytes().to_vec();
        bytes.extend_from_slice(&FORMAT.to_le_bytes());
        bytes.extend_from_slice(&limit.to_le_bytes());
        // Which group barriers wait is part of the translation too.
        bytes.push(rebar_shader::emit::group_sync());
        // So are the switches that pick the form of a translation ([`KEYED`]).
        for name in KEYED {
            bytes.extend_from_slice(name.as_bytes());
            append_setting_value(&mut bytes, std::env::var_os(name).as_deref());
        }
        for stem in ["LOOP_TRIPS", "STALL_LANES"] {
            if let Some(v) = crate::switch::stem_os(stem) {
                bytes.extend_from_slice(stem.as_bytes());
                bytes.push(b'=');
                bytes.extend_from_slice(v.as_encoded_bytes());
                bytes.push(0);
            }
        }
        // `REBAR_BVH_MISS` is in that list by its value, but whether rays
        // miss every node is that and the title's builder being off
        // (`rebar_shader::emit::bvh_miss`). `rebar play` sets the switch
        // always and the menu's RAY TRACING sets the builder: under one key
        // a run with the builder was served the translations of the runs
        // without it, and a run without it those of a run with. Keyed only
        // where the switch is set: the caches of runs without it are what
        // they were. With `REBAR_HW_RT=1` the fallback misses whatever the
        // switch says (`rebar_shader::emit::bvh_miss`): keyed then too, so a
        // run with `REBAR_BVH_MISS=0` or unset is not served the walks of
        // the builds before (the switch's value alone said "walk").
        if std::env::var_os("REBAR_BVH_MISS").is_some_and(|v| v == "1") || rebar_shader::emit::hw_rt() {
            bytes.extend_from_slice(if rebar_shader::emit::bvh_miss() { b"rays miss every node\0".as_slice() } else { b"rays walk: the builder runs\0" });
        }
        // So is whether pixel programs keep the console's early depth test
        // (`REBAR_EARLY_DEPTH=1`): only while it is on, so that the
        // translations cached without it are still served without it.
        if rebar_shader::emit::early_depth() {
            tracing::info!(
                "REBAR_EARLY_DEPTH=1: pixel programs whose console code tests depth before them get the host's early depth-stencil test"
            );
            bytes.extend_from_slice(b"REBAR_EARLY_DEPTH=1");
            bytes.push(0);
        }
        // And the NaN scrub (`REBAR_NAN_SCRUB=1`), only while it is on, as above.
        if std::env::var_os("REBAR_NAN_SCRUB").is_some_and(|v| v == "1") {
            bytes.extend_from_slice(b"REBAR_NAN_SCRUB=1");
            bytes.push(0);
        }
        // And sampled-slot marks (`REBAR_SAMPLED_MARKS=1`): shaders translated
        // with root UAV `u251` (`SLOT_SAMPLED`) must never be served when the
        // switch is off, or `draw` leaves the root UAV unbound and the GPU faults.
        if rebar_shader::emit::sampled_marks_on() {
            bytes.extend_from_slice(b"REBAR_SAMPLED_MARKS=1");
            bytes.push(0);
        }
        // (Programs with loop limits of their own are keyed apart, `host_shader`.)
        let named = rebar_shader::emit::program_loop_limits();
        if !named.is_empty() {
            tracing::warn!(programs = ?named, "REBAR_SHADER_LOOP_LIMIT_OF: these programs' loops stop sooner");
        }
        // And which clean-up passes ran over the translated code.
        bytes.extend_from_slice(&rebar_shader::emit::shader_opt().to_le_bytes());
        // Ray-tracing node tests answering no hit (`REBAR_BVH_NO_HIT=1`,
        // opt-in; off by default and never active with `REBAR_BVH_BUILDER=1`).
        // Keyed only when active so default full-traversal caches stay valid.
        if rebar_shader::emit::bvh_no_hit() {
            bytes.extend_from_slice(b"REBAR_BVH_NO_HIT=1\0");
        }
        // Renderer port 5 (`REBAR_PORT_CBV=1`): constant buffers read as raw
        // bytes. Only when on, so the translations cached without it keep
        // their key.
        if rebar_shader::emit::constants_raw() {
            bytes.extend_from_slice(b"REBAR_PORT_CBV=1");
        }
        // Hardware ray tracing (`REBAR_HW_RT=1`): traversal loops lifted to
        // `RayQuery`. Only when on, as above.
        if rebar_shader::emit::hw_rt() {
            bytes.extend_from_slice(b"REBAR_HW_RT=1\0");
            // `REBAR_HW_RT_LIFT=0` (diagnostic): no loop lifted. Only when
            // set, so the lifted translations keep their key.
            if !rebar_shader::emit::hw_rt_lift() {
                bytes.extend_from_slice(b"REBAR_HW_RT_LIFT=0\0");
            }
        }
        bytes
    });
    let mut hash = blake3::Hasher::new();
    hash.update(fixed);
    if let Some(knee) = rebar_shader::emit::particle_knee() {
        hash.update(b"REBAR_PARTICLE_KNEE");
        hash.update(&knee.to_bits().to_le_bytes());
    }
    for value in rebar_shader::emit::host_settings() {
        hash.update(&value.to_le_bytes());
    }
    *hash.finalize().as_bytes()
}

/// Unset can select a built-in policy while an explicitly empty value opts out.
/// Encode presence separately. Environment values cannot contain a NUL.
fn append_setting_value(bytes: &mut Vec<u8>, value: Option<&std::ffi::OsStr>) {
    bytes.push(b'=');
    bytes.push(u8::from(value.is_some()));
    if let Some(value) = value {
        bytes.extend_from_slice(value.as_encoded_bytes());
    }
    bytes.push(0);
}

/// What tells one set of translations from another ([`build`]).
pub(crate) fn translation() -> [u8; 32] {
    build()
}

/// Puts the translation of `container` into the cache before any title asks
/// for it (`rebar shaders`): whether it was there already, or why it does
/// not translate. The host is opened first, as a run does: what the card
/// can do decides the form of some programs.
pub fn precompile(container: &[u8]) -> Result<bool, String> {
    let _ = crate::host::host();
    let misses = MISSES.load(Ordering::Relaxed);
    host_shader(container)?;
    // (Counts other threads' misses too: the caller only adds them up.)
    Ok(MISSES.load(Ordering::Relaxed) == misses)
}

/// Translations the pipeline workers run at once, when
/// `REBAR_TRANSLATE_JOBS` is set: `n`, or `auto` for the host's
/// processors less the title's (an Xbox Series title has 7 cores, 14
/// threads), at least one. Unset, the workers translate as many as they
/// are. The title's own threads never wait here: a draw that asks for a
/// shader first translates it at once.
const TITLE_THREADS: usize = 14;

struct Turns {
    limit: usize,
    busy: Mutex<usize>,
    free: Condvar,
}

struct Turn<'a>(&'a Turns);

impl Turns {
    fn new(limit: usize) -> Self {
        Self {
            limit: limit.max(1),
            busy: Mutex::new(0),
            free: Condvar::new(),
        }
    }

    fn take(&self) -> Turn<'_> {
        let mut busy = self.busy.lock().unwrap_or_else(|e| e.into_inner());
        while *busy >= self.limit {
            busy = self.free.wait(busy).unwrap_or_else(|e| e.into_inner());
        }
        *busy += 1;
        Turn(self)
    }
}

impl Drop for Turn<'_> {
    fn drop(&mut self) {
        *self.0.busy.lock().unwrap_or_else(|e| e.into_inner()) -= 1;
        self.0.free.notify_one();
    }
}

/// A turn to translate when this is a pipeline worker (`pipeline::make`)
/// and `REBAR_TRANSLATE_JOBS` asks for a limit.
fn worker_turn() -> Option<Turn<'static>> {
    static TURNS: OnceLock<Option<Turns>> = OnceLock::new();
    if !std::thread::current()
        .name()
        .is_some_and(|n| n.starts_with("rebar-pipelines-"))
    {
        return None;
    }
    let turns = TURNS.get_or_init(|| {
        let asked = std::env::var("REBAR_TRANSLATE_JOBS").ok()?;
        let processors = std::thread::available_parallelism().map_or(2, |n| n.get());
        let limit = match asked.trim() {
            "auto" => processors.saturating_sub(TITLE_THREADS),
            n => n.parse().ok()?,
        };
        tracing::info!(
            limit = limit.max(1),
            "translations at once on the pipeline workers"
        );
        Some(Turns::new(limit))
    });
    turns.as_ref().map(Turns::take)
}

/// The translation of a console shader container, from the cache when
/// there is one.
pub(crate) fn host_shader(container: &[u8]) -> Result<HostShader, String> {
    shader_variant(container, None)
}

pub(crate) enum MeshLink<'a> {
    Pixel { masked: bool },
    Mesh(Option<&'a [u8]>),
}

pub(crate) fn linked_shader(container: &[u8], link: MeshLink<'_>) -> Result<HostShader, String> {
    shader_variant(container, Some(link))
}

/// The translation of a pixel shader container for draws under the
/// console's sample mask (`rebar_shader::emit::with_pixel_mask`), cached
/// apart from its plain one.
#[cfg_attr(not(windows), allow(dead_code))]
pub(crate) fn host_shader_masked(container: &[u8]) -> Result<HostShader, String> {
    shader_variant_as(container, None, true)
}

fn shader_variant(container: &[u8], link: Option<MeshLink<'_>>) -> Result<HostShader, String> {
    shader_variant_as(container, link, false)
}

fn variant_masked(link: Option<&MeshLink<'_>>, masked: bool) -> bool {
    masked || matches!(link, Some(MeshLink::Pixel { masked: true }))
}

fn variant_key(base: [u8; 32], link: Option<&MeshLink<'_>>, masked: bool) -> [u8; 32] {
    let masked = variant_masked(link, masked);
    let mut key = base;
    if let Some(link) = link {
        let mut hasher = blake3::Hasher::new();
        hasher.update(&key);
        match link {
            MeshLink::Pixel { .. } => {
                hasher.update(b"linked pixel");
            }
            MeshLink::Mesh(pixel) => {
                hasher.update(b"linked mesh");
                if let Some(pixel) = pixel {
                    hasher.update(pixel);
                }
            }
        }
        key = *hasher.finalize().as_bytes();
    }
    if masked {
        let mut hasher = blake3::Hasher::new();
        hasher.update(&key);
        hasher.update(b"pixel-mask");
        key = *hasher.finalize().as_bytes();
    }
    key
}

/// The title's batch culling programs, by the first 16 hex digits of their
/// containers' BLAKE3. Translated with a floor under their stores
/// ([`cull_floor_mb`], [`emit::with_store_floor`]).
const CULLS: [&str; 4] = [
    "17af15c4015cb4b6",
    "55679a0547649d0b",
    "89d08e561897d4e5",
    "fdd56d97a806bcca",
];

/// The byte of the bindless table at which the culling programs' view of the
/// whole heap sits (heap index `(table + 5920) >> 5`).
const CULL_VIEW: u32 = 5920;

/// `REBAR_CULL_FLOOR_MB` (16 by default; `0`: off): in the culling programs
/// ([`CULLS`]), threads whose byte of the whole-heap view lies below this
/// many MiB skip stores and atomics through it.
fn cull_floor_mb() -> u32 {
    static MB: OnceLock<u32> = OnceLock::new();
    *MB.get_or_init(|| parse_cull_floor(std::env::var("REBAR_CULL_FLOOR_MB").ok().as_deref()))
}

fn parse_cull_floor(value: Option<&str>) -> u32 {
    value
        .and_then(|v| v.trim().parse::<u32>().ok())
        .unwrap_or(16)
        .min(2047)
}

fn cull_floor(container: &[u8]) -> Option<u32> {
    let mb = cull_floor_mb();
    if mb == 0 {
        return None;
    }
    let hash = blake3::hash(container).to_hex();
    let hash = &hash[..16];
    if !CULLS.contains(&hash) {
        return None;
    }
    static SAID: Mutex<Vec<String>> = Mutex::new(Vec::new());
    let mut said = SAID.lock().unwrap_or_else(|e| e.into_inner());
    if !said.iter().any(|s| s == hash) {
        said.push(hash.to_owned());
        tracing::info!(
            shader = hash,
            mb,
            "REBAR_CULL_FLOOR_MB: this culling program's stores through its view of the title's whole heap are skipped below that many MiB of it (=0: off)"
        );
    }
    Some(mb)
}

fn floor_translated(hash: &str, mb: u32, stores: u32) {
    if stores == 0 {
        tracing::warn!(
            shader = hash,
            mb,
            "REBAR_CULL_FLOOR_MB: no store of this culling program was found to go through the view at byte 5920 of its table: nothing keeps it from the first bytes of the title's heap"
        );
    } else {
        tracing::info!(
            shader = hash,
            mb,
            stores,
            "REBAR_CULL_FLOOR_MB: culling program translated with the floor"
        );
    }
}

fn shader_variant_as(
    container: &[u8],
    link: Option<MeshLink<'_>>,
    masked: bool,
) -> Result<HostShader, String> {
    let masked = variant_masked(link.as_ref(), masked);
    use rebar_shader::emit;
    let floor = cull_floor(container);
    // Programs the run's title profile names as addressing shared memory past their own size
    // (role `lds_unbounded`, `REBAR_LDS_UNBOUNDED=0`: bounded as every other).
    static ANY_LDS: OnceLock<bool> = OnceLock::new();
    let any_lds = *ANY_LDS.get_or_init(|| !crate::title::hashes("lds_unbounded").is_empty());
    let unbounded = |c: &[u8]| {
        emit::lds_unbounded() && any_lds && {
            let hash = blake3::hash(c);
            let id = u64::from_be_bytes(hash.as_bytes()[..8].try_into().expect("eight bytes"));
            crate::title::plays(&format!("{id:016x}"), "lds_unbounded")
        }
    };
    // (The container's name as run logs give it, for the settings that name programs.)
    let translate = |c: &[u8]| {
        let _turn = worker_turn();
        let hash = blake3::hash(c).to_hex();
        let run = || match &link {
            None => emit::translate(c),
            Some(MeshLink::Pixel { .. }) => emit::link_pixel(c),
            Some(MeshLink::Mesh(pixel)) => emit::link_mesh(c, *pixel),
        };
        let floored = || match floor {
            None => run(),
            Some(mb) => {
                let (out, stores) = emit::with_store_floor(CULL_VIEW, mb << 20, run);
                if out.is_ok() {
                    floor_translated(&hash[..16], mb, stores);
                }
                out
            }
        };
        let lds_free = unbounded(c);
        emit::with_program(&hash[..16], || {
            let go = || {
                if masked {
                    emit::with_pixel_mask(floored)
                } else {
                    floored()
                }
            };
            let out = if lds_free {
                emit::with_lds_unbounded(go)
            } else {
                go()
            };
            // (The programs still held to their header's LDS size, to find the face ones
            // missing from the exempt list.)
            #[cfg(feature = "diagnostics")]
            if emit::lds_clamped() > 0 {
                tracing::info!(
                    shader = %&hash[..16],
                    accesses = emit::lds_clamped(),
                    mesh = emit::lds_clamped_mesh(),
                    "LDS bounds kept"
                );
            }
            let notes = emit::take_notes();
            if notes.typed_stores_at_base > 0 {
                tracing::info!(
                    shader = %&hash[..16],
                    stores = notes.typed_stores_at_base,
                    "typed buffer stores at a scalar or built offset, made where that offset is 0 (REBAR_TYPED_STORE_BASE=0 refuses the program)"
                );
            }
            out
        })
        .map_err(|e| e.to_string())
    };
    let mut key = variant_key(build(), link.as_ref(), masked);
    if let Some(mb) = floor {
        let mut hasher = blake3::Hasher::new();
        hasher.update(&key);
        hasher.update(b"cull-floor");
        hasher.update(&mb.to_le_bytes());
        key = *hasher.finalize().as_bytes();
    }
    let shader = match CACHE.get() {
        // A program with a loop limit of its own (`REBAR_SHADER_LOOP_LIMIT_OF`) has its own
        // key, the variant's with the limit; every other program keeps the one it had.
        Some(cache) => match rebar_shader::emit::program_loop_limit(container) {
            Some(limit) => {
                let mut named = blake3::Hasher::new();
                named.update(&key);
                named.update(b"REBAR_SHADER_LOOP_LIMIT_OF=");
                named.update(&limit.to_le_bytes());
                cached(cache, named.finalize().as_bytes(), container, translate)
            }
            None => cached(cache, &key, container, translate),
        },
        None => translate(container),
    }?;
    // Its static samplers into the list every process makes them from.
    #[cfg(windows)]
    crate::pipeline::samplers::know(&shader.static_samplers);
    Ok(shader)
}

/// The cache entry's converter: the build and the container in, the
/// encoded translation out, retaining the shader for the caller.
struct Translate<F> {
    translate: F,
    produced: Mutex<Option<HostShader>>,
}

impl<F: Fn(&[u8]) -> Result<HostShader, String> + Send + Sync> Converter for Translate<F> {
    fn id(&self) -> &'static str {
        "shader.dxil"
    }
    fn version(&self) -> u32 {
        // The build fingerprint in the input does the versioning.
        1
    }
    fn convert(&self, input: &[u8]) -> anyhow::Result<Vec<u8>> {
        let shader = (self.translate)(&input[32..]).map_err(anyhow::Error::msg)?;
        let encoded = encode(&shader);
        *self.produced.lock().unwrap_or_else(|e| e.into_inner()) = Some(shader);
        Ok(encoded)
    }
}

fn cached(
    cache: &Cache,
    build: &[u8; 32],
    container: &[u8],
    translate: impl Fn(&[u8]) -> Result<HostShader, String> + Send + Sync,
) -> Result<HostShader, String> {
    let input = [&build[..], container].concat();
    let mut converter = Translate {
        translate,
        produced: Mutex::new(None),
    };
    let key = CacheKey::new(&converter, &input);
    let path = cache.path_for(&key);
    if let Some(shader) = std::fs::read(&path).ok().and_then(|bytes| decode(&bytes)) {
        if !rebar_shader::emit::sampled_marks_on()
            && shader.root_uavs.contains(&rebar_shader::emit::SLOT_SAMPLED)
        {
            tracing::debug!(
                entry = %entry_name(&path),
                "shader cache entry carries SLOT_SAMPLED while REBAR_SAMPLED_MARKS=0; translating again"
            );
            let _ = std::fs::remove_file(&path);
        } else {
            HITS.fetch_add(1, Ordering::Relaxed);
            Cache::mark_used(&path);
            tracing::debug!(entry = %entry_name(&path), "shader from the cache");
            return Ok(shader);
        }
    }

    let published = cache.convert_and_store(&key, &converter, &input);
    if let Some(shader) = converter
        .produced
        .get_mut()
        .unwrap_or_else(|e| e.into_inner())
        .take()
    {
        MISSES.fetch_add(1, Ordering::Relaxed);
        match published {
            Ok(()) => tracing::debug!(entry = %entry_name(&path), "shader translated and cached"),
            Err(error) => {
                tracing::debug!(entry = %entry_name(&path), %error, "shader translated, cache write failed")
            }
        }
        return Ok(shader);
    }
    Err(format!(
        "{:#}",
        published.expect_err("successful conversion retains its shader")
    ))
}

/// An entry's name without the folders above it (they are the user's).
fn entry_name(path: &std::path::Path) -> String {
    let parent = path
        .parent()
        .and_then(|p| p.file_name())
        .unwrap_or_default();
    format!(
        "<path>/{}/{}",
        parent.to_string_lossy(),
        path.file_name().unwrap_or_default().to_string_lossy()
    )
}

const MAGIC: &[u8; 4] = b"VSH1";
const STAGES: [HwStage; 8] = [
    HwStage::Ls,
    HwStage::Hs,
    HwStage::Es,
    HwStage::Gs,
    HwStage::Vs,
    HwStage::Ps,
    HwStage::Ms,
    HwStage::Cs,
];

fn root_code(r: RootType) -> u32 {
    match r {
        RootType::Constants => 0,
        RootType::Descriptor => 1,
        RootType::Table => 2,
        RootType::ImmediateSampler => 3,
        RootType::ResourceHeap => 4,
        RootType::SamplerHeap => 5,
        RootType::Other(x) => 6 + x,
    }
}

fn root_type(code: u32) -> RootType {
    match code {
        0 => RootType::Constants,
        1 => RootType::Descriptor,
        2 => RootType::Table,
        3 => RootType::ImmediateSampler,
        4 => RootType::ResourceHeap,
        5 => RootType::SamplerHeap,
        x => RootType::Other(x - 6),
    }
}

/// Exact VSH1 serialized size: ten fixed words, byte payloads and records.
fn encoded_len(s: &HostShader) -> usize {
    40 + s.dxil.len()
        + 16 * s.user_data.len()
        + 16 * s.samplers.len()
        + 40 * s.static_samplers.len()
        + s.root_cbvs.len()
        + s.root_srvs.len()
        + s.root_uavs.len()
        + 20 * s.root_indexed_views.len()
        + ray_queries_len(&s.ray_queries)
}

/// With `REBAR_HW_RT=1`: the ray queries' record after the rest, none for
/// a program without any (so the entries of every other one are as before).
fn ray_queries_len(q: &rebar_shader::emit::RayQueries) -> usize {
    if *q == rebar_shader::emit::RayQueries::default() {
        return 0;
    }
    16 + 12 * q.tlas_srvs.len() + q.why.as_ref().map_or(0, String::len)
}

/// Little-endian words and length-prefixed lists.
fn encode(s: &HostShader) -> Vec<u8> {
    // Allocate once; avoid growing and copying a potentially large DXIL
    // payload when its metadata is appended.
    let mut out = Vec::with_capacity(encoded_len(s));
    out.extend_from_slice(MAGIC);
    let word = |out: &mut Vec<u8>, v: u32| out.extend(v.to_le_bytes());
    let stage = STAGES.iter().position(|&x| x == s.stage).unwrap_or(0) as u32;
    word(&mut out, stage);
    word(&mut out, s.dxil.len() as u32);
    out.extend(&s.dxil);
    word(&mut out, s.user_data.len() as u32);
    for u in &s.user_data {
        for v in [u.index, u32::from(u.slot), root_code(u.root), u.dword] {
            word(&mut out, v);
        }
    }
    word(&mut out, s.samplers.len() as u32);
    for sampler in &s.samplers {
        for &v in sampler {
            word(&mut out, v);
        }
    }
    word(&mut out, s.static_samplers.len() as u32);
    for t in &s.static_samplers {
        let [u, v, w] = t.address;
        let words = [
            t.filter,
            u,
            v,
            w,
            t.mip_lod_bias.to_bits(),
            t.max_anisotropy,
            t.comparison,
            t.border,
            t.min_lod.to_bits(),
            t.max_lod.to_bits(),
        ];
        for v in words {
            word(&mut out, v);
        }
    }
    for slots in [&s.root_cbvs, &s.root_srvs, &s.root_uavs] {
        word(&mut out, slots.len() as u32);
        out.extend(slots);
    }
    word(&mut out, s.root_indexed_views.len() as u32);
    for view in &s.root_indexed_views {
        for value in [
            u32::from(view.table_slot),
            u32::from(view.constant_slot),
            view.constant_dword,
            view.byte_offset,
            u32::from(view.shift),
        ] {
            word(&mut out, value);
        }
    }
    let q = &s.ray_queries;
    if ray_queries_len(q) > 0 {
        word(&mut out, q.tlas_srvs.len() as u32);
        for &(tlas, table, dword) in &q.tlas_srvs {
            word(&mut out, u32::from(tlas));
            word(&mut out, u32::from(table));
            word(&mut out, dword);
        }
        word(
            &mut out,
            u32::from(q.found[0]) | u32::from(q.found[1]) << 16,
        );
        word(
            &mut out,
            u32::from(q.lifted[0]) | u32::from(q.lifted[1]) << 16,
        );
        let why = q.why.as_deref().unwrap_or("");
        word(&mut out, why.len() as u32);
        out.extend(why.as_bytes());
    }
    out
}

fn decode(bytes: &[u8]) -> Option<HostShader> {
    struct Reader<'a>(&'a [u8]);
    impl<'a> Reader<'a> {
        fn take(&mut self, n: usize) -> Option<&'a [u8]> {
            let (head, rest) = self.0.split_at_checked(n)?;
            self.0 = rest;
            Some(head)
        }
        fn word(&mut self) -> Option<u32> {
            Some(u32::from_le_bytes(self.take(4)?.try_into().ok()?))
        }
        // Reject impossible record counts before allocation or iteration.
        // Division avoids overflow even when a corrupt count is u32::MAX.
        fn count(&mut self, stride: usize) -> Option<usize> {
            let n = self.word()? as usize;
            (n <= self.0.len() / stride).then_some(n)
        }
        fn list(&mut self) -> Option<Vec<u8>> {
            let n = self.word()? as usize;
            Some(self.take(n)?.to_vec())
        }
    }
    let mut r = Reader(bytes);
    if r.take(4)? != MAGIC {
        return None;
    }
    let stage = *STAGES.get(r.word()? as usize)?;
    let dxil = r.list()?;
    let n = r.count(16)?;
    let mut user_data = Vec::with_capacity(n.min(256));
    for _ in 0..n {
        user_data.push(UserData {
            index: r.word()?,
            slot: u8::try_from(r.word()?).ok()?,
            root: root_type(r.word()?),
            dword: r.word()?,
        });
    }
    let n = r.count(16)?;
    let mut samplers = Vec::with_capacity(n.min(256));
    for _ in 0..n {
        samplers.push([r.word()?, r.word()?, r.word()?, r.word()?]);
    }
    let n = r.count(40)?;
    let mut static_samplers = Vec::with_capacity(n.min(256));
    for _ in 0..n {
        static_samplers.push(StaticSampler {
            filter: r.word()?,
            address: [r.word()?, r.word()?, r.word()?],
            mip_lod_bias: f32::from_bits(r.word()?),
            max_anisotropy: r.word()?,
            comparison: r.word()?,
            border: r.word()?,
            min_lod: f32::from_bits(r.word()?),
            max_lod: f32::from_bits(r.word()?),
        });
    }
    let root_cbvs = r.list()?;
    let root_srvs = r.list()?;
    let root_uavs = r.list()?;
    let n = r.count(20)?;
    let mut root_indexed_views = Vec::with_capacity(n.min(256));
    for _ in 0..n {
        root_indexed_views.push(RootIndexedView {
            table_slot: u8::try_from(r.word()?).ok()?,
            constant_slot: u8::try_from(r.word()?).ok()?,
            constant_dword: r.word()?,
            byte_offset: r.word()?,
            shift: u8::try_from(r.word()?).ok().filter(|&s| s < 32)?,
        });
    }
    let mut ray_queries = rebar_shader::emit::RayQueries::default();
    if !r.0.is_empty() {
        let n = r.count(12)?;
        for _ in 0..n {
            ray_queries.tlas_srvs.push((
                u8::try_from(r.word()?).ok()?,
                u8::try_from(r.word()?).ok()?,
                r.word()?,
            ));
        }
        let (found, lifted) = (r.word()?, r.word()?);
        ray_queries.found = [found as u16, (found >> 16) as u16];
        ray_queries.lifted = [lifted as u16, (lifted >> 16) as u16];
        let why = r.list()?;
        if !why.is_empty() {
            ray_queries.why = Some(String::from_utf8(why).ok()?);
        }
    }
    r.0.is_empty().then_some(HostShader {
        stage,
        dxil,
        user_data,
        samplers,
        static_samplers,
        root_cbvs,
        root_srvs,
        root_uavs,
        root_indexed_views,
        ray_queries,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn shader() -> HostShader {
        HostShader {
            ray_queries: Default::default(),
            stage: HwStage::Ps,
            dxil: b"DXBC and the rest".to_vec(),
            user_data: vec![UserData {
                index: 8,
                slot: 1,
                root: RootType::Table,
                dword: 0,
            }],
            samplers: vec![[0x400, 0xc0_0000, 0x18f0_0000, 0]],
            static_samplers: vec![StaticSampler::from_words([
                0x400,
                0xc0_0000,
                0x18f0_0000,
                0,
            ])],
            root_cbvs: vec![2],
            root_srvs: vec![0, 3],
            root_uavs: vec![1],
            root_indexed_views: vec![RootIndexedView {
                table_slot: 1,
                constant_slot: 2,
                constant_dword: 3,
                byte_offset: 32,
                shift: 5,
            }],
        }
    }

    #[test]
    fn a_program_with_ray_queries_comes_back_with_them_and_one_without_as_before() {
        let plain = shader();
        assert_eq!(encode(&plain).len(), encoded_len(&plain));
        let mut lifted = shader();
        lifted.ray_queries = rebar_shader::emit::RayQueries {
            tlas_srvs: vec![(rebar_shader::emit::SLOT_TLAS_BASE, 1, 16)],
            found: [3, 1],
            lifted: [2, 0],
            why: Some("bvh32: orphan inner/unpaired bvh32".to_owned()),
        };
        let bytes = encode(&lifted);
        assert_eq!(bytes.len(), encoded_len(&lifted));
        let back = decode(&bytes).expect("decoded");
        assert_eq!(back.ray_queries, lifted.ray_queries);
        assert_eq!(
            decode(&encode(&plain)).expect("decoded").ray_queries,
            Default::default()
        );
        assert!(
            decode(&bytes[..bytes.len() - 1]).is_none(),
            "a cut record is no entry"
        );
    }

    #[test]
    fn unset_and_empty_settings_do_not_reuse_a_cached_translation() {
        let dir = tempfile::tempdir().unwrap();
        let cache = Cache::open(dir.path()).unwrap();
        let runs = AtomicU64::new(0);
        let mut outputs = Vec::new();
        for setting in [Some(""), None, Some("skip-one"), None, Some("")] {
            let mut input = b"setting".to_vec();
            append_setting_value(&mut input, setting.map(std::ffi::OsStr::new));
            let build = blake3::hash(&input);
            let result = cached(&cache, build.as_bytes(), b"synthetic", |_| {
                runs.fetch_add(1, Ordering::Relaxed);
                let mut value = shader();
                value.dxil.push(match setting {
                    None => 0,
                    Some("") => 1,
                    _ => 2,
                });
                Ok(value)
            })
            .unwrap();
            outputs.push(*result.dxil.last().unwrap());
        }
        assert_eq!(outputs, [1, 0, 2, 0, 1]);
        assert_eq!(runs.load(Ordering::Relaxed), 3);
    }

    #[test]
    fn nv06_linked_pixel_mask_cache_identity() {
        let base = [7u8; 32];

        let linked = MeshLink::Pixel { masked: false };
        let linked_masked = MeshLink::Pixel { masked: true };
        let depth_only = MeshLink::Mesh(None);
        let paired_a = MeshLink::Mesh(Some(b"synthetic pixel A"));
        let paired_b = MeshLink::Mesh(Some(b"synthetic pixel B"));

        assert!(!variant_masked(None, false));
        assert!(variant_masked(None, true));
        assert!(!variant_masked(Some(&linked), false));
        assert!(variant_masked(Some(&linked_masked), false));
        assert!(!variant_masked(Some(&depth_only), false));

        let keys = [
            variant_key(base, None, false),
            variant_key(base, None, true),
            variant_key(base, Some(&linked), false),
            variant_key(base, Some(&linked_masked), false),
            variant_key(base, Some(&depth_only), false),
            variant_key(base, Some(&paired_a), false),
            variant_key(base, Some(&paired_b), false),
        ];

        let distinct: std::collections::HashSet<_> = keys.iter().collect();

        assert_eq!(distinct.len(), keys.len());
        assert_eq!(keys[0], base);

        // Existing linked-pixel cache keys remain unchanged.
        let mut hash = blake3::Hasher::new();
        hash.update(&base);
        hash.update(b"linked pixel");
        assert_eq!(keys[2], *hash.finalize().as_bytes());

        // The linked and masked modes compose into a distinct key.
        let mut hash = blake3::Hasher::new();
        hash.update(&keys[2]);
        hash.update(b"pixel-mask");
        assert_eq!(keys[3], *hash.finalize().as_bytes());

        assert_eq!(keys[3], variant_key(base, Some(&linked_masked), true));
    }

    #[test]
    fn translations_come_back_from_the_cache() {
        let dir = tempfile::tempdir().unwrap();
        let cache = Cache::open(dir.path()).unwrap();
        let build = [7u8; 32];
        let container = b"a console container".as_slice();
        let runs = AtomicU64::new(0);
        let translate = |_: &[u8]| {
            runs.fetch_add(1, Ordering::Relaxed);
            Ok(shader())
        };
        assert_eq!(cached(&cache, &build, container, translate), Ok(shader()));
        assert_eq!(cached(&cache, &build, container, translate), Ok(shader()));
        assert_eq!(runs.load(Ordering::Relaxed), 1, "the second came from disk");

        // Another build translates again.
        assert_eq!(cached(&cache, &[8; 32], container, translate), Ok(shader()));
        assert_eq!(runs.load(Ordering::Relaxed), 2);

        // A damaged entry is a miss, translated and stored again.
        for e in walk(dir.path()) {
            std::fs::write(e, b"VSH1 broken").unwrap();
        }
        assert_eq!(cached(&cache, &build, container, translate), Ok(shader()));
        assert_eq!(runs.load(Ordering::Relaxed), 3);
        assert_eq!(cached(&cache, &build, container, translate), Ok(shader()));
        assert_eq!(runs.load(Ordering::Relaxed), 3);

        // Failures are not stored.
        let fail = |_: &[u8]| Err::<HostShader, _>("unsupported".to_owned());
        assert!(cached(&cache, &build, b"other", fail).is_err());
    }

    /// No more than the limit translate at once, and every one gets a turn.
    #[test]
    fn turns_hold_the_limit() {
        use std::sync::atomic::AtomicU32;
        let turns = &Turns::new(3);
        let (now, most) = (&AtomicU32::new(0), &AtomicU32::new(0));
        std::thread::scope(|s| {
            for _ in 0..12 {
                s.spawn(move || {
                    for _ in 0..20 {
                        let _turn = turns.take();
                        most.fetch_max(now.fetch_add(1, Ordering::SeqCst) + 1, Ordering::SeqCst);
                        std::thread::yield_now();
                        now.fetch_sub(1, Ordering::SeqCst);
                    }
                });
            }
        });
        assert!((1..=3).contains(&most.load(Ordering::SeqCst)));
        assert_eq!(*turns.busy.lock().unwrap(), 0);
        assert_eq!(Turns::new(0).limit, 1);
    }

    #[test]
    fn unreplaceable_cache_entry_still_yields_the_translation() {
        let dir = tempfile::tempdir().unwrap();
        let cache = Cache::open(dir.path()).unwrap();
        let build = [7; 32];
        let container = b"synthetic shader";
        assert_eq!(
            cached(&cache, &build, container, |_| Ok(shader())),
            Ok(shader())
        );
        // Entries are in folders below the root; the root also holds the
        // cache's own marker (`TOUCHED_SINCE`, for pruning).
        let entries = || {
            walk(dir.path())
                .into_iter()
                .filter(|p| p.parent() != Some(dir.path()))
                .collect::<Vec<_>>()
        };
        let path = entries().pop().expect("published cache entry");
        std::fs::remove_file(&path).unwrap();
        std::fs::create_dir(&path).unwrap();
        let runs = AtomicU64::new(0);
        assert_eq!(
            cached(&cache, &build, container, |_| {
                runs.fetch_add(1, Ordering::Relaxed);
                Ok(shader())
            }),
            Ok(shader())
        );
        assert_eq!(runs.load(Ordering::Relaxed), 1);
        assert!(path.is_dir());
        assert!(entries().is_empty());
    }

    fn walk(dir: &std::path::Path) -> Vec<PathBuf> {
        let mut files = Vec::new();
        for e in std::fs::read_dir(dir).unwrap().flatten() {
            if e.path().is_dir() {
                files.extend(walk(&e.path()));
            } else {
                files.push(e.path());
            }
        }
        files
    }

    #[test]
    fn encoded_size_matches_large_and_empty_records() {
        let mut large = shader();
        large.dxil = vec![0x5a; 1 << 20];
        large.user_data = (0..513).map(|_| shader().user_data.remove(0)).collect();
        large.samplers = vec![[1, 2, 3, 4]; 257];
        large.root_indexed_views = (0..513)
            .map(|_| shader().root_indexed_views.remove(0))
            .collect();
        let encoded = encode(&large);
        assert_eq!(encoded.len(), encoded_len(&large));
        assert_eq!(decode(&encoded), Some(large));

        let mut empty = shader();
        empty.dxil.clear();
        empty.user_data.clear();
        empty.samplers.clear();
        empty.static_samplers.clear();
        empty.root_cbvs.clear();
        empty.root_srvs.clear();
        empty.root_uavs.clear();
        empty.root_indexed_views.clear();
        assert_eq!(encoded_len(&empty), 40);
        assert_eq!(decode(&encode(&empty)), Some(empty));
    }

    #[test]
    fn impossible_record_counts_and_all_truncated_prefixes_are_rejected() {
        let s = shader();
        let bytes = encode(&s);
        let user = 12 + s.dxil.len();
        let samplers = user + 4 + 16 * s.user_data.len();
        let static_samplers = samplers + 4 + 16 * s.samplers.len();
        let indexed = static_samplers
            + 4
            + 40 * s.static_samplers.len()
            + 12
            + s.root_cbvs.len()
            + s.root_srvs.len()
            + s.root_uavs.len();
        for offset in [user, samplers, static_samplers, indexed] {
            let mut corrupt = bytes.clone();
            corrupt[offset..offset + 4].copy_from_slice(&u32::MAX.to_le_bytes());
            assert_eq!(decode(&corrupt), None, "count at {offset}");
        }
        for end in 0..bytes.len() {
            assert_eq!(decode(&bytes[..end]), None, "truncation at {end}");
        }
        assert_eq!(decode(&bytes), Some(s));
    }

    #[test]
    fn entries_round_trip_and_reject_damage() {
        let bytes = encode(&shader());
        assert_eq!(decode(&bytes), Some(shader()));
        assert_eq!(decode(&bytes[..bytes.len() - 1]), None);
        assert_eq!(decode(&[bytes.as_slice(), &[0]].concat()), None);
        assert_eq!(decode(b"VSH0"), None);
    }

    #[test]
    fn view_start_remainder_changes_the_shader_cache_key() {
        const ME: &str = "view_start_remainder_changes_the_shader_cache_key";
        const SWITCH: &str = "REBAR_VIEW_START_REMAINDER";
        const KEY_CHILD: &str = "REBAR_CACHE_KEY_CHILD";
        if std::env::var_os(KEY_CHILD).is_some() {
            println!("\ncache-key-of-child={}", blake3::Hash::from_bytes(build()));
            return;
        }
        let default = key_with(ME, &[SWITCH], &[]);
        let disabled = key_with(ME, &[SWITCH], &[(SWITCH, "0")]);
        assert_ne!(default, disabled);
    }

    /// Toggling `REBAR_BVH_NO_HIT` or `REBAR_BVH_BUILDER` separates the
    /// shader cache key so no-hit translations never collide with full BVH
    /// traversal translations.
    #[test]
    fn bvh_no_hit_changes_the_shader_cache_key() {
        const CHILD: &str = "REBAR_CACHE_BVH_NO_HIT_KEY_CHILD";
        if std::env::var_os(CHILD).is_some() {
            println!("\nbvh-cache-key={}", blake3::Hash::from_bytes(build()));
            return;
        }
        let key = |no_hit: Option<&str>, builder: Option<&str>| {
            let mut cmd = std::process::Command::new(std::env::current_exe().unwrap());
            cmd.args([
                "bvh_no_hit_changes_the_shader_cache_key",
                "--nocapture",
                "--test-threads=1",
            ])
            .env(CHILD, "1")
            .env_remove("REBAR_BVH_NO_HIT")
            .env_remove("REBAR_BVH_BUILDER");
            if let Some(v) = no_hit {
                cmd.env("REBAR_BVH_NO_HIT", v);
            }
            if let Some(v) = builder {
                cmd.env("REBAR_BVH_BUILDER", v);
            }
            let output = cmd.output().unwrap();
            assert!(output.status.success(), "{output:?}");
            String::from_utf8(output.stdout)
                .unwrap()
                .lines()
                .find_map(|line| line.split_once("bvh-cache-key=").map(|(_, k)| k.to_owned()))
                .expect("child printed its cache key")
        };
        let default_key = key(None, None);
        let disabled = key(Some("0"), None);
        let builder_on = key(None, Some("1"));
        let builder_overrides_no_hit = key(Some("1"), Some("1"));
        let opt_in_on = key(Some("1"), None);
        let opt_in_builder_off = key(Some("1"), Some("0"));
        assert_eq!(
            default_key, disabled,
            "default is off and matches REBAR_BVH_NO_HIT=0"
        );
        assert_ne!(
            default_key, builder_on,
            "REBAR_BVH_BUILDER=1 answers instance and procedural nodes as hardware -1"
        );
        assert_eq!(
            builder_on, builder_overrides_no_hit,
            "REBAR_BVH_BUILDER=1 disables REBAR_BVH_NO_HIT=1"
        );
        assert_eq!(
            opt_in_on, opt_in_builder_off,
            "opt-in no-hit shares one key"
        );
        assert_ne!(
            default_key, opt_in_on,
            "REBAR_BVH_NO_HIT=1 must use a distinct key"
        );
    }

    /// Every switch the translator reads (`rebar_shader::emit::SWITCHES`,
    /// gathered from its sources at build time) is in the key by name
    /// ([`KEYED`]), in it another way, or changes no translation. A new one
    /// that is none of these fails here instead of being served translations
    /// made without it.
    #[test]
    fn every_switch_of_the_translator_is_in_the_key() {
        // `loop_limit`, `group_sync`, `early_depth`, `shader_opt`, `bvh_no_hit` (which reads
        // `REBAR_BVH_BUILDER` too), and `host_settings` (`host_rdna`).
        const ELSEWHERE: &[&str] = &[
            "REBAR_SHADER_LOOP_LIMIT",
            "REBAR_GROUP_SYNC",
            "REBAR_EARLY_DEPTH",
            "REBAR_SHADER_OPT",
            "REBAR_BVH_NO_HIT",
            "REBAR_BVH_BUILDER",
            "REBAR_RDNA_FLOAT",
            // #404: keyed only when on, beside REBAR_BVH_NO_HIT.
            "REBAR_PORT_CBV",
            // Keyed only when set, as above (program_loop_limit: the named programs' own key).
            "REBAR_SHADER_LOOP_LIMIT_OF",
            // #2156: keyed only when set, beside the fixed part (`particle_knee`).
            "REBAR_PARTICLE_KNEE",
            // Hardware ray tracing: keyed only when on, as REBAR_PORT_CBV.
            "REBAR_HW_RT",
            // Keyed only when 0 and hardware ray tracing is on (no loop lifted).
            "REBAR_HW_RT_LIFT",
        ];
        // What it says or writes out beside a translation, the host it is told
        // of (`host_settings` holds what it learns of it), where its tools are,
        // and its tests'.
        const NOT_TRANSLATION: &[&str] = &[
            "REBAR_WAVE_WHY",
            "REBAR_HW_RT_WHY",
            "REBAR_KNOWN_SHADERS",
            "REBAR_FOLD_DUMP",
            "REBAR_DESC_WHY",
            "REBAR_EMIT_DUMP",
            "REBAR_SHADER_CENSUS",
            "REBAR_ADAPTER",
            "REBAR_WARP",
            "REBAR_D3D12_DEBUG",
            "REBAR_DXIL",
            "REBAR_PC_DXC",
            "REBAR_CONSOLE_DXC",
            "REBAR_DIFF_ONLY",
            "REBAR_PROBE",
            "REBAR_REF_VS",
            "REBAR_REF_PS",
            "REBAR_SHADER_SOURCE_HASH",
            "REBAR_SHADER_SWITCHES",
            "REBAR_REQUIRE_HW_GPU",
            // (the lane-exact model's tests: where the console programs are)
            "REBAR_EXACT64_SHADERS",
            // Local title compute path for an ignored HW RT test, not a translation key.
            "REBAR_HWRT_SHADER",
        ];
        let read: Vec<&str> = rebar_shader::emit::SWITCHES
            .split(',')
            .filter(|s| !s.is_empty())
            .collect();
        assert!(
            read.contains(&"REBAR_WAVE_WIDE"),
            "the translator's switches are listed: {read:?}"
        );
        let unkeyed: Vec<&str> = read
            .iter()
            .copied()
            .filter(|s| {
                !KEYED.contains(s) && !ELSEWHERE.contains(s) && !NOT_TRANSLATION.contains(s)
            })
            .collect();
        assert!(
            unkeyed.is_empty(),
            "switches the translator reads that the shader cache's key leaves out: {unkeyed:?}"
        );
        // And no name above is one the translator no longer reads.
        for name in KEYED.iter().chain(ELSEWHERE).chain(NOT_TRANSLATION) {
            assert!(
                read.contains(name),
                "{name} is not read by the translator any more"
            );
        }
    }

    /// The key of a run with `vars` set (and the other names of `clear`
    /// unset), from a process of its own: the key is made once a process.
    fn key_with(test: &str, clear: &[&str], vars: &[(&str, &str)]) -> String {
        let mut cmd = std::process::Command::new(std::env::current_exe().unwrap());
        cmd.args([test, "--nocapture", "--test-threads=1"])
            .env(KEY_CHILD, "1");
        for name in clear {
            cmd.env_remove(name);
        }
        for (name, value) in vars {
            cmd.env(name, value);
        }
        let output = cmd.output().unwrap();
        assert!(output.status.success(), "{output:?}");
        String::from_utf8(output.stdout)
            .unwrap()
            .lines()
            .find_map(|line| {
                line.split_once("cache-key-of-child=")
                    .map(|(_, k)| k.to_owned())
            })
            .expect("child printed its cache key")
    }

    const KEY_CHILD: &str = "REBAR_CACHE_KEY_CHILD";

    /// `rebar play` sets `REBAR_BVH_MISS=1` in every run, and the menu's
    /// RAY TRACING sets `REBAR_BVH_BUILDER=1` beside it, which turns the
    /// misses off in the translator. The two runs had one key: each was
    /// served the other's translations.
    #[test]
    fn the_builder_beside_bvh_miss_changes_the_shader_cache_key() {
        const ME: &str = "the_builder_beside_bvh_miss_changes_the_shader_cache_key";
        if std::env::var_os(KEY_CHILD).is_some() {
            println!("\ncache-key-of-child={}", blake3::Hash::from_bytes(build()));
            return;
        }
        let clear = ["REBAR_BVH_MISS", "REBAR_BVH_BUILDER", "REBAR_BVH_NO_HIT"];
        let miss = key_with(ME, &clear, &[("REBAR_BVH_MISS", "1")]);
        let miss_and_builder = key_with(
            ME,
            &clear,
            &[("REBAR_BVH_MISS", "1"), ("REBAR_BVH_BUILDER", "1")],
        );
        let miss_builder_off = key_with(
            ME,
            &clear,
            &[("REBAR_BVH_MISS", "1"), ("REBAR_BVH_BUILDER", "0")],
        );
        let neither = key_with(ME, &clear, &[]);
        let builder_alone = key_with(ME, &clear, &[("REBAR_BVH_BUILDER", "1")]);
        assert_ne!(
            miss, miss_and_builder,
            "rays that miss every node and rays that walk are two translations"
        );
        assert_eq!(
            miss, miss_builder_off,
            "a builder that is off changes nothing"
        );
        assert_ne!(miss, neither);
        assert_ne!(
            neither, builder_alone,
            "REBAR_BVH_BUILDER=1 answers instance and procedural nodes as hardware -1 (REBAR_USER_NODE=miss forces a miss)"
        );
    }
}
