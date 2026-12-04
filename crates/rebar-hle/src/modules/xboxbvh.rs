//! HLE replacement for `XboxBvhBuilder.dll` when hardware RT-core raytracing
//! is enabled (`REBAR_HW_RT=1`).
//!
//! Instead of loading the Xbox software BVH compute builder DLL and dispatching
//! its ~52 spilled compute shaders, this module intercepts all 12 C++ exports
//! of `XboxBvhBuilder` and forwards BLAS/TLAS prebuild, build, rehydrate, and
//! copy operations directly to `rebar_gpu::hwrt` (native host DXR 1.1).
//!
//! Ported from Leslie-d-a/Rebar-NVIDIA-HWRT 61e389e0; original by
//! dakisback2/Rebar-Nvidia-Linux ecc49d5b (GPL-3.0).

use std::ffi::c_void;

use rebar_gpu::hwrt::{
    XboxBatchedBuildDesc2, XboxBuildDesc, XboxBuildInputs, XboxPostbuildDesc, XboxPrebuildInfo,
};
use rebar_gpu::object::{HRESULT, Object, S_OK};

type This = *const Object;

use crate::{HleExport, HleModule};

/// `XboxBvhBuilder::XboxBvhBuilder(ID3D12Device11*, bool)`.
/// Object size in `XboxBvhBuilder.dll` is 24 bytes (`[usize; 3]`).
/// MSVC x64 constructor ABI returns `this`.
extern "system" fn ctor(
    this: *mut [usize; 3],
    _device: This,
    rehydrate_only: bool,
) -> *mut [usize; 3] {
    if !this.is_null() {
        // SAFETY: title allocates the 24-byte XboxBvhBuilder object.
        unsafe { *this = [0, 0, 0] };
    }
    tracing::info!(
        rehydrate_only,
        "HLE XboxBvhBuilder constructed (hardware DXR 1.1)"
    );
    this
}

/// `XboxBvhBuilder::~XboxBvhBuilder()`.
extern "system" fn dtor(this: *mut [usize; 3]) {
    if !this.is_null() {
        // SAFETY: title's 24-byte XboxBvhBuilder object.
        unsafe { *this = [0, 0, 0] };
    }
}

/// `XboxBvhBuilder::Set64BitMortonCodes(bool)`.
extern "system" fn set_64bit_morton(_this: *mut c_void, _enable: bool) {}

/// `XboxBvhBuilder::GetRaytracingAccelerationStructurePrebuildInfo(...)`.
extern "system" fn get_prebuild_info(
    _this: *mut c_void,
    inputs: *const XboxBuildInputs,
    stream_desc: *const u8,
    out: *mut XboxPrebuildInfo,
) {
    rebar_gpu::hwrt::prebuild_info(inputs, stream_desc, out);
}

/// `XboxBvhBuilder::BuildRaytracingAccelerationStructure(...)`.
extern "system" fn build_single(
    _this: *mut c_void,
    list: This,
    desc: *const XboxBuildDesc,
    num_postbuild: u32,
    postbuild: *const XboxPostbuildDesc,
) {
    rebar_gpu::hwrt::build_single(list, desc, num_postbuild, postbuild);
}

/// `XboxBvhBuilder::BuildRaytracingAccelerationStructureBatched2X(...)`.
extern "system" fn build_batched2(
    _this: *mut c_void,
    list: This,
    num_descs: u32,
    descs: *const XboxBatchedBuildDesc2,
) {
    rebar_gpu::hwrt::build_batched2(list, num_descs, descs);
}

/// `XboxBvhBuilder::CopyRaytracingAccelerationStructure(...)`.
extern "system" fn copy_as(_this: *mut c_void, list: This, dest_va: u64, src_va: u64, mode: u32) {
    rebar_gpu::hwrt::copy_as(list, dest_va, src_va, mode);
}

/// `XboxBvhBuilder::RehydrateRaytracingAccelerationStructureBatched2X(...)`.
extern "system" fn rehydrate_batched2(
    _this: *mut c_void,
    list: This,
    num_descs: u32,
    descs: *const XboxBuildDesc,
    src_vas: *const u64,
) -> HRESULT {
    rebar_gpu::hwrt::rehydrate_batched2(list, num_descs, descs, src_vas)
}

/// `XboxBvhBuilder::RehydrateRaytracingAccelerationStructureBatchedX(...)`.
extern "system" fn rehydrate_batched(
    _this: *mut c_void,
    list: This,
    num_descs: u32,
    descs: *const XboxBuildDesc,
) -> HRESULT {
    rebar_gpu::hwrt::rehydrate_batched2(list, num_descs, descs, std::ptr::null())
}

