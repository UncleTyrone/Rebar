/// The wave-wide retry ([`widen`]) of SCC of a mask operation joined with a scalar test behind a
/// per-lane skip (`lower.rs`: "SCC of a mask operation ... joined with a scalar test"), in thread
/// groups of one console wave and of several, with and without a group barrier in the skipped
/// region.
use super::{HostShader, ShaderError};
use crate::native::{
    ComputeIo, HwStage, NativeProgram, ResourceType, RootParam, RootType, StageIo,
    UsedResource,
};
use crate::{io, ir, resource, structure};

const S_ENDPGM: u32 = 0xBF81_0000;
const S_BARRIER: u32 = 0xBF8A_0000;
const VCC_LO: u32 = 106;
const EXEC_LO: u32 = 126;

/// SOP1 `s_mov_b32 sdst, src0`.
const fn s_mov_b32(sdst: u32, src0: u32) -> u32 {
    0xBE80_0000 | sdst << 16 | 0x03 << 8 | src0
}

/// SMEM `s_load_dwordx4 s[dst:dst+3], s[base:base+1], 0`.
const fn s_load_dwordx4(dst: u32, base: u32) -> [u32; 2] {
    [0x3D << 26 | 0x02 << 18 | dst << 6 | (base >> 1), 125 << 25]
}

/// The per-lane skip around a mask operation whose SCC ("some lane is left") is read after
/// the join, as the compiler writes it: `v_cmp_eq_u32 vcc, 0, v0` (lane 0), `s_and_saveexec`
/// into `s[20..]` (its SCC, no lane, is what the skip brings), `s_cbranch_execz` over the
/// region, in the region `s_and` of VCC and EXEC into `s[22..]` (its SCC: some lane), then
/// `s_cselect_b32 s23, 1, 0` after the join, EXEC restored, and `v0 = s23`. `barrier`: an
/// `s_barrier` in the region after the `s_and`.
fn scc_after_skip(wave64: bool, barrier: bool) -> Vec<u32> {
    let (saveexec, and, or) = if wave64 {
        (0x24, 0x0F, 0x11)
    } else {
        (0x3C, 0x0E, 0x10)
    };
    let mut body = vec![
        // v_cmp_eq_u32 vcc, 0, v0
        0x7C00_0000 | 0xC2 << 17 | 128,
        // s_and_saveexec s20, vcc
        0xBE80_0000 | 20 << 16 | saveexec << 8 | VCC_LO,
        // s_cbranch_execz over the region
        0xBF80_0000 | 8 << 16 | (1 + u32::from(barrier)),
        // s_and s22, vcc, exec
        0x8000_0000 | and << 23 | 22 << 16 | EXEC_LO << 8 | VCC_LO,
    ];
    if barrier {
        body.push(S_BARRIER);
    }
    body.extend([
        // s_cselect_b32 s23, 1, 0
        0x8000_0000 | 0x0A << 23 | 23 << 16 | 128 << 8 | 129,
        // s_or exec, exec, s20
        0x8000_0000 | or << 23 | EXEC_LO << 16 | 20 << 8 | EXEC_LO,
        // v_mov_b32 v0, s23
        0x7E00_0000 | 0x001 << 9 | 23,
    ]);
    body
}

/// A loop that shrinks EXEC on each backedge, with a barrier in its header or at its exit.
fn scc_in_loop(wave64: bool, barrier_in_header: bool) -> Vec<u32> {
    let mov = if wave64 { 0x04 } else { 0x03 };
    let and = if wave64 { 0x0F } else { 0x0E };
    let inner = scc_after_skip(wave64, false);
    let mut body = vec![
        // Save the original EXEC in s[24..].
        0xBE80_0000 | 24 << 16 | mov << 8 | EXEC_LO,
    ];
    let header = body.len();
    if barrier_in_header {
        body.push(S_BARRIER);
    }
    // s_cbranch_execz to the exit, past the inner skip, the EXEC update and the backedge.
    body.push(0xBF88_0000 | (inner.len() as u32 + 3));
    body.extend(inner);
    body.extend([
        // v_cmp_eq_u32 vcc, 1, v0; s_and exec, vcc, exec
        0x7C00_0000 | 0xC2 << 17 | 129,
        0x8000_0000 | and << 23 | EXEC_LO << 16 | EXEC_LO << 8 | VCC_LO,
    ]);
    // s_branch back to the header.
    let backedge = header as i32 - (body.len() as i32 + 1);
    body.push(0xBF82_0000 | u32::from(backedge as u16));
    // Restore the original EXEC at reconvergence.
    body.push(0xBE80_0000 | EXEC_LO << 16 | mov << 8 | 24);
    if !barrier_in_header {
        body.push(S_BARRIER);
    }
    body
}

