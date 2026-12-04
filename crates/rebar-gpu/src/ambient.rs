//! A stand-in for the indirect light the title traces rays for.
//!
//! With the ray-tracing structure builder off (`crate::pipeline::builder_runs`)
//! the title's rays find nothing. Its program that resolves the diffuse light
//! of its screen probes (`CS_ScreenProbes_TemporalResolve_*`) then leaves the
//! sky's light outdoors, nothing indoors (walls are black where no lamp or
//! sun reaches) and, in blocks of the picture's tiles, what the probes'
//! memory held. Right after that program the light is raised to an estimate
//! and bounded by a multiple of it.
//!
//! That a stand-in can be put there, and in which of the program's images,
//! is beloooo's find (Rebar-Belobug-AMD, 06031237, 4f45ab88, cd9f78ce,
//! GPL-3.0-or-later), which puts a constant there, shaded in creases from the
//! scene's depth. The estimate here is worked out from the frame instead, so
//! it follows the hour, the room and its lamps by itself: the light the
//! visible surfaces send out (the title keeps it for its own screen traces:
//! `CS_CacheScreenSpaceRadiance`, the frame before) is averaged in 64x36
//! cells, and every point gets the mean of the cells weighted by the share of
//! its surroundings they cover, as a directional value (first-order harmonics
//! at 160x90 points, taken between them by depth).
//!
//! What it assumes: what is not on screen sends out what is (with a slow
//! mean of the last seconds, so that turning into a dark corner is not black
//! at once). No occlusion but the creases'.
//!
//! With the builder running the title's rays find something and its traced
//! diffuse light is its own; but while the structures its rays walk are
//! partly wrong, that light flickers and goes black indoors (walls and
//! ceilings under lit lamps). `REBAR_AMBIENT_RT=<least>,<most>` (off by
//! default, [`rt_band`]) keeps the diffuse stand-in on with rays too, and
//! keeps what the resolve left between `least` and `most` times the
//! estimate (`REBAR_AMBIENT`'s share: without one, or with a constant,
//! the band does nothing); reflections and the air stay the title's then,
//! and `REBAR_PROBE_NEUTRAL` does not replace the traced light.
//! From avatarmanz/Rebar-7900XTX 77137b9 and 126acb3 (GPL-3.0-or-later),
//! which ships it at 0.7,1.5.
//!
//! `REBAR_AMBIENT`:
//! - unset or `0`/`off`: the title's own output.
//! - a number: that share of the estimate (1: all of it).
//! - `constant:<level>`: the constant, as beloooo's fork has it.
//!
//! `REBAR_PROBE_NEUTRAL=<level>` replaces diffuse screen-probe light with
//! neutral irradiance (positive finite, capped at 2; unset/0: unchanged).
//! This opt-in workaround removes stale flashing colour and valid indirect
//! colour alike. It follows only direct, nonempty diffuse resolves, requires
//! the existing stand-in to be enabled, and does not read depth or UI pixels.
//!
//! `REBAR_AMBIENT_SHADE=<strength>,<radius in metres>` sets the creases.
//! `REBAR_AMBIENT_ONCE=1`: one bounce of the title's own light, without the
//! stand-in's light coming back to it ([`once`]).
//!
//! The air of a room is lit by the same probes: without rays they hold the
//! sky's light indoors too, a brown veil at sunset. `REBAR_AMBIENT_AIR`
//! bounds what the air scatters by a multiple of the light around.
//!
//! Reflections are traced too, at half the picture's size: rays the
//! title's screen-space march resolves (`CS_ResolveScreenSpace`) take the
//! light seen on screen; the others go to the structures, find nothing, and
//! `CS_RayMiss` gives each the sky's light from the sky's cube maps (in a
//! cutscene frame, capture haze2: 10 to 30 against 0.01 to 0.1 for the room
//! the eyes and floors are in, and blue). `REBAR_AMBIENT_SPECULAR` puts in,
//! right after that program, the same estimate taken along the reflected
//! direction ([`Role::Miss`]); the screen-space resolve that comes next
//! still writes what it found over it. Unset stays off (do not default it on).
//!
//! `REBAR_AMBIENT_FLOOR=<share>[,<least>]` (off until set) keeps a close view
//! from falling under `share` of the light the room was seen to send. How far
//! the view is comes from the resolve pass's scene depth, not from the keep
//! pass's light image.
//!
//! The miss program reads the frame's depth-stencil by default
//! (`REBAR_AMBIENT_MISS_DEPTH=usual` uses the program's own depth slot).
//! The diffuse pass keeps that depth, up to 3840×2160, and the specular
//! stand-in reads it unless `REBAR_AMBIENT_SPECULAR_KEPT_DEPTH=0`.

use std::sync::atomic::{AtomicBool, AtomicU64, Ordering as AtomicOrdering};

use std::sync::{Mutex, OnceLock};

use windows::Win32::Graphics::Direct3D12::*;
use windows::core::s;

use crate::host::{HostList, host};

/// A program's name in the title's shader container, kept as its length and
/// FNV-1a hash only: no names of the title are in this repository. Used by
/// [`crate::title`] when a profile names shaders by name.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Name {
    pub len: usize,
    pub fnv: u64,
}

/// FNV-1a, 64 bits.
pub(crate) const fn fnv1a(bytes: &[u8]) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325_u64;
    let mut i = 0;
    while i < bytes.len() {
        h = (h ^ bytes[i] as u64).wrapping_mul(0x0100_0000_01b3);
        i += 1;
    }
    h
}

/// The places in `container` where `name` starts (at `CS_` prefixes).
pub(crate) fn starts(container: &[u8], name: Name) -> impl Iterator<Item = usize> + '_ {
    struct At<'a> {
        container: &'a [u8],
        name: Name,
        at: usize,
    }
    impl Iterator for At<'_> {
        type Item = usize;
        fn next(&mut self) -> Option<usize> {
            while self.at + self.name.len <= self.container.len() {
                if self.container[self.at..].starts_with(b"CS_")
                    && self
                        .container
                        .get(self.at..self.at + self.name.len)
                        .is_some_and(|w| fnv1a(w) == self.name.fnv)
                {
                    let i = self.at;
                    self.at += 1;
                    return Some(i);
                }
                self.at += 1;
            }
            None
        }
    }
    At {
        container,
        name,
        at: 0,
    }
}

/// Whether `container` holds `name` anywhere.
pub(crate) fn holds(container: &[u8], name: Name) -> bool {
    starts(container, name).next().is_some()
}

/// Programs of the title the stand-in follows.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Role {
    /// Resolves the diffuse light.
    Resolve,
    /// Keeps the light visible surfaces send out.
    Radiance,
    /// Adds the lamps' light to what the air scatters (the last program
    /// that writes that volume before it is summed up along the view).
    Air,
    /// Filters the light transparent surfaces and particles get, a volume
    /// before the eye (`CS_SpatialFilterAlpha`, the last program that writes
    /// it; `REBAR_AMBIENT_ALPHA`).
    Alpha,
    /// Gives the reflection rays that found nothing the sky's light
    /// (`CS_RayMiss`, not `CS_RayMiss_Volumetrics` nor the screen probes').
    Miss,
}

/// The names the stand-in follows, from the title profile's `ambient.*`
/// roles (`resolve`, `radiance`, `air`, `miss`); a role the profile does not
/// name is followed by nothing.
struct Names {
    resolve: Option<Name>,
    radiance: Option<Name>,
    air: Option<Name>,
    /// Followed by the eight hex digits of a variant's hash and `_`.
    miss: Option<Name>,
}

fn title_names() -> &'static Names {
    static NAMES: OnceLock<Names> = OnceLock::new();
    NAMES.get_or_init(|| {
        let names = Names {
            resolve: crate::title::name("ambient.resolve"),
            radiance: crate::title::name("ambient.radiance"),
            air: crate::title::name("ambient.air"),
            miss: crate::title::name("ambient.miss"),
        };
        if names.resolve.is_none()
            && names.radiance.is_none()
            && names.air.is_none()
            && names.miss.is_none()
        {
            if shape_on() {
                tracing::info!(
                    profile = rebar_profile::get().is_some(),
                    "the stand-in for indirect light: the title profile names none of its programs; they are looked for by the places their tables bind (AMBIENT_SHAPE=1; the reflections' stand-in stays off)"
                );
            } else {
                crate::title::without("the stand-in for indirect light and reflections");
            }
        }
        names
    })
}

/// The program's part in this, by its name in the container; without the
/// profile's names, by the places its tables bind ([`shape_role`]).
pub(crate) fn role(container: &[u8]) -> Option<Role> {
    let role = find_role(container);
    if role.is_some() {
        FOUND_ANY.store(true, AtomicOrdering::Relaxed);
    } else {
        none_found();
    }
    role
}

static FOUND_ANY: AtomicBool = AtomicBool::new(false);

fn none_found() {
    static SAID: AtomicBool = AtomicBool::new(false);
    if FOUND_ANY.load(AtomicOrdering::Relaxed)
        || SAID.load(AtomicOrdering::Relaxed)
        || crate::frame::current() < 1800
    {
        return;
    }
    if (set() != Set::Off || specular().is_some()) && !SAID.swap(true, AtomicOrdering::Relaxed) {
        tracing::warn!(
            profile = rebar_profile::get().is_some(),
            by_shape = shape_on(),
            "the indirect light's stand-in is asked for but no program of the title has been found for it (by the profile's names or the places its tables bind): it does nothing"
        );
    }
}

fn find_role(container: &[u8]) -> Option<Role> {
    let names = title_names();
    let named = names.resolve.is_some()
        || names.radiance.is_some()
        || names.air.is_some()
        || names.miss.is_some();
    if named {
        let role = role_in(container, names);
        if shape_on() {
            compare_shape(container, role);
        }
        return role;
    }
    if !shape_on() {
        return legacy_role(container);
    }
    let role = shape_role(container)?;
    let mut found = BY_SHAPE.lock().unwrap_or_else(|e| e.into_inner());
    let at = shape_index(role)?;
    let key = *blake3::hash(container).as_bytes();
    if !found[at].contains(&key) {
        found[at].push(key);
        let n = found[at].len();
        if n <= 4 || n.is_power_of_two() {
            tracing::info!(
                ?role,
                programs = n,
                followed = n == 1 || !weak(role),
                "indirect light's stand-in: a program found by the places its tables bind (no title profile names them)"
            );
        }
    }
    Some(role)
}

/// Whether the stand-in follows `role` now: always by the profile's names; by
/// binding shape, the resolve always (its hook checks a 32-bit 2D image and a
/// depth of its size before it records), the radiance and the air only while
/// one program alone has their shape (one bound place each: with two, either
/// could be another of the title's passes, and the estimate would be made of
/// the wrong light).
pub(crate) fn follows(role: Role) -> bool {
    let names = title_names();
    if names.resolve.is_some()
        || names.radiance.is_some()
        || names.air.is_some()
        || names.miss.is_some()
    {
        return true;
    }
    !weak(role)
        || BY_SHAPE
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(shape_index(role).unwrap_or(0))
            .is_some_and(|v| v.len() <= 1)
}

fn weak(role: Role) -> bool {
    matches!(role, Role::Radiance | Role::Air)
}

static BY_SHAPE: Mutex<[Vec<[u8; 32]>; 4]> =
    Mutex::new([Vec::new(), Vec::new(), Vec::new(), Vec::new()]);

fn shape_index(role: Role) -> Option<usize> {
    match role {
        Role::Resolve => Some(0),
        Role::Radiance => Some(1),
        Role::Air => Some(2),
        Role::Miss => Some(3),
        Role::Alpha => None,
    }
}

fn shape_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| crate::switch::on_if_one("AMBIENT_SHAPE"))
}

fn shape_role(container: &[u8]) -> Option<Role> {
    use rebar_shader::{Container, FourCC};
    let c = Container::parse(container).ok()?;
    let programs = rebar_shader::native_programs(c.part(FourCC::DXIL)?.data).ok()?;
    let [p] = programs.as_slice() else {
        return None;
    };
    shape_of(p)
}

fn shape_of(p: &rebar_shader::NativeProgram) -> Option<Role> {
    use rebar_shader::{HwStage, ResourceType, RootType};
    if p.stage != HwStage::Cs {
        return None;
    }
    let has = |kind: ResourceType, (slot, offset): (u8, u32)| {
        p.used.iter().any(|u| {
            u.kind == kind
                && u.root == RootType::Table
                && (u.slot, u.table_offset_dwords) == (slot, offset)
        })
    };
    let (light, depth) = (has(ResourceType::Uav, LIGHT), has(ResourceType::Srv, DEPTH));
    let (radiance, air) = (
        has(ResourceType::Uav, RADIANCE),
        has(ResourceType::Uav, AIR),
    );
    if light && depth {
        Some(Role::Resolve)
    } else if radiance && !air && !light {
        Some(Role::Radiance)
    } else if air && !radiance && !light {
        Some(Role::Air)
    } else {
        None
    }
}

