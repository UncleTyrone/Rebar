//! Frame pacing: the title sets a frame interval and waits for each frame
//! to begin. Ours is a clock started by the first interval set, ticking
//! once per interval; the token is the frame number. Each event kind
//! (origin, vblank, flip) happens once per tick, so two waits for the same
//! kind never end on the same tick: the title polls the origin
//! with "token on time-out" (starting its next frame at once) and is paced
//! by a blocking wait for the flip before each present.
//!
//! shortcut: event offsets are ignored (every event is at the tick); tie
//! the clock to presentation if a title paces by them.
#![allow(clippy::not_unsafe_ptr_arg_deref)]

use std::sync::Mutex;
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};
use std::time::{Duration, Instant};

use crate::object::{HRESULT, S_FALSE, S_OK, This};

/// What a wait returns when its time is up first.
const TIMEOUT: HRESULT = S_FALSE;
/// The frame-origin event: the one that starts frames and makes tokens.
const ORIGIN: u32 = 0;
/// Make the frame's token even if the wait times out (the title starts the
/// frame early).
const TOKEN_ON_TIMEOUT: u32 = 2;
const SIXTIETH: Duration = Duration::from_micros(16_667);
/// Final spin-wait margin before a frame-wait deadline (`1.5 ms`), absorbing
/// Windows `sleep()` timer overshoot (~0.5–1.5 ms) for smooth 30/40/60 FPS cap
/// frame pacing.
const SPIN_MARGIN: Duration = Duration::from_micros(1500);

/// Splits a wait duration into `(coarse_sleep, spin_tail)`: sleeps up to
/// [`SPIN_MARGIN`] before the deadline and spins the remaining tail.
fn sleep_spin_split(wait: Duration) -> (Duration, Duration) {
    if wait.is_zero() {
        return (Duration::ZERO, Duration::ZERO);
    }
    if wait > SPIN_MARGIN {
        (wait - SPIN_MARGIN, SPIN_MARGIN)
    } else {
        (Duration::ZERO, wait)
    }
}

/// Hybrid sleep + `SPIN_MARGIN` spin tail wait; returns immediately when
/// `wait` is zero.
fn sleep_then_spin(wait: Duration) {
    if wait.is_zero() {
        return;
    }
    let Some(deadline) = Instant::now().checked_add(wait) else {
        return;
    };
    let (coarse, _) = sleep_spin_split(wait);
    if !coarse.is_zero() {
        std::thread::sleep(coarse);
    }
    while Instant::now() < deadline {
        std::hint::spin_loop();
    }
}

struct Clock {
    start: Instant,
    /// What the clock ticks at: `base`, or longer while frame generation
    /// would show more than [`OUTPUT_CEILING_FPS`] pictures a second.
    interval: Duration,
    /// The interval the title and the frame-rate cap give ([`effective_interval`]).
    base: Duration,
    /// The tick number at `start` (ticks go on across interval changes).
    first: u64,
}

static CLOCK: Mutex<Option<Clock>> = Mutex::new(None);
static FRAME: AtomicU64 = AtomicU64::new(0);

fn clock() -> std::sync::MutexGuard<'static, Option<Clock>> {
    CLOCK.lock().unwrap_or_else(|e| e.into_inner())
}

/// Device method: a frame every `length` microseconds. The period is how
/// many intervals a frame may take to reach the display (pipeline depth),
/// not part of the rate.
pub(crate) extern "system" fn set_interval(
    _: This,
    _output: This,
    length: u32,
    _period: u32,
    _flags: u32,
) -> HRESULT {
    let asked = match length {
        0 => SIXTIETH,
        us => Duration::from_micros(u64::from(us)),
    };
    TITLE_INTERVAL_US.store(asked.as_micros() as u64, Ordering::Relaxed);
    let interval = effective_interval(asked, CAP.load(Ordering::Relaxed));
    tracing::info!(?asked, ?interval, "frame interval: asked by the title");
    restart(interval);
    S_OK
}

/// The display rate the title is told: one mode at 60 Hz (`dxgi::modes`).
/// The title makes its frame interval a whole number of that display's
/// periods, so a frame-rate cap above it still asks for 16.7 ms.
const TOLD_DISPLAY_HZ: u32 = 60;
/// The frame-rate cap the title's settings hold (`REBAR_FRAME_RATE` or
/// `settings.ini`'s `frame_rate`, put in by `rebar_hle::settings`); 0 until
/// one is known.
static CAP: AtomicU32 = AtomicU32::new(0);
/// The interval the title last asked for, in microseconds; 0 before it asks.
static TITLE_INTERVAL_US: AtomicU64 = AtomicU64::new(0);