struct Built {
    native: NativeProgram,
    p: ir::Program,
    st: structure::Structured,
    res: resource::Resources,
    io: io::Io,
}

fn empty_container() -> crate::dxbc::Container<'static> {
    crate::dxbc::Container {
        digest: [0; 16],
        version: (0, 0),
        size: 0,
        parts: Vec::new(),
        raw: &[],
    }
}

fn build_fixture(body: &[u32], threads: u32, wave64: bool) -> Built {
    let mut words = vec![s_mov_b32(5, 0x80)];
    words.extend_from_slice(&s_load_dwordx4(8, 4));
    words.extend_from_slice(body);
    // buffer_store_dword v0, off, s[8:11], 0
    words.extend([0x38 << 26 | 0x1C << 18, 0x80 << 24 | (8 >> 2) << 16]);
    words.push(S_ENDPGM);
    let native = NativeProgram {
        stage: HwStage::Cs,
        wave64,
        vgprs: 8,
        layout: vec![
            RootParam {
                root: RootType::Constants,
                table_offset_dwords: 0,
                sgprs: 4,
                base_register: 0,
                user_data: 0,
                slot: 0,
            },
            RootParam {
                root: RootType::Table,
                table_offset_dwords: 0,
                sgprs: 1,
                base_register: 0,
                user_data: 4,
                slot: 1,
            },
        ],
        used: vec![UsedResource {
            kind: ResourceType::Uav,
            root: RootType::Table,
            table_offset_dwords: 0,
            lower_bound: 0,
            stride: 0,
            dwords: 4,
            user_data: 4,
            slot: 1,
        }],
        io: StageIo::Cs(ComputeIo {
            rsrc2: 5 << 1,
            threads: [threads, 1, 1],
        }),
        code: words.iter().flat_map(|w| w.to_le_bytes()).collect(),
    };
    let p = ir::build(&native.code, native.wave64, native.vgprs).expect("ir::build");
    let st = structure::structure(&p).expect("structure");
    let res = resource::track(&p, &native.layout, native.stage, Some(&st))
        .expect("resource::track");
    let io = io::raise(&p, &native).expect("io::raise");
    Built { native, p, st, res, io }
}

fn validate_dxil(dxil: &[u8]) {
    static LOGGED: std::sync::Once = std::sync::Once::new();
    static VALIDATED: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
    let default = super::validator::Validator::default_path();
    match super::validator::Validator::load(default.as_deref()) {
        Ok(mut v) => {
            let mut copy = dxil.to_vec();
            v.validate(&mut copy).expect("DXIL validation failed");
            let count = VALIDATED.fetch_add(1, std::sync::atomic::Ordering::Relaxed) + 1;
            LOGGED.call_once(|| {
                eprintln!("widen_tests: dxil.dll validator loaded and active (check #{count})");
            });
        }
        Err(err) => {
            assert!(
                !(cfg!(windows) && default.is_some()),
                "dxil.dll exists at {default:?} but Validator::load failed: {err}",
            );
        }
    }
}

fn with_host_wave32<T>(host_wave32: bool, f: impl FnOnce() -> T) -> T {
    struct Restore(Option<bool>);
    impl Drop for Restore {
        fn drop(&mut self) {
            super::lower::TEST_HOST_WAVE32.set(self.0);
        }
    }
    let _restore = Restore(super::lower::TEST_HOST_WAVE32.replace(Some(host_wave32)));
    f()
}

/// Translates `body` in a group of `threads` as [`super::emit`] does, its retries included.
fn emitted(body: &[u32], threads: u32, wave64: bool) -> Result<HostShader, ShaderError> {
    let b = build_fixture(body, threads, wave64);
    let c = empty_container();
    super::WIDENED.set(0);
    let shader = super::emit(&c, &b.native, &b.p, &b.st, &b.io, &b.res)?;
    validate_dxil(&shader.dxil);
    Ok(shader)
}