fn compare_shape(container: &[u8], named: Option<Role>) {
    static SAID: AtomicU64 = AtomicU64::new(0);
    if SAID.load(AtomicOrdering::Relaxed) >= 48 {
        return;
    }
    let shaped = shape_role(container);
    if named.is_none() && shaped.is_none() {
        return;
    }
    let n = SAID.fetch_add(1, AtomicOrdering::Relaxed);
    if n < 48 {
        tracing::info!(
            ?named,
            ?shaped,
            agree = named == shaped,
            "indirect light's stand-in: the profile's name and the places the program binds (a check of the rule used without a profile)"
        );
    }
}

fn role_in(container: &[u8], names: &Names) -> Option<Role> {
    let holds_name = |name: Option<Name>| name.is_some_and(|name| holds(container, name));
    if holds_name(names.resolve) {
        Some(Role::Resolve)
    } else if holds_name(names.radiance) {
        Some(Role::Radiance)
    } else if holds_name(names.air) {
        Some(Role::Air)
    } else if alpha() > 0.0 && legacy_alpha(container) {
        Some(Role::Alpha)
    } else if names.miss.is_some_and(|name| profile_miss(container, name)) {
        Some(Role::Miss)
    } else {
        None
    }
}

fn profile_miss(container: &[u8], name: Name) -> bool {
    starts(container, name).any(|at| {
        container
            .get(at + name.len..at + name.len + 9)
            .is_some_and(|w| w[..8].iter().all(u8::is_ascii_hexdigit) && w[8] == b'_')
    })
}

/// Built-in names when the profile names none and `AMBIENT_SHAPE` is off.
fn legacy_role(container: &[u8]) -> Option<Role> {
    let has = |name: &[u8]| container.windows(name.len()).any(|w| w == name);
    if has(b"CS_ScreenProbes_TemporalResolve") {
        Some(Role::Resolve)
    } else if has(b"CS_CacheScreenSpaceRadiance") {
        Some(Role::Radiance)
    } else if has(b"CS_AccumulateLocalLightInscatteringVolume") {
        Some(Role::Air)
    } else if alpha() > 0.0 && legacy_alpha(container) {
        Some(Role::Alpha)
    } else if legacy_miss(container) {
        Some(Role::Miss)
    } else {
        None
    }
}

fn legacy_alpha(container: &[u8]) -> bool {
    container
        .windows(b"CS_SpatialFilterAlpha".len())
        .any(|w| w == b"CS_SpatialFilterAlpha")
}

/// `CS_RayMiss_` and the eight hex digits of a variant's hash.
fn legacy_miss(container: &[u8]) -> bool {
    const NAME: &[u8] = b"CS_RayMiss_";
    container.windows(NAME.len() + 9).any(|w| {
        w.starts_with(NAME)
            && w[NAME.len()..NAME.len() + 8]
                .iter()
                .all(u8::is_ascii_hexdigit)
            && w[NAME.len() + 8] == b'_'
    })
}

/// Where the resolve writes the diffuse light (R9G9B9E5 as 32-bit integers)
/// and reads the scene's depth, and where the other writes the light of
/// visible surfaces: root parameter and place in its table, in dwords.
pub(crate) const LIGHT: (u8, u32) = (1, 176);
pub(crate) const DEPTH: (u8, u32) = (0, 464);
pub(crate) const RADIANCE: (u8, u32) = (1, 16);
/// Where the light the air scatters is.
pub(crate) const AIR: (u8, u32) = (1, 32);
/// Where `CS_SpatialFilterAlpha` writes the light of transparent surfaces and
/// particles (a volume of R11G11B10).
pub(crate) const ALPHA: (u8, u32) = (1, 24);
/// Where the miss program writes the reflected light (R11G11B10, half the
/// picture's size) and where it reads the depth it is given (a 32-bit depth
/// of the picture's size).
pub(crate) const MISS_LIGHT: (u8, u32) = (1, 104);
pub(crate) const MISS_DEPTH: (u8, u32) = (0, 1000);
/// The miss program's first root constant: which surfaces its rays are of.
pub(crate) const MISS_OPAQUE: u32 = 0;
pub(crate) const MISS_ALPHA: u32 = 1;

#[derive(Clone, Copy, PartialEq, Debug)]
enum Set {
    Off,
    Estimate(f32),
    Constant(f32),
}

fn parse(set: &str) -> Set {
    let set = set.trim();
    let number = |t: &str| {
        t.trim()
            .parse::<f32>()
            .ok()
            .filter(|v| v.is_finite() && *v > 0.0)
    };
    match set.strip_prefix("constant:") {
        Some(level) => number(level).map_or(Set::Off, Set::Constant),
        None => number(set).map_or(Set::Off, Set::Estimate),
    }
}

fn set() -> Set {
    static SET: OnceLock<Set> = OnceLock::new();
    *SET.get_or_init(|| parse(&std::env::var("REBAR_AMBIENT").unwrap_or_default()))
}

/// Whether the stand-in runs after the title's program of `role`: set, and
/// the title's rays find nothing; or, with them, the band asked for, the
/// estimate on and the program one of the diffuse light's ([`runs`]). With
/// no stand-in set the builder is not asked (asking it can make its
/// pipelines).
pub(crate) fn on(role: Role) -> bool {
    let set = set();
    if set == Set::Off && specular().is_none() {
        return false;
    }
    let builder = crate::pipeline::rays_found();
    runs(
        role,
        true,
        matches!(set, Set::Estimate(_)),
        builder,
        builder && band_now().is_some(),
    )
}

/// [`on`] from what it depends on: `any` stand-in set, the diffuse one an
/// `estimate`, the `builder` running, the `band` asked for. Frames where the
/// builder rests count as frames without rays, as for `REBAR_AMBIENT`.
fn runs(role: Role, any: bool, estimate: bool, builder: bool, band: bool) -> bool {
    if builder {
        band && estimate && matches!(role, Role::Resolve | Role::Radiance)
    } else {
        any
    }
}

/// With ray tracing (`REBAR_AMBIENT_RT=<least>,<most>`; unset: off, the
/// title's own light whenever the builder runs): the diffuse light the
/// title's resolve leaves is kept between `least` and `most` times the
/// estimate, its detail inside the band, its swings and black rooms not.
/// The estimate is `REBAR_AMBIENT`'s share (`rebar play` sets 0.8): with
/// it unset or a constant, the band does nothing, and says so once.
/// (77137b9's third field, a share of its own, is not taken.)
#[derive(Clone, Copy, PartialEq, Debug)]
struct Band {
    least: f32,
    most: f32,
}

/// What `REBAR_AMBIENT_RT` is when only `REBAR_AB` names it.
#[cfg(feature = "diagnostics")]
const BAND: Band = Band {
    least: 0.7,
    most: 1.5,
};

fn parse_band(set: &str) -> Option<Band> {
    let mut parts = set.split(',').map(|p| {
        p.trim()
            .parse::<f32>()
            .ok()
            .filter(|v| v.is_finite() && *v >= 0.0)
    });
    let least = parts.next().flatten()?;
    // The top is never under the floor; a missing top is four times, as without rays.
    let most = parts.next().flatten().unwrap_or(4.0).max(least).max(1e-3);
    Some(Band { least, most })
}

fn rt_band() -> Option<Band> {
    static SET: OnceLock<Option<Band>> = OnceLock::new();
    *SET.get_or_init(|| {
        let text = std::env::var("REBAR_AMBIENT_RT").ok()?;
        let Some(band) = parse_band(&text) else {
            tracing::warn!(set = %text, "REBAR_AMBIENT_RT is not <least>,<most>: no band");
            return None;
        };
        if !matches!(set(), Set::Estimate(_)) {
            tracing::warn!("REBAR_AMBIENT_RT needs REBAR_AMBIENT=<share> (the estimate): no band");
            return None;
        }
        if text.split(',').count() > 2 {
            tracing::warn!(set = %text, "REBAR_AMBIENT_RT: only <least>,<most> are taken");
        }
        tracing::info!(
            least = band.least,
            most = band.most,
            "the stand-in keeps the traced indirect light in a band (REBAR_AMBIENT_RT)"
        );
        Some(band)
    })
}

/// The band now: with `REBAR_AB` naming `REBAR_AMBIENT_RT` (diagnostics
/// builds), on and off while the title runs, at its value or 0.7,1.5.
fn band_now() -> Option<Band> {
    #[cfg(feature = "diagnostics")]
    if let Some(on) = crate::ab::pick("REBAR_AMBIENT_RT") {
        return on.then(|| rt_band().unwrap_or(BAND));
    }
    rt_band()
}

/// The multiples of the estimate the title's leftover light is kept
/// between ([`bounds_of`]).
/// `REBAR_AMBIENT_HOLD=<share>` (0 to 0.9; unset or 0: off): how much of a
/// point's light comes from the room's slow mean instead of what is on screen
/// now (0.2 without it), with the mean falling four times slower than it
/// rises. For rooms that go dark when their lamp leaves the view (#305).
fn hold() -> f32 {
    static HOLD: OnceLock<f32> = OnceLock::new();
    *HOLD.get_or_init(|| {
        let share = std::env::var("REBAR_AMBIENT_HOLD")
            .ok()
            .and_then(|v| v.trim().parse::<f32>().ok())
            .unwrap_or(0.0);
        let share = if share.is_finite() {
            share.clamp(0.0, 0.9)
        } else {
            0.0
        };
        if share > 0.0 {
            tracing::info!(
                share,
                "the stand-in holds the room's light (REBAR_AMBIENT_HOLD)"
            );
        }
        share
    })
}

fn bounds() -> (f32, f32) {
    match band_now() {
        Some(band) => bounds_of(Some(band), crate::pipeline::rays_found()),
        None => bounds_of(None, false),
    }
}

/// With rays and a band, the band's; else at least the estimate and at most
/// four times it.
fn bounds_of(band: Option<Band>, builder: bool) -> (f32, f32) {
    match band {
        Some(b) if builder => (b.least, b.most),
        _ => (1.0, 4.0),
    }
}

/// `REBAR_AMBIENT_SPECULAR=<share>[,<sky>]`: reflections whose rays found
/// nothing take `share` of the estimate along the reflected direction
/// instead of the sky's light; `sky` (0 to 1, 0 if not given) of them stays
/// the title's sky, made no brighter than the estimate. Unset or 0: the
/// title's sky.
#[derive(Clone, Copy, PartialEq, Debug)]
struct Specular {
    share: f32,
    sky: f32,
}

fn parse_specular(set: &str) -> Option<Specular> {
    let mut parts = set
        .split(',')
        .map(|t| t.trim().parse::<f32>().ok().filter(|v| v.is_finite()));
    let share = parts.next().flatten().filter(|v| *v > 0.0)?;
    let sky = parts.next().flatten().map_or(0.0, |v| v.clamp(0.0, 1.0));
    Some(Specular { share, sky })
}

fn specular() -> Option<Specular> {
    static SET: OnceLock<Option<Specular>> = OnceLock::new();
    *SET.get_or_init(|| {
        parse_specular(&std::env::var("REBAR_AMBIENT_SPECULAR").unwrap_or_default())
    })
}

/// Whether the reflections' stand-in reads the depth plane of the frame's
/// depth-stencil target where the frame's table has it, before the place the
/// miss program names (on unless `REBAR_AMBIENT_MISS_DEPTH=usual`).
///
/// In play the program's own place can hold a depth-stencil texture of the
/// picture's size that nothing in the frame wrote: all zeros, so every point
/// was "sky", the stand-in changed nothing, and floors, table tops and glass
/// reflected the sky's light as a white-blue grain. The depth-stencil target's
/// depth plane is in the same table and holds the picture's depth.
pub(crate) fn miss_frame_depth() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        !std::env::var("REBAR_AMBIENT_MISS_DEPTH").is_ok_and(|v| v.trim() == "usual")
    })
}

/// `REBAR_AMBIENT_ONCE=1`: the estimate is one bounce of the light the
/// title's own lighting put there, not of the stand-in's too.
///
/// The light the visible surfaces send out (the estimate's source) is that of
/// the frame before, which the stand-in had raised: its own light comes back
/// to it, reflected. With a share `level` of what surfaces send out, and
/// surfaces sending out a share `a` of the light they get (`e` their own),
/// the light settles at `level * e / (1 - level * a)` instead of
/// `level * (a * l + e)`: at 0.8 and walls that send out 0.6, 1.9 times
/// one bounce, more near pale surfaces and lamps (the overexposed rooms).
/// With this switch the raise notes, at the 25 places of each cell that the
/// next keep reads, which share of the light there is the title's own; the
/// keep counts each place's light by that share. Light that is the
/// surface's own (lamps) is counted down as well where the stand-in raised
/// it: shortcut, no albedo to tell the two apart.
fn once() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("REBAR_AMBIENT_ONCE").is_some_and(|v| v == "1"))
}