/// `XboxBvhBuilder::RehydrateRaytracingAccelerationStructureX(...)`.
extern "system" fn rehydrate_cpu(
    _this: *mut c_void,
    _device: This,
    _desc: *const XboxBuildDesc,
) -> HRESULT {
    S_OK
}

/// `XboxBvhBuilder::ValidateRehydrateAccelerationStructureBuildDesc(...)`.
extern "system" fn validate_rehydrate(_this: *mut c_void, _desc: *const XboxBuildDesc) -> HRESULT {
    S_OK
}

/// `XboxBvhBuilder::CpuValidateResultX(...)`.
extern "system" fn cpu_validate(_this: *mut c_void, _list: This, _desc: *const XboxBuildDesc) {}

pub(crate) fn module() -> HleModule {
    HleModule {
        name: "xboxbvh",
        dlls: &["xboxbvhbuilder.dll"],
        exports: vec![
            HleExport {
                name: "??0XboxBvhBuilder@@QEAA@PEAUID3D12Device11@@_N@Z",
                address: ctor as *const () as usize,
            },
            HleExport {
                name: "??1XboxBvhBuilder@@QEAA@XZ",
                address: dtor as *const () as usize,
            },
            HleExport {
                name: "?Set64BitMortonCodes@XboxBvhBuilder@@QEAAX_N@Z",
                address: set_64bit_morton as *const () as usize,
            },
            HleExport {
                name: "?GetRaytracingAccelerationStructurePrebuildInfo@XboxBvhBuilder@@QEAAXPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS@@PEBUD3D12XBOX_XDXR_STREAM_DESC@@PEAUD3D12_RAYTRACING_ACCELERATION_STRUCTURE_PREBUILD_INFO@@@Z",
                address: get_prebuild_info as *const () as usize,
            },
            HleExport {
                name: "?BuildRaytracingAccelerationStructure@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList4@@PEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@IPEBUD3D12_RAYTRACING_ACCELERATION_STRUCTURE_POSTBUILD_INFO_DESC@@@Z",
                address: build_single as *const () as usize,
            },
            HleExport {
                name: "?BuildRaytracingAccelerationStructureBatched2X@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList6@@IPEBUD3D12XBOX_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_BATCHED_DESC2@@@Z",
                address: build_batched2 as *const () as usize,
            },
            HleExport {
                name: "?CopyRaytracingAccelerationStructure@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList4@@_K1W4D3D12_RAYTRACING_ACCELERATION_STRUCTURE_COPY_MODE@@@Z",
                address: copy_as as *const () as usize,
            },
            HleExport {
                name: "?RehydrateRaytracingAccelerationStructureBatched2X@XboxBvhBuilder@@QEAAJPEAUID3D12GraphicsCommandList8@@IPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@PEB_K@Z",
                address: rehydrate_batched2 as *const () as usize,
            },
            HleExport {
                name: "?RehydrateRaytracingAccelerationStructureBatchedX@XboxBvhBuilder@@QEAAJPEAUID3D12GraphicsCommandList8@@IPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z",
                address: rehydrate_batched as *const () as usize,
            },
            HleExport {
                name: "?RehydrateRaytracingAccelerationStructureX@XboxBvhBuilder@@QEAAJPEAUID3D12Device11@@PEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z",
                address: rehydrate_cpu as *const () as usize,
            },
            HleExport {
                name: "?ValidateRehydrateAccelerationStructureBuildDesc@XboxBvhBuilder@@QEAAJPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z",
                address: validate_rehydrate as *const () as usize,
            },
            HleExport {
                name: "?CpuValidateResultX@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList4@@PEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z",
                address: cpu_validate as *const () as usize,
            },
        ],
    }
}

/// Whether the library's builds, copies, rehydrations and validations are skipped
/// (`REBAR_BVH_STUB`; on unless `=0`): only while nothing of ours uses what they
/// make. Not with the title's structure builder (`REBAR_BVH_BUILDER=1`), a census
/// (`REBAR_HW_RT_CENSUS=1`), or hardware ray tracing (`REBAR_HW_RT=1`, whose host
/// structures are built from these calls by the DXR forwarders above).
///
/// With the builder's programs off, the real DLL still records dispatches the GPU
/// drops, and still allocates upload memory for them. Skipping those calls leaves
/// prebuild information alone: the title sizes its memory from that.
pub fn stub() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| {
        let on = std::env::var_os("REBAR_BVH_STUB").is_none_or(|v| v != "0");
        let builder = std::env::var_os("REBAR_BVH_BUILDER").is_some_and(|v| v == "1");
        let census = std::env::var_os("REBAR_HW_RT_CENSUS").is_some_and(|v| v == "1");
        stub_decided(on, builder, census, rebar_gpu::hwrt::requested())
    })
}