/// Calls [`super::widen`] directly (`initial_wide = []`).
fn widened(body: &[u32], threads: u32, wave64: bool) -> Result<HostShader, ShaderError> {
    let b = build_fixture(body, threads, wave64);
    let c = empty_container();
    super::WIDENED.set(0);
    let (shader, _) =
        super::widen(&c, &b.native, &b.p, false, Some((&b.st, &b.io, &b.res)))?;
    validate_dxil(&shader.dxil);
    Ok(shader)
}

/// Derives the initial widening set the same way as `emit_forms`.
fn initial_wide(c: &crate::dxbc::Container<'_>, b: &Built) -> Vec<usize> {
    super::lower::take_needs();
    let initial = super::emit_program(c, &b.native, &b.p, &b.st, &b.io, &b.res);
    assert!(
        matches!(
            &initial,
            Err(ShaderError::Unsupported { what, .. }) if *what == super::lower::LANE_MASK
        ),
        "expected LANE_MASK before seeded widen, got {:?}",
        initial.map(|_| "translated"),
    );
    let initial_needs = super::lower::take_needs();
    assert!(!initial_needs.is_empty(), "LANE_MASK produced no initial_needs");
    let initial_wide =
        super::lower::branches_around_of(&b.p, &b.st, &b.res, &initial_needs)
            .unwrap_or_default();
    assert!(!initial_wide.is_empty(), "no branches around initial_needs");
    initial_wide
}

/// Calls [`super::widen_with`] directly with a seeded branch set.
fn widened_seeded(body: &[u32], threads: u32, wave64: bool) -> Result<HostShader, ShaderError> {
    let b = build_fixture(body, threads, wave64);
    let c = empty_container();
    let initial_wide = initial_wide(&c, &b);
    super::WIDENED.set(0);
    let (shader, _) = super::widen_with(
        &c,
        &b.native,
        &b.p,
        false,
        initial_wide,
        Some((&b.st, &b.io, &b.res)),
    )?;
    validate_dxil(&shader.dxil);
    Ok(shader)
}

type Translate = fn(&[u32], u32, bool) -> Result<HostShader, ShaderError>;

const ENTRY_POINTS: [(&str, Translate); 3] =
    [("emit", emitted), ("widen", widened), ("widen_with", widened_seeded)];

/// The test program is the case the retry is for: SCC of a mask operation
/// ([`structure::Structured::scc_some`]) joined behind the per-lane skip.
#[test]
fn the_test_program_joins_an_scc_of_a_mask_operation() {
    let body = scc_after_skip(false, false);
    let p = {
        let mut words = vec![s_mov_b32(5, 0x80)];
        words.extend_from_slice(&s_load_dwordx4(8, 4));
        words.extend_from_slice(&body);
        words.push(S_ENDPGM);
        words.iter().flat_map(|w| w.to_le_bytes()).collect::<Vec<u8>>()
    };
    let p = ir::build(&p, false, 8).expect("ir::build");
    let st = structure::structure(&p).expect("structure");
    assert!(!st.scc_some.is_empty(), "no SCC of a mask operation in the test program");
}

/// In a group of one console wave the retry takes the skip wave-wide and the program
/// translates, a barrier in the region or not (the whole group is the wave, which enters or
/// does not).
#[test]
fn an_scc_join_in_a_group_of_one_wave_is_taken_wave_wide() {
    for host_wave32 in [false, true] {
        with_host_wave32(host_wave32, || {
            for (threads, wave64) in [(32, false), (64, true)] {
                for barrier in [false, true] {
                    let body = scc_after_skip(wave64, barrier);
                    for (entry, translate) in ENTRY_POINTS {
                        let result = translate(&body, threads, wave64);
                        assert_eq!(
                            super::WIDENED.get(),
                            1,
                            "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}, barrier {barrier}",
                        );
                        assert!(
                            result.is_ok(),
                            "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}, barrier {barrier}: {:?}",
                            result.err(),
                        );
                    }
                }
            }
        });
    }
}