/// The most the air scatters, as a multiple of the light around
/// (`REBAR_AMBIENT_AIR=<multiple>`; unset or 0: what the title has).
fn air() -> f32 {
    static SET: OnceLock<f32> = OnceLock::new();
    *SET.get_or_init(|| {
        let set = std::env::var("REBAR_AMBIENT_AIR").unwrap_or_default();
        set.trim()
            .parse()
            .ok()
            .filter(|v: &f32| v.is_finite() && *v > 0.0)
            .unwrap_or(0.0)
    })
}

/// The most light transparent surfaces and particles get from their volume,
/// as a multiple of the light around (`REBAR_AMBIENT_ALPHA=<multiple>`;
/// unset: 1, on; 0: what the title has; [`Role::Alpha`]).
fn alpha() -> f32 {
    static SET: OnceLock<f32> = OnceLock::new();
    *SET.get_or_init(|| {
        let set = std::env::var("REBAR_AMBIENT_ALPHA").unwrap_or_else(|_| "1".into());
        alpha_from(&set)
    })
}

/// [`alpha`] from its setting: a finite multiple over 0, else 0 (off).
fn alpha_from(set: &str) -> f32 {
    set.trim()
        .parse()
        .ok()
        .filter(|v: &f32| v.is_finite() && *v > 0.0)
        .unwrap_or(0.0)
}

/// Opt-in chromatic probe-garbage scrub (`REBAR_AMBIENT_CHROMA_SCRUB=1`; off
/// by default): drops acid-green and electric-cyan spikes left by unbuilt or
/// stale screen probes on thin foliage edges while preserving neutral daylight,
/// blue sky, coastal/deep water tones, warm lighting, and natural foliage
/// bounce.
/// Which probe colours are taken as garbage (`AMBIENT_FILTER`): 0 none; 1 magenta
/// and deep blue; 2 neon green too. `REBAR_AMBIENT_CHROMA_SCRUB=1` also enables
/// the green/cyan scrub (same as filter `2` for those clauses).
fn garbage_filter() -> u32 {
    static SET: OnceLock<u32> = OnceLock::new();
    *SET.get_or_init(|| {
        let set = crate::switch::stem_var("AMBIENT_FILTER").unwrap_or_default();
        let kinds = set.trim().parse().ok().filter(|v: &u32| *v <= 2).unwrap_or(1);
        tracing::info!(kinds, "probe colours taken as garbage: 0 none, 1 magenta and deep blue, 2 neon green too (AMBIENT_FILTER)");
        kinds
    })
}

fn chroma_scrub() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        garbage_filter() >= 2
            || chroma_scrub_for(std::env::var_os("REBAR_AMBIENT_CHROMA_SCRUB").as_deref())
            || crate::switch::on_if_one("AMBIENT_CHROMA_SCRUB")
    })
}

fn chroma_scrub_for(env: Option<&std::ffi::OsStr>) -> bool {
    env.is_some_and(|v| v == "1")
}

/// Strength and radius of the creases' shade.
fn shade() -> [f32; 2] {
    static SET: OnceLock<[f32; 2]> = OnceLock::new();
    *SET.get_or_init(|| {
        let mut shade = [1.0, 0.6];
        let set = std::env::var("REBAR_AMBIENT_SHADE").unwrap_or_default();
        for (to, v) in shade.iter_mut().zip(set.split(',')) {
            if let Ok(v) = v.trim().parse() {
                *to = v;
            }
        }
        shade
    })
}

/// The room's floor for the estimate (`REBAR_AMBIENT_FLOOR=<share>`, e.g. 0.6; off by default):
/// in a close view (under three metres, fully from one metre) the indirect light is not let under
/// `share` of the light the room was seen to send out. The estimate is taken from the view: a wall
/// that fills it sends out what is already dark, and the estimate followed it down within a second
/// (a close view at a wall turned dark, grainy and blue, its figure black). The floor follows the
/// room's slow mean while the view is three metres or more deep, down as well as up (a dark room,
/// the night: a dark floor); closer, it keeps what it had until a view is open again, never under
/// the slow mean. How far the view is comes from the scene's depth in the resolve pass
/// (`distance`; 0.8.3 read the keep pass's light image as depth, so a close view never read as
/// close). A view with too little depth to tell (under a quarter of 144 points nearer than 50 m, or
/// none measured yet) keeps the floor and how close the view was. A cut straight from a bright place into a close view of a dark one keeps the
/// bright floor until the view opens.
///
/// `REBAR_AMBIENT_FLOOR=<share>,<least>`: in a close view the light is not under `least` either,
/// in the units of `REBAR_AMBIENT=constant:<x>` (`0.3` lit the close view where the floor alone
/// did not: its level had fallen with the view's depth misread, 2026-12-02).
///
/// Before (2026-12-02): the floor halved in about 8 s in a close view and followed the slow mean
/// when the view read as all sky: in a close shot it fell from 7.4 to 1.9 in 20 s, then to 0.
fn floor_set() -> Floor {
    static SET: OnceLock<Floor> = OnceLock::new();
    *SET.get_or_init(|| parse_floor(std::env::var("REBAR_AMBIENT_FLOOR").ok().as_deref()))
}

/// [`floor_set`]: the floor's share of the room's light (0: off) and the least light in a close
/// view (0: none).
#[derive(Clone, Copy, Debug, PartialEq)]
struct Floor {
    share: f32,
    least: f32,
}

/// [`floor_set`] from the switch's value: a share from 0 (off) to 1, and the least light (0 to 4).
fn parse_floor(v: Option<&str>) -> Floor {
    let number = |s: Option<&str>| {
        s.and_then(|v| v.trim().parse::<f32>().ok())
            .filter(|v| v.is_finite() && *v > 0.0)
    };
    let mut parts = v.unwrap_or("").split(',');
    let share = number(parts.next()).map_or(0.0, |v| v.min(1.0));
    let least = if share > 0.0 {
        number(parts.next()).map_or(0.0, |v| v.min(4.0))
    } else {
        0.0
    };
    Floor { share, least }
}

/// The floor's line every 5 s while it is on: frames, those in which it rose over the room's mean
/// (it lit a close view), its level and the view's distance at the last frame.
fn floor_line(stats: usize) {
    static LAST: Mutex<Option<std::time::Instant>> = Mutex::new(None);
    let mut last = LAST.lock().unwrap_or_else(|e| e.into_inner());
    let now = std::time::Instant::now();
    if last.is_some_and(|t| now.duration_since(t).as_secs() < 5) {
        return;
    }
    *last = Some(now);
    let p = stats as *mut u32;
    // SAFETY: the mapping of our four words; the card may be writing (a count read early is read
    // whole the next time).
    let [frames, rose, level, dist, held] =
        std::array::from_fn(|k| unsafe { p.add(k).read_volatile() });
    // SAFETY: as above.
    unsafe {
        p.write_volatile(0);
        p.add(1).write_volatile(0);
        p.add(4).write_volatile(0);
    }
    if frames > 0 {
        let Floor { share, least } = floor_set();
        tracing::info!(
            frames,
            rose,
            held,
            level = f32::from_bits(level),
            distance_m = f32::from_bits(dist),
            "ambient floor (REBAR_AMBIENT_FLOOR={share},{least}), last 5 s: in {rose} of {frames} frames it lit a close view; \
             in {held} the view had too little depth to tell how far it is (the floor held); its level {:.3}, the view {:.1} m deep",
            f32::from_bits(level),
            f32::from_bits(dist)
        );
    }
}

/// Whether the reflections' stand-in reads the depth kept by the diffuse one
/// beside the depth as it is when the miss program runs
/// (`REBAR_AMBIENT_SPECULAR_KEPT_DEPTH=0`: the frame's own alone, as before).
fn kept_depth() -> bool {
    crate::toggled!("REBAR_AMBIENT_SPECULAR_KEPT_DEPTH")
}

/// The depth kept (`keep_depth`): its size (width in the upper half; 0: none
/// yet) and the frame it was kept in.
static DEPTH_KEPT: AtomicU64 = AtomicU64::new(0);
static DEPTH_KEPT_IN: AtomicU64 = AtomicU64::new(0);

#[allow(dead_code)]
#[cfg(test)]
const SOURCE: &str = crate::shader_sources::AMBIENT;

/// The passes' root constants (the `Set` cbuffer of [`SOURCE`]), and the
/// places in them of the band's top and floor (`most`, `least`).
const WORDS: usize = 19;
const MOST: usize = 9;
const GARBAGE_WORD: usize = 12;
const CHROMA_WORD: usize = 13;
const LEAST: usize = 14;
/// Reflections read the depth the diffuse pass kept.
const KEPT_WORD: usize = 15;
/// [`Floor::least`] and [`Floor::share`].
const FLOOR_LEAST: usize = 16;
const FLOOR_SHARE: usize = 17;
/// Per-cell smoothing at each keep ([`cell_follow`]).
const CELL_FOLLOW: usize = 18;

/// `REBAR_AMBIENT_CELL_FOLLOW=<share>`: how far each cell moves toward what
/// it sees at each keep (0.15 unset; 1: at once).
fn cell_follow() -> f32 {
    static SET: OnceLock<f32> = OnceLock::new();
    *SET.get_or_init(|| {
        std::env::var("REBAR_AMBIENT_CELL_FOLLOW")
            .ok()
            .and_then(|v| v.trim().parse::<f32>().ok())
            .filter(|v| v.is_finite() && *v > 0.0)
            .map_or(0.15, |v| v.min(1.0))
    })
}

/// Bytes of the cells' buffer and of the points'.
const CELLS: u64 = 64 * 36;
/// The last two float4s are the room's floor and the resolve pass's distance.
const CELL_BYTES: u64 = (2 * CELLS + 1 + 25 * CELLS + 2) * 16;
const POINT_BYTES: u64 = 160 * 90 * 48;
/// Bytes of the depth kept: a float a texel, up to 3840x2160 (a larger depth is not kept, and the
/// reflections read the frame's own alone, as before). 0.8.3 kept up to 2560x1440: renders of
/// 3440x1440 and 4K went without it.
const DEPTH_BYTES: u64 = 3840 * 2160 * 4;
/// Bytes of the floor's counts (five words, and one spare).
const STATS_BYTES: u64 = 24;

struct Pass {
    root: ID3D12RootSignature,
    keep: ID3D12PipelineState,
    mean: ID3D12PipelineState,
    place: ID3D12PipelineState,
    distance: ID3D12PipelineState,
    gather: ID3D12PipelineState,
    raise: ID3D12PipelineState,
    air: ID3D12PipelineState,
    reflect: ID3D12PipelineState,
    keep_depth: ID3D12PipelineState,
    /// `None`: it did not compile (the others stand all the same).
    bound: Option<ID3D12PipelineState>,
    cells: ID3D12Resource,
    points: ID3D12Resource,
    depths: ID3D12Resource,
    /// The floor's counts. [`Pass::stats_map`] is the host mapping when the
    /// card's write can be read; without one the floor stays off.
    stats: ID3D12Resource,
    stats_map: Option<usize>,
}
// SAFETY: D3D12 objects are free-threaded.
unsafe impl Send for Pass {}
// SAFETY: as above.
unsafe impl Sync for Pass {}