/// [`stub`] without the environment. Hardware ray tracing keeps the DXR forwarders.
fn stub_decided(asked: bool, builder: bool, census: bool, hw_rt: bool) -> bool {
    asked && !builder && !census && !hw_rt
}

const STUB_BUILD: &str = "?BuildRaytracingAccelerationStructure@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList4@@PEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@IPEBUD3D12_RAYTRACING_ACCELERATION_STRUCTURE_POSTBUILD_INFO_DESC@@@Z";
const STUB_BATCHED: &str = "?BuildRaytracingAccelerationStructureBatched2X@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList6@@IPEBUD3D12XBOX_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_BATCHED_DESC2@@@Z";
const STUB_COPY: &str = "?CopyRaytracingAccelerationStructure@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList4@@_K1W4D3D12_RAYTRACING_ACCELERATION_STRUCTURE_COPY_MODE@@@Z";
const STUB_PREBUILD: &str = "?GetRaytracingAccelerationStructurePrebuildInfo@XboxBvhBuilder@@QEAAXPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS@@PEBUD3D12XBOX_XDXR_STREAM_DESC@@PEAUD3D12_RAYTRACING_ACCELERATION_STRUCTURE_PREBUILD_INFO@@@Z";
const STUB_REHYDRATE2: &str = "?RehydrateRaytracingAccelerationStructureBatched2X@XboxBvhBuilder@@QEAAJPEAUID3D12GraphicsCommandList8@@IPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@PEB_K@Z";
const STUB_REHYDRATE: &str = "?RehydrateRaytracingAccelerationStructureBatchedX@XboxBvhBuilder@@QEAAJPEAUID3D12GraphicsCommandList8@@IPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z";
const STUB_REHYDRATE_CPU: &str = "?RehydrateRaytracingAccelerationStructureX@XboxBvhBuilder@@QEAAJPEAUID3D12Device11@@PEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z";
const STUB_VALIDATE: &str = "?ValidateRehydrateAccelerationStructureBuildDesc@XboxBvhBuilder@@QEAAJPEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z";
const STUB_CPU_VALIDATE: &str = "?CpuValidateResultX@XboxBvhBuilder@@QEAAXPEAUID3D12GraphicsCommandList4@@PEBUD3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC@@@Z";

/// What a skipped export does instead.
#[derive(Clone, Copy)]
enum StubKind {
    Build,
    Batched,
    Copy,
    Rehydrate,
    Nothing,
    Valid,
}

/// The exports skipped with [`stub`]: those that make or change a structure.
/// Prebuild information is not here; the title sizes its memory from it.
fn stub_kind(name: &str) -> Option<StubKind> {
    // Prebuild information stays with the real DLL: the title sizes memory from it.
    if name == STUB_PREBUILD {
        return None;
    }
    match name {
        STUB_BUILD => Some(StubKind::Build),
        STUB_BATCHED => Some(StubKind::Batched),
        STUB_COPY => Some(StubKind::Copy),
        STUB_REHYDRATE2 | STUB_REHYDRATE | STUB_REHYDRATE_CPU => Some(StubKind::Rehydrate),
        STUB_CPU_VALIDATE => Some(StubKind::Nothing),
        STUB_VALIDATE => Some(StubKind::Valid),
        _ => None,
    }
}

/// Our function for a skipped export, if `name` is one. `None` for prebuild.
fn stub_for(name: &str) -> Option<usize> {
    let kind = stub_kind(name)?;
    let ours = match kind {
        StubKind::Build => stub_build as *const () as usize,
        StubKind::Batched => stub_batched as *const () as usize,
        StubKind::Copy => stub_copy as *const () as usize,
        StubKind::Rehydrate => stub_rehydrate as *const () as usize,
        StubKind::Nothing => stub_nothing as *const () as usize,
        StubKind::Valid => stub_valid as *const () as usize,
    };
    tracing::info!(
        name,
        "acceleration-structure builder: skipped (REBAR_BVH_STUB=1; its structures are not used)"
    );
    Some(ours)
}