/// In a group of several console waves without a barrier in the region each wave takes the
/// skip on its own, as on the console: still taken wave-wide, as before.
#[test]
fn an_scc_join_in_a_group_of_several_waves_without_a_barrier_is_taken_wave_wide() {
    for host_wave32 in [false, true] {
        with_host_wave32(host_wave32, || {
            for (threads, wave64) in [(64, false), (128, false), (128, true)] {
                if super::host_uses_wave32() && wave64 {
                    continue;
                }
                let body = scc_after_skip(wave64, false);
                for (entry, translate) in ENTRY_POINTS {
                    let result = translate(&body, threads, wave64);
                    assert_eq!(
                        super::WIDENED.get(),
                        1,
                        "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}",
                    );
                    assert!(
                        result.is_ok(),
                        "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}: {:?}",
                        result.err(),
                    );
                }
            }
        });
    }
}

/// A barrier after the join, outside the region, in a group of several console waves: every
/// wave reaches it whichever way it went, so the skip is still taken wave-wide.
#[test]
fn an_scc_join_before_a_group_barrier_in_several_waves_is_taken_wave_wide() {
    for host_wave32 in [false, true] {
        with_host_wave32(host_wave32, || {
            for (threads, wave64) in [(64, false), (128, false), (128, true)] {
                if super::host_uses_wave32() && wave64 {
                    continue;
                }
                let mut body = scc_after_skip(wave64, false);
                body.push(S_BARRIER);
                for (entry, translate) in ENTRY_POINTS {
                    let result = translate(&body, threads, wave64);
                    assert_eq!(
                        super::WIDENED.get(),
                        1,
                        "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}",
                    );
                    assert!(
                        result.is_ok(),
                        "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}: {:?}",
                        result.err(),
                    );
                }
            }
        });
    }
}

/// With an `s_barrier` in the region, in a group of several console waves: a wave with no
/// lane in the region would not reach the barrier the others wait at. Not taken wave-wide
/// (both [`super::widen`] and seeded [`super::widen_with`] stop with
/// [`super::BARRIER_IN_WIDE`]); the per-lane form cannot read the SCC either, so the program
/// is refused, not translated into a group barrier only some waves reach.
#[test]
fn an_scc_join_around_a_group_barrier_in_several_waves_is_refused_not_widened() {
    for host_wave32 in [false, true] {
        with_host_wave32(host_wave32, || {
            for (threads, wave64) in [(64, false), (128, false), (128, true)] {
                let body = scc_after_skip(wave64, true);
                let r = emitted(&body, threads, wave64);
                match r {
                    Err(ShaderError::Unsupported { .. }) => {}
                    other => panic!(
                        "host_wave32 {host_wave32}, emit, {threads} threads, wave64 {wave64}: {:?}",
                        other.map(|_| "translated"),
                    ),
                }
                assert_eq!(
                    super::WIDENED.get(),
                    0,
                    "host_wave32 {host_wave32}, emit widened {threads} threads, wave64 {wave64}",
                );

                if !super::host_uses_wave32() || !wave64 {
                    for (entry, translate) in ENTRY_POINTS.into_iter().skip(1) {
                        let result = translate(&body, threads, wave64);
                        assert_eq!(
                            super::WIDENED.get(),
                            0,
                            "host_wave32 {host_wave32}, {entry} widened {threads} threads, wave64 {wave64}",
                        );
                        match result {
                            Err(ShaderError::Unsupported { offset: 0, what })
                                if what == super::BARRIER_IN_WIDE_WHAT => {}
                            other => panic!(
                                "host_wave32 {host_wave32}, {entry}, {threads} threads, wave64 {wave64}: expected BARRIER_IN_WIDE, got {:?}",
                                other.map(|_| "translated"),
                            ),
                        }
                    }
                }
            }
        });
    }
}