fn make(
    device: &ID3D12Device,
    buffer: impl Fn(u64) -> Option<ID3D12Resource>,
) -> windows::core::Result<Pass> {
    let mut root: Option<ID3D12RootSignature> = None;
    let mut pipeline = |part: &str, entry| -> windows::core::Result<ID3D12PipelineState> {
        let code = crate::host::compile(
            &crate::shader_sources::ambient_source(part, hold()),
            entry,
            s!("cs_5_1"),
        )?;
        // SAFETY: the root signature is inside the shader; plain creations.
        unsafe {
            if root.is_none() {
                root = Some(device.CreateRootSignature(0, &code)?);
            }
            let desc = D3D12_COMPUTE_PIPELINE_STATE_DESC {
                pRootSignature: std::mem::transmute_copy(&root),
                CS: D3D12_SHADER_BYTECODE {
                    pShaderBytecode: code.as_ptr().cast(),
                    BytecodeLength: code.len(),
                },
                ..Default::default()
            };
            device.CreateComputePipelineState(&desc)
        }
    };
    let keep = pipeline("KEEP", s!("keep"))?;
    let mean = pipeline("KEEP", s!("mean"))?;
    let place = pipeline("PLACE", s!("place"))?;
    let distance = pipeline("PLACE", s!("distance"))?;
    let gather = pipeline("GATHER", s!("gather"))?;
    let raise = pipeline("RAISE", s!("raise"))?;
    let air = pipeline("AIR", s!("clear_air"))?;
    let reflect = pipeline("REFLECT", s!("reflect_light"))?;
    let keep_depth = pipeline("RAISE", s!("keep_depth"))?;
    let bound = pipeline("BOUND", s!("bound_light"))
        .inspect_err(
            |e| tracing::warn!(error = %e, "no stand-in for reflections without the scene's depth"),
        )
        .ok();
    let made = |bytes| buffer(bytes).ok_or_else(windows::core::Error::empty);
    Ok(Pass {
        root: root.ok_or_else(windows::core::Error::empty)?,
        keep,
        mean,
        place,
        distance,
        gather,
        raise,
        air,
        reflect,
        keep_depth,
        bound,
        cells: made(CELL_BYTES)?,
        points: made(POINT_BYTES)?,
        depths: made(DEPTH_BYTES)?,
        stats: made(STATS_BYTES)?,
        stats_map: None,
    })
}

static PASS: OnceLock<Option<Pass>> = OnceLock::new();

fn build() -> Option<Pass> {
    let host = host()?;
    let mut pass = make(&host.device, |bytes| host.uav_buffer(bytes))
        .inspect_err(|e| tracing::warn!(error = %e, "no stand-in for the indirect light"))
        .ok()?;
    // Bound always. One the host reads if it can be made (the floor's line);
    // else the card's own stays bound and the floor stays off.
    if let Some((buffer, data)) = host.shared_buffer(STATS_BYTES) {
        // SAFETY: a fresh mapping of at least that many bytes.
        unsafe { std::ptr::write_bytes(data, 0, STATS_BYTES as usize) };
        pass.stats = buffer;
        pass.stats_map = Some(data as usize);
    }
    Some(pass)
}

/// Whether the passes are made by a thread of ours and left out until they
/// are (`REBAR_AMBIENT_ASIDE=1`). Made by the list thread that first wants
/// them, the seven creations took the driver as long as the title's own
/// pipelines in a run with an empty cache, tens of seconds; the list threads
/// behind it waited too, the submission they were translating stood at the
/// head of the line, and the present behind it with the title's thread in it
/// past the title's 30 s watchdog.
fn aside() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("REBAR_AMBIENT_ASIDE").is_some_and(|v| v == "1"))
}

fn pass() -> Option<&'static Pass> {
    if !aside() {
        return PASS.get_or_init(build).as_ref();
    }
    static ASKED: std::sync::Once = std::sync::Once::new();
    ASKED.call_once(|| {
        let made = std::thread::Builder::new()
            .name("rebar-ambient".into())
            .spawn(|| {
                let began = std::time::Instant::now();
                PASS.get_or_init(build);
                tracing::info!(
                    ms = began.elapsed().as_millis() as u64,
                    "the passes of the stand-in for the indirect light are made"
                );
            });
        if let Err(e) = made {
            tracing::warn!(error = %e, "no thread to make the stand-in for the indirect light");
            let _ = PASS.set(None);
        }
    });
    PASS.get()?.as_ref()
}

/// For the light of a mirror's view ([`crate::mirror`]): what the resolve's
/// stand-in gives a room, to be given to the mirror's view too. The cells
/// (their last one the slow mean of the light the picture sends out) and the
/// points (each colour's light at a place of the picture, in `w`), both
/// buffers in the unordered access state; the share of the estimate and the
/// constant. `None` while the stand-in is off or has kept no frame yet.
pub(crate) fn around() -> Option<(&'static ID3D12Resource, &'static ID3D12Resource, f32, f32)> {
    let (level, constant) = match set() {
        Set::Off => return None,
        Set::Estimate(level) => (level, 0.0),
        Set::Constant(level) => (0.0, level),
    };
    if constant == 0.0 && !KEPT.load(std::sync::atomic::Ordering::Relaxed) {
        return None;
    }
    let pass = pass()?;
    Some((&pass.cells, &pass.points, level, constant))
}

fn uav_barrier(list: &ID3D12GraphicsCommandList) {
    let barrier = D3D12_RESOURCE_BARRIER {
        Type: D3D12_RESOURCE_BARRIER_TYPE_UAV,
        ..Default::default()
    };
    // SAFETY: an open list; the barrier names no resource.
    unsafe { crate::barstat::rb(list, &[barrier]) };
}

fn parse_neutral(value: &str) -> Option<f32> {
    value
        .trim()
        .parse::<f32>()
        .ok()
        .filter(|v| v.is_finite() && *v > 0.0)
        .map(|v| v.min(2.0))
}

pub(crate) fn neutral_level() -> Option<f32> {
    static LEVEL: OnceLock<Option<f32>> = OnceLock::new();
    *LEVEL.get_or_init(|| parse_neutral(&std::env::var("REBAR_PROBE_NEUTRAL").unwrap_or_default()))
}

fn neutral_image(role: Role, desc: &D3D12_RESOURCE_DESC) -> bool {
    role == Role::Resolve
        && desc.Dimension == D3D12_RESOURCE_DIMENSION_TEXTURE2D
        && desc.Format == windows::Win32::Graphics::Dxgi::Common::DXGI_FORMAT_R32_UINT
        && desc.SampleDesc.Count == 1
        && desc.DepthOrArraySize == 1
        && desc.Width > 0
        && desc.Width <= u64::from(u32::MAX)
        && desc.Height > 0
}

/// A default UAV uses mip zero; explicit views must name a 2D R32_UINT
/// mip-zero colour plane so full-resource dispatch bounds are valid.
pub(crate) fn neutral_uav(words: Option<&[u32; 10]>) -> bool {
    words.is_none_or(|d| {
        crate::resource::pc_format(d[0]) == 42 && d[1] == 4 && d[4] == 0 && d[5] == 0
    })
}

const NEUTRAL_SOURCE: &str = r#"
#define RS "RootConstants(num32BitConstants=3, b0), DescriptorTable(UAV(u0))"
cbuffer Params : register(b0) { float level; uint width; uint height; };
RWTexture2D<uint> light : register(u0);
uint pack(float3 c) {
    float peak = max(c.r, max(c.g, c.b));
    int exponent = max(-16, int(floor(log2(max(peak, 1e-9))))) + 1;
    float scale = exp2(float(exponent - 9));
    uint3 m = uint3(floor(c / scale + 0.5));
    if (max(m.r, max(m.g, m.b)) > 511) {
        exponent++; scale *= 2; m = uint3(floor(c / scale + 0.5));
    }
    return (uint(exponent + 15) << 27) | m.r | (m.g << 9) | (m.b << 18);
}
[RootSignature(RS)]
[numthreads(8, 8, 1)]
void neutral(uint3 at : SV_DispatchThreadID) {
    if (at.x >= width || at.y >= height) return;
    light[at.xy] = pack(float3(1.0, 0.98, 0.94) * level);
}
"#;

struct NeutralPass {
    root: ID3D12RootSignature,
    pipeline: ID3D12PipelineState,
}

fn make_neutral(device: &ID3D12Device) -> windows::core::Result<NeutralPass> {
    let code = crate::host::compile(NEUTRAL_SOURCE, s!("neutral"), s!("cs_5_1"))?;
    // SAFETY: the shader contains its root signature; the code lives through creation.
    unsafe {
        let root: ID3D12RootSignature = device.CreateRootSignature(0, &code)?;
        let desc = D3D12_COMPUTE_PIPELINE_STATE_DESC {
            pRootSignature: std::mem::transmute_copy(&root),
            CS: D3D12_SHADER_BYTECODE {
                pShaderBytecode: code.as_ptr().cast(),
                BytecodeLength: code.len(),
            },
            ..Default::default()
        };
        Ok(NeutralPass {
            root,
            pipeline: device.CreateComputePipelineState(&desc)?,
        })
    }
}

/// Replaces only the diffuse probe UAV, before materials and the UI are composed.
/// Called after a direct nonempty dispatch, even when no matching depth exists.
pub(crate) fn neutral_after(
    list: &HostList,
    role: Role,
    desc: &D3D12_RESOURCE_DESC,
    image: D3D12_GPU_DESCRIPTOR_HANDLE,
) -> bool {
    let Some(level) = neutral_level().filter(|_| neutral_image(role, desc)) else {
        return false;
    };
    // With rays (here only with `REBAR_AMBIENT_RT`'s band, [`on`]) the
    // band's keep and raise run instead: the traced light is kept, not replaced.
    if crate::pipeline::rays_found() {
        return false;
    }
    static PASS: OnceLock<Option<NeutralPass>> = OnceLock::new();
    let Some(pass) = PASS.get_or_init(|| {
        make_neutral(&host()?.device)
            .inspect_err(|error| tracing::warn!(%error, "neutral probe replacement unavailable"))
            .ok()
    }) else {
        return false;
    };
    let words = [level.to_bits(), desc.Width as u32, desc.Height];
    let l = &list.list;
    // SAFETY: the title just wrote this UAV; its heap remains set and its
    // lifetime is held by the title's dispatch. No depth descriptor is bound.
    unsafe {
        uav_barrier(l);
        l.SetComputeRootSignature(&pass.root);
        l.SetComputeRoot32BitConstants(0, 3, words.as_ptr().cast(), 0);
        l.SetComputeRootDescriptorTable(1, image);
        l.SetPipelineState(&pass.pipeline);
        l.Dispatch((desc.Width as u32).div_ceil(8), desc.Height.div_ceil(8), 1);
        uav_barrier(l);
    }
    static SAID: std::sync::Once = std::sync::Once::new();
    SAID.call_once(|| {
        tracing::info!(
            level,
            "neutral probe replacement recorded (REBAR_PROBE_NEUTRAL)"
        )
    });
    true
}

/// Whether the light of a frame has been kept: the estimate has something
/// to begin with.
static KEPT: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Whether the points have been gathered once (by either stand-in): what
/// [`without_depth`] may read of them.
static GATHERED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// `REBAR_AMBIENT_SPECULAR_BOUND=1` (off by default): a dispatch of the miss
/// program whose tables hold the rays' image and no depth of the picture is
/// followed all the same, by [`without_depth`].
///
/// Why: in the title's first minutes (the office of the opening, sessions
/// 2026-11-28 00:37 and 00:45) the place of the depth held a 1x1 texture and
/// no table entry was a depth of twice the image's size, so the stand-in ran
/// in no frame for about three minutes: 241 to 570 dispatches every ten
/// seconds left with the sky's light, in a room a hundred times darker. Skin,
/// glasses and eyes mirrored the sky.
fn bound_asked() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("REBAR_AMBIENT_SPECULAR_BOUND").is_some_and(|v| v == "1"))
}

/// What the passes read and write, as views in the heap the list has set.
pub(crate) struct Views {
    /// The image the title's program just wrote.
    pub(crate) image: D3D12_GPU_DESCRIPTOR_HANDLE,
    /// The scene's depth, for [`Role::Resolve`].
    pub(crate) depth: D3D12_GPU_DESCRIPTOR_HANDLE,
    /// The size of the image, and how many slices it has.
    pub(crate) size: [u32; 2],
    pub(crate) slices: u32,
    /// The size of the depth (the image's but for [`Role::Miss`]).
    pub(crate) depth_size: [u32; 2],
}

/// For the line every ten seconds: what the stand-in for reflections did.
struct Said {
    /// Dispatches of the miss program it followed, frames they were in,
    /// and those it left as they were: of water, and before a frame's
    /// light was kept (or no tables).
    ran: AtomicU64,
    frames: AtomicU64,
    water: AtomicU64,
    not_ready: AtomicU64,
    /// Those followed without a depth ([`without_depth`]).
    bound: AtomicU64,
    last_frame: AtomicU64,
    /// Bit 0 opaque surfaces, 1 alpha, 2 water, 3 others.
    layers: AtomicU64,
    /// Of the dispatches followed: those that read the depth kept, and those that did not because
    /// the kept one is of another size (the last pair of sizes, as width << 32 | height), was kept
    /// more than two frames before, or the depth kept is off (`REBAR_AMBIENT_SPECULAR_KEPT_DEPTH=0`).
    kept: AtomicU64,
    kept_size: AtomicU64,
    kept_stale: AtomicU64,
    kept_off: AtomicU64,
    size_held: AtomicU64,
    size_asked: AtomicU64,
}