/// The interval the clock ticks at for the title's `asked` one and the
/// settings' `cap`: the title's own, unless the cap is above the display
/// rate it is told, where the title cannot ask for less than one period
/// of it; then a frame every `1 / cap` seconds (1 ms for 1000, the title's
/// own "no limit").
fn effective_interval(asked: Duration, cap: u32) -> Duration {
    if cap <= TOLD_DISPLAY_HZ {
        return asked;
    }
    asked.min(Duration::from_micros(1_000_000 / u64::from(cap)))
}

/// The most pictures a second the player is shown, generated ones counted.
pub const OUTPUT_CEILING_FPS: u64 = 1000;

/// The interval of the title's frames that keeps `1 + generated` pictures to
/// each of them within [`OUTPUT_CEILING_FPS`]: `base`, or longer.
fn output_limited(base: Duration, generated: u32) -> Duration {
    if generated == 0 {
        return base;
    }
    base.max(Duration::from_micros(1_000_000 * (u64::from(generated) + 1) / OUTPUT_CEILING_FPS))
}

/// The settings' frame-rate cap, as the title is about to apply it: a cap
/// above the told display's rate shortens the frame interval (see
/// [`effective_interval`]); a change after the title asked for its interval
/// takes effect at once.
pub fn set_cap(cap: u32) {
    if CAP.swap(cap, Ordering::Relaxed) == cap {
        return;
    }
    let asked = TITLE_INTERVAL_US.load(Ordering::Relaxed);
    if asked == 0 {
        return;
    }
    let interval = effective_interval(Duration::from_micros(asked), cap);
    tracing::info!(cap, ?interval, "frame interval: frame-rate cap changed");
    restart(interval);
}

/// A new interval starts from now, after the last tick handed out.
fn restart(interval: Duration) {
    let first = LAST
        .iter()
        .map(|t| t.load(Ordering::Relaxed))
        .max()
        .unwrap_or(0);
    *clock() = Some(Clock {
        start: Instant::now(),
        interval,
        base: interval,
        first,
    });
}

/// Device method: events are scheduled at every tick.
pub(crate) extern "system" fn schedule(
    _: This,
    _kind: u32,
    _offset: u32,
    _list: *const u8,
    _flags: u32,
) -> HRESULT {
    S_OK
}

/// Frames begun so far (frame waits that ended).
pub fn current() -> u64 {
    FRAME.load(Ordering::Relaxed)
}

/// Per event kind (origin, vblank, flip and later kinds): the last tick a
/// wait for it ended on.
static LAST: [AtomicU64; 3] = [const { AtomicU64::new(0) }; 3];

fn last(kind: u32) -> &'static AtomicU64 {
    &LAST[(kind as usize).min(LAST.len() - 1)]
}

/// The next tick after now and after the last one a wait for `kind` ended
/// on (an event happens once per tick: a wait woken a little early must not
/// let the next one end on the same tick), and how long until it.
fn next_tick(kind: u32) -> (u64, Duration, Duration) {
    let mut clock = clock();
    let c = clock.get_or_insert_with(|| Clock {
        start: Instant::now(),
        interval: SIXTIETH,
        base: SIXTIETH,
        first: 0,
    });
    // Frame generation shows `1 + generated` pictures to each of the title's
    // frames: its clock slows so that they stay within the ceiling (in the
    // menus too, where the title would otherwise run at thousands a second).
    let wanted = output_limited(c.base, crate::dlssfg::generated_each());
    if wanted != c.interval {
        let first = LAST.iter().map(|t| t.load(Ordering::Relaxed)).max().unwrap_or(0);
        tracing::info!(
            base = ?c.base,
            interval = ?wanted,
            "frame interval: kept so that frame generation shows at most {OUTPUT_CEILING_FPS} pictures a second"
        );
        c.start = Instant::now();
        c.first = first;
        c.interval = wanted;
    }
    let elapsed = c.start.elapsed().as_nanos();
    let interval = c.interval;
    let interval_ns = interval.as_nanos().max(1);
    let tick =
        (c.first + (elapsed / interval_ns + 1) as u64).max(last(kind).load(Ordering::Relaxed) + 1);
    let at = u128::from(tick - c.first) * interval_ns;
    (
        tick,
        Duration::from_nanos(at.saturating_sub(elapsed) as u64),
        interval,
    )
}
/// Device method: blocks until the next tick (or the time-out); an origin
/// wait then hands out the new frame's token. Other events keep the token
/// the title passes. Ticks are absolute (start plus whole intervals), so
/// lateness never accumulates.
pub(crate) extern "system" fn wait(
    _: This,
    kind: u32,
    timeout_ms: u32,
    _list: *const u8,
    flags: u32,
    token: *mut u64,
) -> HRESULT {
    rebar_tracy::title_thread_name("title: waits for frame events");
    let _zones = crate::submitzones::enter(crate::submitzones::Place::FrameWait);
    let origin = kind == ORIGIN;
    let (mut tick, mut wait, interval) = next_tick(kind);
    let limit = Duration::from_millis(u64::from(timeout_ms));
    // A poll: its time is up before the clock's next tick can come.
    let _timed = crate::framewaits::call(if limit < interval {
        crate::framewaits::Call::EventPoll
    } else {
        crate::framewaits::Call::EventWait
    });
    // A blocking wait for an event that has happened since the last wait
    // for it ended (a frame took longer than a tick) ends at once, on the
    // tick that passed: sleeping on to the next one cost 17 ms of every
    // 730 ms frame (one run: "2.0 frame waits sleeping 16.8 ms"). Polls (a
    // time-out shorter than a tick) answer as before.
    if limit >= wait && tick > last(kind).load(Ordering::Relaxed) + 1 {
        tick -= 1;
        wait = Duration::ZERO;
    }
    crate::framewaits::slept(wait.min(limit).as_micros() as u64);
    let hr = if wait > limit {
        sleep_then_spin(limit);
        TIMEOUT
    } else {
        sleep_then_spin(wait);
        last(kind).fetch_max(tick, Ordering::Relaxed);
        S_OK
    };
    #[cfg(feature = "diagnostics")]
    {
        use crate::copystat::{C, add};
        add(C::PaceWaits, 1);
        add(C::PaceUs, wait.min(limit).as_micros() as u64);
    }
    // A frame begun on a time-out takes no tick: its flip still does.
    if origin && (hr == S_OK || flags & TOKEN_ON_TIMEOUT != 0) {
        // Tokens count frames (consecutive), not ticks.
        let frame = FRAME.fetch_add(1, Ordering::Relaxed) + 1;
        // The title's frame as it begins one: the origin event's new token.
        rebar_tracy::frame_mark_named!("title frame (origin event)");
        crate::host::tick();
        crate::cardmem::pressure_tick(frame);
        crate::stall::start();
        crate::reflex::submit_begin();
        if !token.is_null() {
            // SAFETY: checked non-null; the title passes its token.
            unsafe { token.write(frame) };
        }
    }
    #[cfg(feature = "diagnostics")]
    tracing::trace!(
        kind,
        timeout_ms,
        flags,
        hr,
        tick,
        wait_us = wait.as_micros() as u64,
        frame = current(),
        "frame wait: returned"
    );
    hr
}