#[test]
fn a_group_barrier_in_a_widened_loop_header_is_refused_in_several_waves() {
    for host_wave32 in [false, true] {
        with_host_wave32(host_wave32, || {
            for (wave_threads, wave64) in [(32, false), (64, true)] {
                if host_wave32 && wave64 {
                    continue;
                }
                let body = scc_in_loop(wave64, true);
                let threads = wave_threads * 2;
                let b = build_fixture(&body, threads, wave64);
                let header = b
                    .p
                    .blocks
                    .iter()
                    .position(|block| block.insts.iter().any(|inst| inst.name() == "s_barrier"))
                    .expect("loop header barrier");
                let wide: std::collections::HashSet<_> =
                    initial_wide(&empty_container(), &b).into_iter().collect();
                assert!(wide.contains(&header), "the loop header must be widened");
                assert!(
                    super::barrier_in_wide(&b.p, &b.st, &wide),
                    "the backedge makes the header barrier conditional",
                );

                for (entry, translate) in ENTRY_POINTS {
                    let result = translate(&body, threads, wave64);
                    assert_eq!(super::WIDENED.get(), 0, "{entry} widened a loop header barrier");
                    assert!(
                        matches!(
                            &result,
                            Err(ShaderError::Unsupported { offset, what })
                                if entry == "emit"
                                    || (*offset == 0 && *what == super::BARRIER_IN_WIDE_WHAT)
                        ),
                        "{entry}: expected barrier refusal, got {:?}",
                        result.map(|_| "translated"),
                    );
                }

                let after_loop = scc_in_loop(wave64, false);
                for (body, threads) in [(&body, wave_threads), (&after_loop, threads)] {
                    for (entry, translate) in ENTRY_POINTS {
                        let result = translate(body, threads, wave64);
                        assert!(super::WIDENED.get() >= 1, "{entry} never widened the loop");
                        assert!(
                            result.is_ok(),
                            "{entry}, host_wave32 {host_wave32}, {threads} threads, wave64 {wave64}: {:?}",
                            result.err(),
                        );
                    }
                }
            }
        });
    }
}

#[test]
fn barrier_in_wide_fails_closed_on_indirect_exit_and_out_of_range_wide_index() {
    let body = scc_in_loop(false, true);
    let mut b = build_fixture(&body, 64, false);
    let mut wide = std::collections::HashSet::new();
    // Out-of-range block id in `wide` must not panic.
    wide.insert(b.p.blocks.len() + 99);
    assert!(!super::barrier_in_wide(&b.p, &b.st, &wide));

    // Indirect exit in structured metadata must fail closed (true) when a barrier exists.
    if let Some(exit) = b.st.exits.first_mut() {
        *exit = structure::LaneExit::Indirect;
    }
    wide.clear();
    wide.insert(0);
    assert!(super::barrier_in_wide(&b.p, &b.st, &wide));
}

#[test]
fn barrier_in_wide_catches_backedge_through_post_dominator() {
    // CFG shape from review: d (barrier) -> body/q, body -> q, q -> d or exit.
    // q post-dominates d so branch_regions excludes q from d's region, yet q can
    // branch back to d on the next iteration.
    let body = scc_in_loop(false, true);
    let base = build_fixture(&body, 64, false);
    let barrier_block = base
        .p
        .blocks
        .iter()
        .find(|blk| blk.insts.iter().any(|i| i.name() == "s_barrier"))
        .expect("barrier block")
        .clone();
    let plain_block = base
        .p
        .blocks
        .iter()
        .find(|blk| !blk.insts.iter().any(|i| i.name() == "s_barrier"))
        .expect("plain block")
        .clone();

    let p = ir::Program {
        blocks: vec![barrier_block, plain_block.clone(), plain_block.clone(), plain_block],
        wave64: false,
        vgprs: base.p.vgprs,
        inputs: base.p.inputs.clone(),
    };
    let when = base
        .st
        .exits
        .iter()
        .find_map(|e| match e {
            structure::LaneExit::Branch { when, .. } => Some(when.clone()),
            _ => None,
        })
        .expect("branch condition");
    let mut st = base.st.clone();
    st.exits = vec![
        structure::LaneExit::Branch { when: when.clone(), taken: 1, not_taken: 2 },
        structure::LaneExit::Jump(2),
        structure::LaneExit::Branch { when, taken: 0, not_taken: 3 },
        structure::LaneExit::End,
    ];
    // Verify q=2 is indeed excluded from d=0's branch region.
    let regions = super::lower::branch_regions(&st, true).expect("structured regions");
    let (_, region0) = regions.iter().find(|(b, _)| *b == 0).expect("region for d=0");
    assert!(!region0[2], "post-dominator q=2 must be outside d=0's region");

    let wide: std::collections::HashSet<usize> = [0].into_iter().collect();
    assert!(
        super::barrier_in_wide(&p, &st, &wide),
        "backedge through post-dominator q=2 back to barrier header d=0 must be refused",
    );

    // Negative control: without the backedge from q=2 to d=0, d=0 runs once unconditionally.
    st.exits[2] = structure::LaneExit::Jump(3);
    assert!(
        !super::barrier_in_wide(&p, &st, &wide),
        "acyclic post-dominator q=2 -> exit must not refuse widening",
    );
}