static SAID_MISS: Said = Said {
    ran: AtomicU64::new(0),
    frames: AtomicU64::new(0),
    water: AtomicU64::new(0),
    not_ready: AtomicU64::new(0),
    bound: AtomicU64::new(0),
    last_frame: AtomicU64::new(u64::MAX),
    layers: AtomicU64::new(0),
    kept: AtomicU64::new(0),
    kept_size: AtomicU64::new(0),
    kept_stale: AtomicU64::new(0),
    kept_off: AtomicU64::new(0),
    size_held: AtomicU64::new(0),
    size_asked: AtomicU64::new(0),
};

/// A size word (width << 32 | height) as `<width>x<height>`; `-` for none.
fn size_text(word: u64) -> String {
    if word == 0 {
        "-".to_owned()
    } else {
        format!("{}x{}", word >> 32, word & 0xffff_ffff)
    }
}

/// What came of a dispatch of the miss program, counted for the line.
#[derive(Clone, Copy, PartialEq, Debug)]
pub(crate) enum MissNote {
    Ran(u32),
    #[allow(dead_code)] // Foxhound water-layer miss dispatch path
    Water,
    NotReady,
    /// Followed without a depth ([`without_depth`]).
    Bound,
    /// Left with the title's own light (a layer not followed).
    Left(u32),
}

/// Whether miss dispatches of layer `layer` are followed besides opaque surfaces
/// and the alpha layer (`AMBIENT_SPECULAR_LAYERS`, comma-separated; none by default).
pub(crate) fn follows_layer(layer: u32) -> bool {
    static LAYERS: OnceLock<Vec<u32>> = OnceLock::new();
    LAYERS
        .get_or_init(|| parse_layers(crate::switch::stem_var("AMBIENT_SPECULAR_LAYERS").as_deref()))
        .contains(&layer)
}

fn parse_layers(v: Option<&str>) -> Vec<u32> {
    v.unwrap_or("")
        .split(',')
        .filter_map(|s| {
            let s = s.trim();
            match s.strip_prefix("0x") {
                Some(hex) => u32::from_str_radix(hex, 16).ok(),
                None => s.parse().ok(),
            }
        })
        .collect()
}

/// Counts what came of a dispatch of the miss program; every ten seconds an
/// info line says it, so a run shows that the stand-in ran and where.
pub(crate) fn note_miss(note: MissNote) {
    use AtomicOrdering::Relaxed;
    if specular().is_none() {
        return;
    }
    let s = &SAID_MISS;
    match note {
        MissNote::Ran(layer) => {
            s.ran.fetch_add(1, Relaxed);
            s.layers.fetch_or(1 << layer.min(3), Relaxed);
            let frame = crate::frame::current();
            if s.last_frame.swap(frame, Relaxed) != frame {
                s.frames.fetch_add(1, Relaxed);
            }
        }
        MissNote::Water => {
            s.water.fetch_add(1, Relaxed);
        }
        MissNote::NotReady => {
            s.not_ready.fetch_add(1, Relaxed);
        }
        MissNote::Bound => {
            s.bound.fetch_add(1, Relaxed);
        }
        MissNote::Left(layer) => {
            tracing::info!(
                layer = format_args!("{layer:#x}"),
                "a miss dispatch of a layer the reflections' stand-in does not follow (AMBIENT_SPECULAR_LAYERS follows it)"
            );
        }
    }
    static LAST: Mutex<Option<std::time::Instant>> = Mutex::new(None);
    let mut last = LAST.lock().unwrap_or_else(|e| e.into_inner());
    let now = std::time::Instant::now();
    let Some(since) = *last else {
        *last = Some(now);
        return;
    };
    if now.duration_since(since).as_secs_f32() < 10.0 {
        return;
    }
    *last = Some(now);
    let layers = s.layers.swap(0, Relaxed);
    let named: Vec<&str> = [(1, "opaque"), (2, "alpha"), (4, "water"), (8, "other")]
        .iter()
        .filter(|(bit, _)| layers & bit != 0)
        .map(|(_, name)| *name)
        .collect();
    let Specular { share, sky } = specular().unwrap_or(Specular {
        share: 0.0,
        sky: 0.0,
    });
    tracing::info!(
        "a stand-in for reflections (REBAR_AMBIENT_SPECULAR={share},{sky}) in the last {:.0} s: \
         {} frames, {} dispatches of CS_RayMiss followed (surfaces: {}), each by an estimate along \
         the reflected direction put in right after it (before CS_ResolveScreenSpace); {} of water or the alpha layer \
         and {} before a frame's light was kept left as the title had them; {} without a depth among their tables \
         given the light around instead, whatever its direction (REBAR_AMBIENT_SPECULAR_BOUND=1: now {}); the depth kept read by {} \
         of those followed (not by {} where it is of another size: kept {}, asked {}; {} kept too long ago; {} with it off)",
        now.duration_since(since).as_secs_f32(),
        s.frames.swap(0, Relaxed),
        s.ran.swap(0, Relaxed),
        if named.is_empty() {
            "none".to_owned()
        } else {
            named.join(", ")
        },
        s.water.swap(0, Relaxed),
        s.not_ready.swap(0, Relaxed),
        s.bound.swap(0, Relaxed),
        if bound_asked() { "on" } else { "off" },
        s.kept.swap(0, Relaxed),
        s.kept_size.swap(0, Relaxed),
        size_text(s.size_held.load(Relaxed)),
        size_text(s.size_asked.load(Relaxed)),
        s.kept_stale.swap(0, Relaxed),
        s.kept_off.swap(0, Relaxed),
    );
}

/// After a dispatch of the miss program whose tables hold the rays' image
/// (`views.image`) and no depth of the picture, in `list` with the program's
/// view heap set ([`bound_asked`]). No point and no normal can be had, so no
/// reflected direction: every texel takes the light the points gathered
/// around the surface seen there (last frame's, by its place on screen), and
/// the room's slow mean before any were gathered. The screen-space resolve
/// that comes next still writes what it found over it, as after [`after`].
/// Replaces the list's compute root signature and pipeline; false if it
/// recorded nothing (the switch is off, or no frame's light was kept yet).
pub(crate) fn without_depth(list: &HostList, views: &Views) -> bool {
    use std::sync::atomic::Ordering;
    let Some(Specular { share, sky }) = specular() else {
        return false;
    };
    if !bound_asked() || !KEPT.load(Ordering::Relaxed) {
        return false;
    }
    let Some(pass) = pass() else {
        return false;
    };
    let Some(bound) = &pass.bound else {
        return false;
    };
    static SAID: std::sync::Once = std::sync::Once::new();
    SAID.call_once(|| {
        tracing::info!(
            size = ?views.size,
            share,
            sky,
            "a stand-in for reflections without the scene's depth (REBAR_AMBIENT_SPECULAR_BOUND=1)"
        );
    });
    list.keep(&pass.cells);
    list.keep(&pass.points);
    list.keep(&pass.depths);
    list.keep(&pass.stats);
    let gathered = if GATHERED.load(Ordering::Relaxed) {
        1.0f32
    } else {
        0.0
    };
    let mut words = [0u32; WORDS];
    for (to, v) in words.iter_mut().zip([share, sky, gathered]) {
        *to = v.to_bits();
    }
    let l = &list.list;
    // SAFETY: an open list with the heap of the view set; the title's program
    // has just written the image through this view, so its texture is in the
    // state the view needs; the pass reads no depth (the table is given the
    // image's view, as the keep is: `draw.rs`); buffers the list keeps.
    unsafe {
        uav_barrier(l);
        l.SetComputeRootSignature(&pass.root);
        l.SetComputeRoot32BitConstants(0, WORDS as u32, words.as_ptr().cast(), 0);
        l.SetComputeRootDescriptorTable(1, views.image);
        l.SetComputeRootDescriptorTable(2, views.image);
        l.SetComputeRootUnorderedAccessView(3, pass.cells.GetGPUVirtualAddress());
        l.SetComputeRootUnorderedAccessView(4, pass.points.GetGPUVirtualAddress());
        l.SetComputeRootUnorderedAccessView(5, pass.depths.GetGPUVirtualAddress());
        l.SetComputeRootUnorderedAccessView(6, pass.stats.GetGPUVirtualAddress());
        l.SetPipelineState(bound);
        l.Dispatch(views.size[0].div_ceil(8), views.size[1].div_ceil(8), 1);
        uav_barrier(l);
    }
    true
}