/// Device method: no statistics are kept, so none are returned.
pub(crate) extern "system" fn statistics(
    _: This,
    _token: u64,
    _kinds: u32,
    count: *mut u32,
    _out: *mut u8,
) -> HRESULT {
    if !count.is_null() {
        // SAFETY: checked non-null.
        unsafe { count.write(0) };
    }
    S_OK
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn output_is_kept_within_the_ceiling_with_frame_generation() {
        let ms = Duration::from_micros(1_000);
        assert_eq!(output_limited(ms, 0), ms);
        assert_eq!(output_limited(ms, 1), Duration::from_micros(2_000));
        assert_eq!(output_limited(ms, 5), Duration::from_micros(6_000));
        // A title already slower than the ceiling needs is left as it is.
        assert_eq!(output_limited(SIXTIETH, 5), SIXTIETH);
    }

    #[test]
    fn sleep_spin_split_keeps_zero_overhead_and_caps_spin_tail_at_1500us() {
        assert_eq!(sleep_spin_split(Duration::ZERO), (Duration::ZERO, Duration::ZERO));
        assert_eq!(
            sleep_spin_split(Duration::from_micros(500)),
            (Duration::ZERO, Duration::from_micros(500))
        );
        assert_eq!(
            sleep_spin_split(Duration::from_micros(1500)),
            (Duration::ZERO, Duration::from_micros(1500))
        );
        assert_eq!(
            sleep_spin_split(Duration::from_micros(1501)),
            (Duration::from_micros(1), Duration::from_micros(1500))
        );
        assert_eq!(
            sleep_spin_split(SIXTIETH),
            (Duration::from_micros(16_667 - 1500), Duration::from_micros(1500))
        );

        let t0 = Instant::now();
        sleep_then_spin(Duration::ZERO);
        assert!(t0.elapsed() < Duration::from_millis(5));

        sleep_then_spin(Duration::MAX);
    }

    #[test]
    fn a_cap_above_the_told_display_shortens_the_interval() {
        let period = Duration::from_micros(16_667);
        let thirtieth = Duration::from_micros(33_333);
        // At or below 60 the title's own interval stands.
        assert_eq!(effective_interval(thirtieth, 0), thirtieth);
        assert_eq!(effective_interval(thirtieth, 30), thirtieth);
        assert_eq!(effective_interval(period, 60), period);
        // Above it: one frame every 1 / cap seconds.
        assert_eq!(effective_interval(period, 120), Duration::from_micros(8_333));
        assert_eq!(effective_interval(period, 240), Duration::from_micros(4_166));
        assert_eq!(effective_interval(period, 1000), Duration::from_micros(1_000));
        // Never longer than the title asked.
        assert_eq!(effective_interval(Duration::from_micros(500), 1000), Duration::from_micros(500));
    }
}