/// The address to bind instead of the real DLL's export, when [`stub`] is on
/// and `name` is a build, copy, rehydrate, or validation. Prebuild stays with
/// the real DLL. Never replaces the DXR forwarders: [`stub`] is off when
/// `REBAR_HW_RT=1`.
pub fn stub_bind(name: &str) -> Option<usize> {
    if !stub() {
        return None;
    }
    stub_for(name)
}

use std::sync::atomic::{AtomicU64, Ordering::Relaxed};

/// Calls skipped since the start: builds, copies, rehydrations, validations.
static SKIPPED: [AtomicU64; 4] = [const { AtomicU64::new(0) }; 4];

/// The first call of a kind skipped is logged, then one in every 65,536.
fn skip(kind: usize) -> Option<u64> {
    let n = SKIPPED[kind].fetch_add(1, Relaxed) + 1;
    (n == 1 || n.is_multiple_of(65536)).then_some(n)
}

extern "system" fn stub_build(
    _this: *mut c_void,
    _list: *mut c_void,
    _desc: *const u8,
    posts: u32,
    _post: *const c_void,
) {
    static ASKED: std::sync::Once = std::sync::Once::new();
    if posts > 0 {
        ASKED.call_once(|| {
            tracing::warn!(
                posts,
                "acceleration-structure builder: a skipped build asked for post-build information, which is left unwritten (REBAR_BVH_STUB; once a run)"
            );
        });
    }
    if let Some(n) = skip(0) {
        tracing::info!(
            n,
            "acceleration-structure builder: builds skipped (REBAR_BVH_STUB)"
        );
    }
}

extern "system" fn stub_batched(
    _this: *mut c_void,
    _list: *mut c_void,
    _count: u32,
    _descs: *const c_void,
) {
    if let Some(n) = skip(0) {
        tracing::info!(
            n,
            "acceleration-structure builder: builds skipped (REBAR_BVH_STUB)"
        );
    }
}

extern "system" fn stub_copy(
    _this: *mut c_void,
    _list: *mut c_void,
    dest: u64,
    source: u64,
    mode: u32,
) {
    static ASKED: std::sync::Once = std::sync::Once::new();
    ASKED.call_once(|| {
        tracing::warn!(
            dest = format_args!("{dest:#x}"),
            source = format_args!("{source:#x}"),
            mode,
            "acceleration-structure builder: a copy of a skipped build copies nothing (REBAR_BVH_STUB; once a run)"
        );
    });
    if let Some(n) = skip(1) {
        tracing::info!(
            n,
            "acceleration-structure builder: copies skipped (REBAR_BVH_STUB)"
        );
    }
}

extern "system" fn stub_rehydrate(
    _this: *mut c_void,
    _a: *mut c_void,
    _b: u64,
    _c: *const c_void,
    _d: *const c_void,
) -> HRESULT {
    if let Some(n) = skip(2) {
        tracing::info!(
            n,
            "acceleration-structure builder: rehydrations skipped (REBAR_BVH_STUB)"
        );
    }
    S_OK
}

extern "system" fn stub_nothing(_this: *mut c_void, _list: *mut c_void, _desc: *const c_void) {
    if let Some(n) = skip(3) {
        tracing::info!(
            n,
            "acceleration-structure builder: validations skipped (REBAR_BVH_STUB)"
        );
    }
}

extern "system" fn stub_valid(_this: *mut c_void, _desc: *const c_void) -> HRESULT {
    if let Some(n) = skip(3) {
        tracing::info!(
            n,
            "acceleration-structure builder: validations skipped (REBAR_BVH_STUB)"
        );
    }
    S_OK
}

#[cfg(test)]
mod stub_tests {
    use super::{STUB_BUILD, STUB_PREBUILD, stub_decided, stub_kind};

    #[test]
    fn stub_is_off_when_hardware_ray_tracing_or_the_builder_is_on() {
        assert!(!stub_decided(false, false, false, false));
        assert!(stub_decided(true, false, false, false));
        assert!(!stub_decided(true, true, false, false), "builder");
        assert!(!stub_decided(true, false, true, false), "census");
        assert!(
            !stub_decided(true, false, false, true),
            "hardware ray tracing"
        );
    }

    #[test]
    fn prebuild_is_not_stubbed() {
        assert!(stub_kind(STUB_BUILD).is_some());
        assert!(stub_kind(STUB_PREBUILD).is_none());
    }
}