/// After the title's program of that role, in `list` with the program's view
/// heap set. Replaces the list's compute root signature and pipeline; false
/// if it recorded nothing.
pub(crate) fn after(list: &HostList, role: Role, views: &Views) -> bool {
    use std::sync::atomic::Ordering;
    let Some(pass) = pass() else {
        return false;
    };
    // The share of the estimate, and the constant (for reflections: the
    // share of the title's sky kept); the keep runs for either stand-in.
    let (level, constant) = match (role, set(), specular()) {
        (Role::Miss, _, Some(s)) => (s.share, s.sky),
        (Role::Miss, _, None) => return false,
        (Role::Radiance, Set::Off, Some(_)) => (0.0, 0.0),
        (_, Set::Off, _) => return false,
        (_, Set::Estimate(level), _) => (level, 0.0f32),
        (_, Set::Constant(level), _) => (0.0, level),
    };
    let estimate = role == Role::Miss || constant == 0.0;
    if role != Role::Radiance && estimate && !KEPT.load(Ordering::Relaxed) {
        if role == Role::Miss {
            note_miss(MissNote::NotReady);
        }
        return false;
    }
    if role == Role::Air && (constant > 0.0 || air() == 0.0) {
        return false;
    }
    if role == Role::Alpha && (constant > 0.0 || alpha() == 0.0) {
        return false;
    }
    static SAID: Mutex<u32> = Mutex::new(0);
    {
        let mut said = SAID.lock().unwrap_or_else(|e| e.into_inner());
        if *said < 5 {
            *said += 1;
            tracing::info!(?role, size = ?views.size, level, constant, "a stand-in for the indirect light");
        }
    }
    list.keep(&pass.cells);
    list.keep(&pass.points);
    list.keep(&pass.depths);
    list.keep(&pass.stats);
    let size_word = u64::from(views.depth_size[0]) << 32 | u64::from(views.depth_size[1]);
    let frame = crate::frame::current();
    // The depth kept, if it is of this size and of this frame or the two before.
    let kept = role == Role::Miss && {
        let said = &SAID_MISS;
        let held = DEPTH_KEPT.load(Ordering::Relaxed);
        if !kept_depth() {
            said.kept_off.fetch_add(1, Ordering::Relaxed);
            false
        } else if held != size_word {
            said.kept_size.fetch_add(1, Ordering::Relaxed);
            said.size_held.store(held, Ordering::Relaxed);
            said.size_asked.store(size_word, Ordering::Relaxed);
            false
        } else if frame.wrapping_sub(DEPTH_KEPT_IN.load(Ordering::Relaxed)) > 2 {
            said.kept_stale.fetch_add(1, Ordering::Relaxed);
            false
        } else {
            said.kept.fetch_add(1, Ordering::Relaxed);
            true
        }
    };
    let [strength, radius] = shade();
    let floats = [level, constant, strength, radius, 0.1, 0.45];
    let mut words = [0u32; WORDS];
    for (to, v) in words.iter_mut().zip(floats) {
        *to = v.to_bits();
    }
    let (least, most) = bounds();
    words[6] = views.depth_size[0];
    words[7] = views.depth_size[1];
    words[8] = 0.04f32.to_bits();
    words[MOST] = most.to_bits();
    words[10] = if role == Role::Alpha { alpha() } else { air() }.to_bits();
    words[11] = if once() { 1.0f32 } else { 0.0 }.to_bits();
    words[GARBAGE_WORD] = garbage_filter();
    words[CHROMA_WORD] = u32::from(chroma_scrub());
    words[LEAST] = least.to_bits();
    words[KEPT_WORD] = u32::from(kept);
    // Off without memory the host reads its counts from.
    let Floor {
        share: floor,
        least: floor_least,
    } = if pass.stats_map.is_some() {
        floor_set()
    } else {
        Floor {
            share: 0.0,
            least: 0.0,
        }
    };
    words[FLOOR_LEAST] = floor_least.to_bits();
    words[FLOOR_SHARE] = floor.to_bits();
    words[CELL_FOLLOW] = cell_follow().to_bits();
    let l = &list.list;
    // SAFETY: an open list with the heap of the views set; the title's
    // program has just used both views, so their textures are in the states
    // these views need; buffers the list keeps.
    unsafe {
        uav_barrier(l);
        l.SetComputeRootSignature(&pass.root);
        l.SetComputeRoot32BitConstants(0, WORDS as u32, words.as_ptr().cast(), 0);
        l.SetComputeRootDescriptorTable(1, views.depth);
        l.SetComputeRootDescriptorTable(2, views.image);
        l.SetComputeRootUnorderedAccessView(3, pass.cells.GetGPUVirtualAddress());
        l.SetComputeRootUnorderedAccessView(4, pass.points.GetGPUVirtualAddress());
        l.SetComputeRootUnorderedAccessView(5, pass.depths.GetGPUVirtualAddress());
        l.SetComputeRootUnorderedAccessView(6, pass.stats.GetGPUVirtualAddress());
        let run = |pso: &ID3D12PipelineState, x, y, z| {
            l.SetPipelineState(pso);
            l.Dispatch(x, y, z);
            uav_barrier(l);
        };
        match role {
            Role::Radiance => {
                run(&pass.keep, 8, 9, 1);
                run(&pass.mean, 1, 1, 1);
                KEPT.store(true, Ordering::Relaxed);
                if floor > 0.0
                    && let Some(data) = pass.stats_map
                {
                    floor_line(data);
                }
            }
            Role::Air | Role::Alpha => run(
                &pass.air,
                views.size[0].div_ceil(8),
                views.size[1].div_ceil(8),
                views.slices.div_ceil(2),
            ),
            Role::Resolve => {
                if constant == 0.0 {
                    run(&pass.place, 8, 9, 1);
                    run(&pass.gather, 20, 45, 1);
                    GATHERED.store(true, Ordering::Relaxed);
                }
                // How far the view is, from the scene's depth, for the floor's next `mean`.
                if floor > 0.0 {
                    run(&pass.distance, 1, 1, 1);
                }
                run(
                    &pass.raise,
                    views.size[0].div_ceil(8),
                    views.size[1].div_ceil(8),
                    1,
                );
                if u64::from(views.depth_size[0]) * u64::from(views.depth_size[1]) * 4
                    <= DEPTH_BYTES
                {
                    run(
                        &pass.keep_depth,
                        views.depth_size[0].div_ceil(8),
                        views.depth_size[1].div_ceil(8),
                        1,
                    );
                    DEPTH_KEPT.store(size_word, Ordering::Relaxed);
                    DEPTH_KEPT_IN.store(frame, Ordering::Relaxed);
                }
            }
            Role::Miss => {
                // The points afresh, from this frame's depth: the diffuse
                // stand-in makes them later in the frame.
                run(&pass.place, 8, 9, 1);
                run(&pass.gather, 20, 45, 1);
                GATHERED.store(true, Ordering::Relaxed);
                run(
                    &pass.reflect,
                    views.size[0].div_ceil(8),
                    views.size[1].div_ceil(8),
                    1,
                );
            }
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Every pass compiles: one that did not would take the stand-in away
    /// at the first frame (and the one without a depth, itself alone).
    #[test]
    fn the_passes_compile() {
        let passes = [
            ("KEEP", s!("keep")),
            ("KEEP", s!("mean")),
            ("PLACE", s!("place")),
            ("PLACE", s!("distance")),
            ("GATHER", s!("gather")),
            ("RAISE", s!("raise")),
            ("RAISE", s!("keep_depth")),
            ("AIR", s!("clear_air")),
            ("REFLECT", s!("reflect_light")),
            ("BOUND", s!("bound_light")),
        ];
        for (part, entry) in passes {
            let code = crate::host::compile(
                &crate::shader_sources::ambient_source(part, 0.0),
                entry,
                s!("cs_5_1"),
            );
            assert!(code.is_ok(), "{part}: {:?}", code.err());
        }
    }

    #[test]
    fn neutral_probe_settings_and_image_scope() {
        for value in ["", "0", "off", "-1", "nan", "inf", "constant:0.3"] {
            assert_eq!(parse_neutral(value), None, "{value}");
        }
        assert_eq!(parse_neutral(" 0.3 "), Some(0.3));
        assert_eq!(parse_neutral("100"), Some(2.0));
        assert!(neutral_uav(None));
        let mut view = [0u32; 10];
        view[0] = 42;
        view[1] = 4;
        assert!(neutral_uav(Some(&view)));
        for (word, value) in [(0, 26), (1, 5), (4, 1), (5, 1)] {
            let mut invalid = view;
            invalid[word] = value;
            assert!(!neutral_uav(Some(&invalid)));
        }
        let image = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
            Format: windows::Win32::Graphics::Dxgi::Common::DXGI_FORMAT_R32_UINT,
            Width: 1280,
            Height: 720,
            DepthOrArraySize: 1,
            SampleDesc: windows::Win32::Graphics::Dxgi::Common::DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            ..Default::default()
        };
        assert!(neutral_image(Role::Resolve, &image));
        for role in [Role::Radiance, Role::Air, Role::Miss] {
            assert!(!neutral_image(role, &image));
        }
        for bad in [
            D3D12_RESOURCE_DESC { Width: 0, ..image },
            D3D12_RESOURCE_DESC {
                DepthOrArraySize: 2,
                ..image
            },
            D3D12_RESOURCE_DESC {
                Format: windows::Win32::Graphics::Dxgi::Common::DXGI_FORMAT_R11G11B10_FLOAT,
                ..image
            },
            D3D12_RESOURCE_DESC {
                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE3D,
                ..image
            },
        ] {
            assert!(!neutral_image(Role::Resolve, &bad));
        }
    }

    #[test]
    fn neutral_probe_replaces_colour_without_depth_and_preserves_bounds() {
        use crate::indirect::tests::WarpHarness;
        use windows::Win32::Graphics::Dxgi::Common::{DXGI_FORMAT_R32_UINT, DXGI_SAMPLE_DESC};

        let mut gpu = WarpHarness::new().expect("a D3D12 WARP adapter");
        let pass = make_neutral(&gpu.device).unwrap();
        let (initial, initial_bytes, _) = gpu.shared_buffer(256);
        let (readback, readback_bytes, _) = gpu.shared_buffer(256);
        // Synthetic RGB9E5: ~0.6 gray, bright gray, saturated RGB and magenta.
        // These catch both accidental luminance caps and colour rejection.
        let gray = (15u32 << 27) | 307 | (307 << 9) | (307 << 18);
        let bright = (19u32 << 27) | 256 | (256 << 9) | (256 << 18);
        let red = (19u32 << 27) | 256;
        let green = (19u32 << 27) | (256 << 9);
        let blue = (19u32 << 27) | (256 << 18);
        let magenta = red | blue;
        let sentinel = 0xdeadbeef;
        // SAFETY: live mapped buffers and D3D12 objects, all kept until the
        // submitted command list completes. No depth descriptor exists here.
        unsafe {
            std::ptr::copy_nonoverlapping(
                [0, gray, bright, red, green, blue, magenta, sentinel].as_ptr(),
                initial_bytes.cast(),
                8,
            );
            let mut texture = None;
            gpu.device
                .CreateCommittedResource(
                    &D3D12_HEAP_PROPERTIES {
                        Type: D3D12_HEAP_TYPE_DEFAULT,
                        ..Default::default()
                    },
                    D3D12_HEAP_FLAG_NONE,
                    &D3D12_RESOURCE_DESC {
                        Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                        Width: 8,
                        Height: 1,
                        DepthOrArraySize: 1,
                        MipLevels: 1,
                        Format: DXGI_FORMAT_R32_UINT,
                        SampleDesc: DXGI_SAMPLE_DESC {
                            Count: 1,
                            Quality: 0,
                        },
                        Flags: D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS,
                        ..Default::default()
                    },
                    D3D12_RESOURCE_STATE_COPY_DEST,
                    None,
                    &mut texture,
                )
                .unwrap();
            let texture: ID3D12Resource = texture.unwrap();
            let heap: ID3D12DescriptorHeap = gpu
                .device
                .CreateDescriptorHeap(&D3D12_DESCRIPTOR_HEAP_DESC {
                    Type: D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,
                    NumDescriptors: 1,
                    Flags: D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE,
                    ..Default::default()
                })
                .unwrap();
            gpu.device.CreateUnorderedAccessView(
                &texture,
                None::<&ID3D12Resource>,
                None,
                heap.GetCPUDescriptorHandleForHeapStart(),
            );
            let placed = |r: &ID3D12Resource| D3D12_TEXTURE_COPY_LOCATION {
                pResource: std::mem::transmute_copy(r),
                Type: D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
                Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                    PlacedFootprint: D3D12_PLACED_SUBRESOURCE_FOOTPRINT {
                        Offset: 0,
                        Footprint: D3D12_SUBRESOURCE_FOOTPRINT {
                            Format: DXGI_FORMAT_R32_UINT,
                            Width: 8,
                            Height: 1,
                            Depth: 1,
                            RowPitch: 256,
                        },
                    },
                },
            };
            let image = D3D12_TEXTURE_COPY_LOCATION {
                pResource: std::mem::transmute_copy(&texture),
                Type: D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX,
                Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                    SubresourceIndex: 0,
                },
            };
            let l = &gpu.list;
            l.CopyTextureRegion(&image, 0, 0, 0, &placed(&initial), None);
            crate::barstat::rb(
                l,
                &[crate::host::transition(
                    &texture,
                    D3D12_RESOURCE_STATE_COPY_DEST,
                    D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                )],
            );
            l.SetDescriptorHeaps(&[Some(heap.clone())]);
            l.SetComputeRootSignature(&pass.root);
            let mut words = [0u32; 3];
            words[0] = 0.3f32.to_bits();
            words[1] = 7;
            words[2] = 1;
            l.SetComputeRoot32BitConstants(0, 3, words.as_ptr().cast(), 0);
            l.SetComputeRootDescriptorTable(1, heap.GetGPUDescriptorHandleForHeapStart());
            l.SetPipelineState(&pass.pipeline);
            l.Dispatch(1, 1, 1);
            crate::barstat::rb(
                l,
                &[crate::host::transition(
                    &texture,
                    D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                    D3D12_RESOURCE_STATE_COPY_SOURCE,
                )],
            );
            l.CopyTextureRegion(&placed(&readback), 0, 0, 0, &image, None);
            gpu.submit_and_wait();
            let pixels = std::slice::from_raw_parts(readback_bytes.cast::<u32>(), 8);
            let rgb = |v: u32| {
                let scale = 2.0f32.powi((v >> 27) as i32 - 24);
                [v & 511, (v >> 9) & 511, (v >> 18) & 511].map(|n| n as f32 * scale)
            };
            let neutral = |pixel| {
                for (value, wanted) in rgb(pixel).iter().zip([0.3, 0.294, 0.282]) {
                    assert!(
                        (value - wanted).abs() < 0.002,
                        "neutral ambient {:?}",
                        rgb(pixel)
                    );
                }
            };
            for pixel in &pixels[..7] {
                neutral(*pixel);
            }
            assert_eq!(
                pixels[7], sentinel,
                "pixels outside the declared size stay intact"
            );
            eprintln!("depth-free ambient readback: {:?}", rgb(pixels[0]));
        }
    }

    #[test]
    fn settings() {
        assert_eq!(parse(""), Set::Off);
        assert_eq!(parse("off"), Set::Off);
        assert_eq!(parse("0"), Set::Off);
        assert_eq!(parse("0.8"), Set::Estimate(0.8));
        assert_eq!(parse("constant:0.3"), Set::Constant(0.3));
        assert_eq!(parse("constant:nan"), Set::Off);
    }

    #[test]
    fn specular_settings() {
        assert_eq!(parse_specular(""), None);
        assert_eq!(parse_specular("0"), None);
        assert_eq!(parse_specular("off"), None);
        assert_eq!(
            parse_specular("1"),
            Some(Specular {
                share: 1.0,
                sky: 0.0
            })
        );
        assert_eq!(
            parse_specular("0.6, 0.25"),
            Some(Specular {
                share: 0.6,
                sky: 0.25
            })
        );
        assert_eq!(
            parse_specular("0.6,7"),
            Some(Specular {
                share: 0.6,
                sky: 1.0
            })
        );
        assert_eq!(
            parse_specular("0.6,x"),
            Some(Specular {
                share: 0.6,
                sky: 0.0
            })
        );
    }

    #[test]
    fn the_floor_switch_is_a_share_or_off() {
        let f = |share, least| Floor { share, least };
        assert_eq!(parse_floor(None), f(0.0, 0.0));
        assert_eq!(parse_floor(Some("0.6")), f(0.6, 0.0));
        assert_eq!(parse_floor(Some(" 0 ")), f(0.0, 0.0));
        assert_eq!(parse_floor(Some("off")), f(0.0, 0.0));
        assert_eq!(parse_floor(Some("2")), f(1.0, 0.0));
        // The least light in a close view: only with the floor on, at most 4.
        assert_eq!(parse_floor(Some("0.6,0.3")), f(0.6, 0.3));
        assert_eq!(parse_floor(Some("0.6, 9")), f(0.6, 4.0));
        assert_eq!(parse_floor(Some("0,0.3")), f(0.0, 0.0));
        assert_eq!(parse_floor(Some("0.6,x")), f(0.6, 0.0));
    }

    #[test]
    fn kept_depth_covers_4k() {
        assert_eq!(DEPTH_BYTES, 3840u64 * 2160 * 4);
        const {
            assert!(2560u64 * 1440 * 4 <= DEPTH_BYTES);
            assert!(3440u64 * 1440 * 4 <= DEPTH_BYTES);
            assert!(3840u64 * 2160 * 4 <= DEPTH_BYTES);
            assert!(3840u64 * 2160 * 4 + 4 > DEPTH_BYTES);
        }
    }

    #[test]
    fn the_band_with_rays() {
        assert_eq!(
            parse_band("0.7,1.5"),
            Some(Band {
                least: 0.7,
                most: 1.5
            })
        );
        assert_eq!(
            parse_band(" 1 , 1 "),
            Some(Band {
                least: 1.0,
                most: 1.0
            })
        );
        // The top is never under the floor; a missing top is four times.
        assert_eq!(
            parse_band("2,1"),
            Some(Band {
                least: 2.0,
                most: 2.0
            })
        );
        assert_eq!(
            parse_band("0.7"),
            Some(Band {
                least: 0.7,
                most: 4.0
            })
        );
        assert_eq!(
            parse_band("0,0"),
            Some(Band {
                least: 0.0,
                most: 1e-3
            })
        );
        assert_eq!(parse_band(""), None);
        assert_eq!(parse_band("x,1"), None);
        assert_eq!(parse_band("-1,1"), None);
        let band = parse_band("0.7,1.5");
        // With rays, the band's; without (or no band), the old bounds.
        assert_eq!(bounds_of(band, true), (0.7, 1.5));
        assert_eq!(bounds_of(band, false), (1.0, 4.0));
        assert_eq!(bounds_of(None, true), (1.0, 4.0));
        assert_eq!(bounds_of(None, false), (1.0, 4.0));
    }

    /// Without rays every role as before; with them only the diffuse
    /// light's keep and raise, and only with the band and the estimate on:
    /// the title's reflections and air stay its own.
    #[test]
    fn what_runs_with_rays() {
        let all = [Role::Resolve, Role::Radiance, Role::Air, Role::Miss];
        for role in all {
            for estimate in [false, true] {
                assert!(
                    runs(role, true, estimate, false, false),
                    "{role:?} without rays"
                );
                assert!(
                    !runs(role, false, estimate, false, false),
                    "{role:?} not set"
                );
                assert!(
                    !runs(role, true, estimate, true, false),
                    "{role:?} with rays, no band"
                );
            }
            // A constant or the reflections' stand-in alone: no band with rays.
            assert!(
                !runs(role, true, false, true, true),
                "{role:?} with rays and band, no estimate"
            );
        }
        assert!(runs(Role::Resolve, true, true, true, true));
        assert!(runs(Role::Radiance, true, true, true, true));
        assert!(!runs(Role::Air, true, true, true, true));
        assert!(!runs(Role::Miss, true, true, true, true));
    }

    /// The root signature, the cbuffer and the words written agree, and the
    /// band's top and floor go where the cbuffer has `most` and `least`.
    #[test]
    fn the_constants_agree() {
        assert!(SOURCE.contains(&format!("RootConstants(num32BitConstants={WORDS}, b0)")));
        let start = SOURCE.find("cbuffer Set").expect("the cbuffer");
        let block = &SOURCE[start..start + SOURCE[start..].find("};").expect("its end")];
        let block = &block[block.find('{').expect("its start") + 1..];
        let names: Vec<&str> = block
            .split(';')
            .map(str::trim)
            .filter(|d| !d.is_empty())
            .map(|d| d.rsplit(' ').next().unwrap_or(d))
            .collect();
        assert_eq!(names.len(), WORDS, "{names:?}");
        assert_eq!((names[MOST], names[LEAST]), ("most", "least"), "{names:?}");
    }

    #[test]
    fn alpha_setting() {
        assert_eq!(alpha_from(""), 0.0);
        assert_eq!(alpha_from("0"), 0.0);
        assert_eq!(alpha_from("-1"), 0.0);
        assert_eq!(alpha_from("nan"), 0.0);
        assert_eq!(alpha_from("inf"), 0.0);
        assert_eq!(alpha_from("off"), 0.0);
        assert_eq!(alpha_from(" 1 "), 1.0);
        assert_eq!(alpha_from("0.75"), 0.75);
    }

    #[test]
    fn roles_by_name() {
        assert_eq!(
            role(b"..CS_ScreenProbes_TemporalResolve_a911b49c_Wrapped.."),
            Some(Role::Resolve)
        );
        assert_eq!(
            role(b"..CS_CacheScreenSpaceRadiance_eed2fc35.."),
            Some(Role::Radiance)
        );
        assert_eq!(
            role(b"CS_AccumulateLocalLightInscatteringVolume_7e2f5eef"),
            Some(Role::Air)
        );
        assert_eq!(role(b"CS_TemporalResolve"), None);
        assert_eq!(role(b"..CS_RayMiss_de6b91a6_Wrapped.."), Some(Role::Miss));
        assert_eq!(role(b"..CS_RayMiss_Volumetrics_3c5d8c00_Wrapped.."), None);
        assert_eq!(role(b"..CS_ScreenProbe_RayMiss_80a88544_Wrapped.."), None);
    }

    /// The keep and raise as they act on the light, frame after frame, for
    /// surfaces that send out `a` of the light they get and the title's own
    /// light `title` on each (`REBAR_AMBIENT_ONCE`'s model): the light it
    /// settles at on each surface.
    fn settle(level: f32, a: f32, title: &[f32], once: bool) -> Vec<f32> {
        let mut light = title.to_vec();
        let mut share = vec![1.0f32; title.len()];
        for _ in 0..500 {
            // Keep: what the surfaces sent out (the frame before), counted by
            // the share of the title's own light there with `once`.
            let sent: f32 = light
                .iter()
                .zip(&share)
                .map(|(l, s)| a * l * if once { *s } else { 1.0 })
                .sum::<f32>()
                / title.len() as f32;
            // Raise: never below the title's own light.
            for (i, t) in title.iter().enumerate() {
                light[i] = t.max(level * sent);
                share[i] = t / light[i].max(1e-6);
            }
        }
        light
    }

    /// Without it the stand-in's own light comes back to it: a lit wall and a
    /// dark one settle at `level a t / 2 / (1 - level a / 2)` on the dark one,
    /// a third more than one bounce at walls that send out 0.6, three
    /// quarters more at 0.9. With it, one bounce of the title's light.
    #[test]
    fn once_is_one_bounce_of_the_titles_light() {
        for a in [0.6f32, 0.9] {
            let one_bounce = 0.8 * a * 1.0 / 2.0;
            let fed = settle(0.8, a, &[1.0, 0.0], false)[1];
            let once = settle(0.8, a, &[1.0, 0.0], true)[1];
            assert!(
                (fed - one_bounce / (1.0 - 0.8 * a / 2.0)).abs() < 1e-4,
                "a={a}: fed back {fed}"
            );
            assert!((once - one_bounce).abs() < 1e-4, "a={a}: once {once}");
            assert!(fed > 1.3 * once);
        }
        // Where the title's light is above the estimate nothing changes.
        assert_eq!(settle(0.8, 0.6, &[1.0, 1.0], true), vec![1.0, 1.0]);
    }

    /// A single NaN, Inf, or negative channel is scrubbed without zeroing
    /// the remaining valid channels.
    #[test]
    fn scrub_channel_keeps_valid_channels() {
        let scrub = |v: [f32; 3]| -> [f32; 3] {
            v.map(|c| {
                if c.is_nan() || c.is_infinite() {
                    0.0
                } else {
                    c.max(0.0)
                }
            })
        };
        assert_eq!(scrub([f32::NAN, 0.4, 0.8]), [0.0, 0.4, 0.8]);
        assert_eq!(scrub([0.3, f32::INFINITY, 0.7]), [0.3, 0.0, 0.7]);
        assert_eq!(scrub([0.2, -0.5, 0.9]), [0.2, 0.0, 0.9]);
    }

    /// The passes compile with the system's compiler and the host takes them.
    #[test]
    fn the_passes_build() {
        let Some(host) = host() else {
            return;
        };
        make(&host.device, |bytes| host.uav_buffer(bytes)).expect("the passes");
    }

    fn pack_rgb9e5(c: [f32; 3]) -> u32 {
        let c = c.map(|v| v.clamp(0.0, 65408.0));
        let top = c[0].max(c[1]).max(c[2]);
        let mut e = (top.max(1e-9).log2().floor() as i32 + 16).clamp(0, 31);
        let mut scale = ((24 - e) as f32).exp2();
        if top * scale >= 511.5 {
            e = (e + 1).min(31);
            scale = ((24 - e) as f32).exp2();
        }
        let m = c.map(|v| ((v * scale + 0.5) as u32).min(511));
        m[0] | (m[1] << 9) | (m[2] << 18) | ((e as u32) << 27)
    }

    fn unpack_rgb9e5(v: u32) -> [f32; 3] {
        let scale = (((v >> 27) as f32) - 24.0).exp2();
        [
            (v & 511) as f32 * scale,
            ((v >> 9) & 511) as f32 * scale,
            ((v >> 18) & 511) as f32 * scale,
        ]
    }

    #[test]
    fn chroma_scrub_is_opt_in() {
        use std::ffi::OsStr;
        let s = OsStr::new;
        assert!(!chroma_scrub_for(None));
        assert!(!chroma_scrub_for(Some(s(""))));
        assert!(!chroma_scrub_for(Some(s("0"))));
        assert!(!chroma_scrub_for(Some(s("off"))));
        assert!(chroma_scrub_for(Some(s("1"))));
    }

    /// Runs the compiled `RAISE` compute shader on D3D12 hardware and WARP in
    /// both default (scrub off) and opt-in (`REBAR_AMBIENT_CHROMA_SCRUB=1`)
    /// modes, proving:
    /// - default mode keeps existing magenta/violet probe filtering verbatim
    ///   while leaving acid-green/electric-cyan untouched;
    /// - opt-in mode additionally scrubs acid-green and electric-cyan spikes;
    /// - neutral daylight, blue sky, coastal/deep water tones, warm sunset/lamp
    ///   lighting, and natural/deep foliage bounce are preserved in both modes.
    #[test]
    fn raise_opt_in_chroma_scrub_filters_spikes_and_preserves_scene_tones_on_hardware_and_warp() {
        use crate::host::transition;
        use crate::indirect::tests::WarpHarness;
        use windows::Win32::Graphics::Dxgi::Common::{
            DXGI_FORMAT_R32_FLOAT, DXGI_FORMAT_R32_UINT, DXGI_SAMPLE_DESC,
        };
        use windows::core::Interface;

        let debug = cfg!(feature = "diagnostics") && crate::switch::on("REBAR_D3D12_DEBUG");
        if debug {
            let _ = host();
        }

        // Spatial estimate `found` is uniform (0.2, 0.2, 0.2), `most = 4.0`,
        // so `top = 0.8`. Every input below has luminance < 0.75 so the
        // luminance cap alone would NOT reject any of them.
        // Columns: (name, input rgb, scrubbed_when_off, scrubbed_when_on).
        let inputs: [(&str, [f32; 3], bool, bool); 12] = [
            ("magenta_garbage", [0.70, 0.05, 0.70], true, true),
            ("violet_garbage", [0.10, 0.10, 0.80], true, true),
            ("acid_green_garbage", [0.05, 0.70, 0.05], false, true),
            ("electric_cyan_garbage", [0.02, 0.60, 0.70], false, true),
            ("neutral_daylight", [0.55, 0.54, 0.52], false, false),
            ("blue_sky", [0.25, 0.42, 0.75], false, false),
            ("coastal_water", [0.22, 0.48, 0.56], false, false),
            ("deep_water", [0.16, 0.36, 0.58], false, false),
            ("warm_sunset", [0.75, 0.45, 0.22], false, false),
            ("warm_lamp", [0.78, 0.52, 0.28], false, false),
            ("natural_foliage_bounce", [0.28, 0.52, 0.24], false, false),
            ("deep_foliage_bounce", [0.24, 0.56, 0.22], false, false),
        ];

        let mut ran = 0;
        for (label, software) in [("hardware", false), ("warp", true)] {
            let Some(mut harness) = WarpHarness::on(software) else {
                eprintln!("no {label} D3D12 device; skipped");
                continue;
            };
            let pass = make(&harness.device, |bytes| Some(harness.default_uav(bytes)))
                .expect("ambient passes build");

            // SAFETY: plain D3D12 resource/descriptor creation and mapped buffers.
            unsafe {
                if let Ok(queue) = harness.device.cast::<ID3D12InfoQueue>() {
                    queue.ClearStoredMessages();
                }
                let make_buf = |heap_type, width, state| -> ID3D12Resource {
                    let mut res: Option<ID3D12Resource> = None;
                    harness
                        .device
                        .CreateCommittedResource(
                            &D3D12_HEAP_PROPERTIES {
                                Type: heap_type,
                                ..Default::default()
                            },
                            D3D12_HEAP_FLAG_NONE,
                            &D3D12_RESOURCE_DESC {
                                Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
                                Width: width,
                                Height: 1,
                                DepthOrArraySize: 1,
                                MipLevels: 1,
                                SampleDesc: DXGI_SAMPLE_DESC {
                                    Count: 1,
                                    Quality: 0,
                                },
                                Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
                                ..Default::default()
                            },
                            state,
                            None,
                            &mut res,
                        )
                        .unwrap();
                    res.unwrap()
                };
                let make_tex = |format, flags| -> ID3D12Resource {
                    let mut res: Option<ID3D12Resource> = None;
                    harness
                        .device
                        .CreateCommittedResource(
                            &D3D12_HEAP_PROPERTIES {
                                Type: D3D12_HEAP_TYPE_DEFAULT,
                                ..Default::default()
                            },
                            D3D12_HEAP_FLAG_NONE,
                            &D3D12_RESOURCE_DESC {
                                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                                Width: 12,
                                Height: 1,
                                DepthOrArraySize: 1,
                                MipLevels: 1,
                                Format: format,
                                SampleDesc: DXGI_SAMPLE_DESC {
                                    Count: 1,
                                    Quality: 0,
                                },
                                Flags: flags,
                                ..Default::default()
                            },
                            D3D12_RESOURCE_STATE_COPY_DEST,
                            None,
                            &mut res,
                        )
                        .unwrap();
                    res.unwrap()
                };

                let light = make_tex(
                    DXGI_FORMAT_R32_UINT,
                    D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS,
                );
                let depth = make_tex(DXGI_FORMAT_R32_FLOAT, D3D12_RESOURCE_FLAG_NONE);
                let up_light = make_buf(
                    D3D12_HEAP_TYPE_UPLOAD,
                    256,
                    D3D12_RESOURCE_STATE_GENERIC_READ,
                );
                let up_depth = make_buf(
                    D3D12_HEAP_TYPE_UPLOAD,
                    256,
                    D3D12_RESOURCE_STATE_GENERIC_READ,
                );
                let up_cells = make_buf(
                    D3D12_HEAP_TYPE_UPLOAD,
                    CELL_BYTES,
                    D3D12_RESOURCE_STATE_GENERIC_READ,
                );
                let up_points = make_buf(
                    D3D12_HEAP_TYPE_UPLOAD,
                    POINT_BYTES,
                    D3D12_RESOURCE_STATE_GENERIC_READ,
                );
                let readback = make_buf(
                    D3D12_HEAP_TYPE_READBACK,
                    256,
                    D3D12_RESOURCE_STATE_COPY_DEST,
                );

                let mut ptr = std::ptr::null_mut();
                up_light.Map(0, None, Some(&mut ptr)).unwrap();
                for (i, &(_, rgb, _, _)) in inputs.iter().enumerate() {
                    ptr.cast::<u32>().add(i).write(pack_rgb9e5(rgb));
                }
                up_light.Unmap(0, None);

                up_depth.Map(0, None, Some(&mut ptr)).unwrap();
                for i in 0..12usize {
                    ptr.cast::<f32>().add(i).write(0.1);
                }
                up_depth.Unmap(0, None);

                up_cells.Map(0, None, Some(&mut ptr)).unwrap();
                std::ptr::write_bytes(ptr.cast::<u8>(), 0, CELL_BYTES as usize);
                let mean_at = ptr.cast::<f32>().add((CELLS as usize) * 4);
                std::ptr::copy_nonoverlapping([0.2f32, 0.2, 0.2, 1.0].as_ptr(), mean_at, 4);
                up_cells.Unmap(0, None);

                up_points.Map(0, None, Some(&mut ptr)).unwrap();
                let floats = ptr.cast::<f32>();
                let count = (POINT_BYTES / 16) as usize;
                for i in 0..count {
                    std::ptr::copy_nonoverlapping(
                        [0.0f32, 0.0, 0.0, 0.2].as_ptr(),
                        floats.add(i * 4),
                        4,
                    );
                }
                up_points.Unmap(0, None);

                let heap: ID3D12DescriptorHeap = harness
                    .device
                    .CreateDescriptorHeap(&D3D12_DESCRIPTOR_HEAP_DESC {
                        Type: D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,
                        NumDescriptors: 2,
                        Flags: D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE,
                        ..Default::default()
                    })
                    .unwrap();
                let step = harness
                    .device
                    .GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV)
                    as usize;
                let cpu0 = heap.GetCPUDescriptorHandleForHeapStart();
                let cpu1 = D3D12_CPU_DESCRIPTOR_HANDLE {
                    ptr: cpu0.ptr + step,
                };
                harness.device.CreateShaderResourceView(&depth, None, cpu0);
                harness.device.CreateUnorderedAccessView(
                    &light,
                    None::<&ID3D12Resource>,
                    None,
                    cpu1,
                );
                let gpu0 = heap.GetGPUDescriptorHandleForHeapStart();
                let gpu1 = D3D12_GPU_DESCRIPTOR_HANDLE {
                    ptr: gpu0.ptr + step as u64,
                };

                let placed = |resource: &ID3D12Resource, format| D3D12_TEXTURE_COPY_LOCATION {
                    pResource: std::mem::transmute_copy(resource),
                    Type: D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
                    Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                        PlacedFootprint: D3D12_PLACED_SUBRESOURCE_FOOTPRINT {
                            Offset: 0,
                            Footprint: D3D12_SUBRESOURCE_FOOTPRINT {
                                Format: format,
                                Width: 12,
                                Height: 1,
                                Depth: 1,
                                RowPitch: 256,
                            },
                        },
                    },
                };
                let sub = |resource: &ID3D12Resource| D3D12_TEXTURE_COPY_LOCATION {
                    pResource: std::mem::transmute_copy(resource),
                    Type: D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX,
                    Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                        SubresourceIndex: 0,
                    },
                };

                // Upload depth, cells, and points once.
                harness.list.CopyTextureRegion(
                    &sub(&depth),
                    0,
                    0,
                    0,
                    &placed(&up_depth, DXGI_FORMAT_R32_FLOAT),
                    None,
                );
                harness
                    .list
                    .CopyBufferRegion(&pass.cells, 0, &up_cells, 0, CELL_BYTES);
                harness
                    .list
                    .CopyBufferRegion(&pass.points, 0, &up_points, 0, POINT_BYTES);
                crate::barstat::rb(
                    &harness.list,
                    &[
                        transition(
                            &depth,
                            D3D12_RESOURCE_STATE_COPY_DEST,
                            D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE,
                        ),
                        transition(
                            &pass.cells,
                            D3D12_RESOURCE_STATE_COPY_DEST,
                            D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                        ),
                        transition(
                            &pass.points,
                            D3D12_RESOURCE_STATE_COPY_DEST,
                            D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                        ),
                        transition(
                            &pass.depths,
                            D3D12_RESOURCE_STATE_COMMON,
                            D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                        ),
                        transition(
                            &pass.stats,
                            D3D12_RESOURCE_STATE_COMMON,
                            D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                        ),
                    ],
                );
                harness.submit_and_wait();

                for scrub_on in [false, true] {
                    let list = &harness.list;
                    list.CopyTextureRegion(
                        &sub(&light),
                        0,
                        0,
                        0,
                        &placed(&up_light, DXGI_FORMAT_R32_UINT),
                        None,
                    );
                    crate::barstat::rb(
                        list,
                        &[transition(
                            &light,
                            D3D12_RESOURCE_STATE_COPY_DEST,
                            D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                        )],
                    );

                    // RS: RootConstants(WORDS, b0), SRV(t0)=depth, UAV(u0)=light, UAV(u1)=cells,
                    // UAV(u2)=points, UAV(u3)=kept depth, UAV(u4)=floor counts. Floor and kept stay 0.
                    let mut words = [0u32; WORDS];
                    words[0] = 1.0f32.to_bits(); // level
                    words[1] = 0.0f32.to_bits(); // constant
                    words[2] = 0.0f32.to_bits(); // strength
                    words[3] = 0.6f32.to_bits(); // radius
                    words[4] = 0.1f32.to_bits(); // near
                    words[5] = 0.45f32.to_bits(); // tan_y
                    words[6] = 12; // width
                    words[7] = 1; // height
                    words[8] = 0.04f32.to_bits(); // follow
                    words[9] = 4.0f32.to_bits(); // most
                    words[10] = 0.0f32.to_bits(); // air
                    words[11] = 0.0f32.to_bits(); // once
                    words[GARBAGE_WORD] = 1;
                    words[CHROMA_WORD] = u32::from(scrub_on);
                    words[LEAST] = 1.0f32.to_bits(); // least (without rays)

                    list.SetDescriptorHeaps(&[Some(heap.clone())]);
                    list.SetComputeRootSignature(&pass.root);
                    list.SetPipelineState(&pass.raise);
                    list.SetComputeRoot32BitConstants(0, WORDS as u32, words.as_ptr().cast(), 0);
                    list.SetComputeRootDescriptorTable(1, gpu0);
                    list.SetComputeRootDescriptorTable(2, gpu1);
                    list.SetComputeRootUnorderedAccessView(3, pass.cells.GetGPUVirtualAddress());
                    list.SetComputeRootUnorderedAccessView(4, pass.points.GetGPUVirtualAddress());
                    list.SetComputeRootUnorderedAccessView(5, pass.depths.GetGPUVirtualAddress());
                    list.SetComputeRootUnorderedAccessView(6, pass.stats.GetGPUVirtualAddress());
                    list.Dispatch(2, 1, 1);

                    crate::barstat::rb(
                        list,
                        &[transition(
                            &light,
                            D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                            D3D12_RESOURCE_STATE_COPY_SOURCE,
                        )],
                    );
                    list.CopyTextureRegion(
                        &placed(&readback, DXGI_FORMAT_R32_UINT),
                        0,
                        0,
                        0,
                        &sub(&light),
                        None,
                    );
                    crate::barstat::rb(
                        list,
                        &[transition(
                            &light,
                            D3D12_RESOURCE_STATE_COPY_SOURCE,
                            D3D12_RESOURCE_STATE_COPY_DEST,
                        )],
                    );
                    harness.submit_and_wait();

                    readback.Map(0, None, Some(&mut ptr)).unwrap();
                    let got = std::slice::from_raw_parts(ptr.cast::<u32>(), 12);
                    for (i, &(name, input_rgb, scrub_off, scrub_when_on)) in
                        inputs.iter().enumerate()
                    {
                        let out_rgb = unpack_rgb9e5(got[i]);
                        let should_scrub = if scrub_on { scrub_when_on } else { scrub_off };
                        let want = if should_scrub {
                            [0.2, 0.2, 0.2]
                        } else {
                            input_rgb.map(|c| c.max(0.2))
                        };
                        for ch in 0..3 {
                            assert!(
                                (out_rgb[ch] - want[ch]).abs() < 0.015,
                                "{label} scrub={scrub_on} pixel {i} ({name}) ch {ch}: got {out_rgb:?}, want {want:?}"
                            );
                        }
                    }
                    readback.Unmap(0, None);
                }

                if let Ok(queue) = harness.device.cast::<ID3D12InfoQueue>() {
                    let mut severities = [
                        D3D12_MESSAGE_SEVERITY_CORRUPTION,
                        D3D12_MESSAGE_SEVERITY_ERROR,
                    ];
                    let filter = D3D12_INFO_QUEUE_FILTER {
                        AllowList: D3D12_INFO_QUEUE_FILTER_DESC {
                            NumSeverities: severities.len() as u32,
                            pSeverityList: severities.as_mut_ptr(),
                            ..Default::default()
                        },
                        ..Default::default()
                    };
                    queue.PushRetrievalFilter(&filter).unwrap();
                    assert_eq!(
                        queue.GetNumStoredMessagesAllowedByRetrievalFilter(),
                        0,
                        "{label}: D3D12 debug layer errors"
                    );
                    queue.PopRetrievalFilter();
                } else {
                    assert!(
                        !debug,
                        "{label}: expected D3D12 info queue under REBAR_D3D12_DEBUG=1"
                    );
                }
            }
            ran += 1;
        }
        assert!(ran > 0, "no D3D12 device available for ambient chroma test");
    }
}
