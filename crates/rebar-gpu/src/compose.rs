//! Presented planes as one image: the console's display shows each plane's
//! source rectangle scaled into its place on the screen, and puts the
//! second (the interface) over the first (the scene). The game presents two
//! planes on Series S; a title with a dynamic resolution presents part of
//! its texture (`D3D12XBOX_PRESENT_PLANE_PARAMETERS::pSrcViewRects`).

use windows::Win32::Graphics::Direct3D::ID3DBlob;
use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::Graphics::Dxgi::Common::*;
use windows::core::{PCSTR, s};

use crate::host::Host;

/// Display-space lift of dark scene pixels, before the interface is blended.
/// Zero preserves the title's output; the largest accepted lift is 0.3.
pub(crate) fn shadow_lift() -> f32 {
    std::env::var("REBAR_SHADOW_LIFT")
        .ok()
        .and_then(|s| s.parse::<f32>().ok())
        .filter(|v| v.is_finite())
        .unwrap_or(0.0)
        .clamp(0.0, 0.3)
}

/// Where a plane is shown: its source rectangle (pixels of its texture,
/// left, top, right, bottom; `None`: all of it) and its place on the screen
/// (fractions of it, the same order; `None`: all of it), as
/// `pSrcViewRects` and `pDestPlacementBase` give them.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub(crate) struct Placement {
    pub source: Option<[i32; 4]>,
    pub dest: Option<[f32; 4]>,
}

impl Placement {
    pub const WHOLE: Placement = Placement {
        source: None,
        dest: None,
    };

    /// The texture shown whole over the whole screen.
    pub(crate) fn is_whole(&self, width: u64, height: u32) -> bool {
        self.uv(width, height) == [0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0]
    }

    /// The shader's constants: the source as texture coordinates, then the
    /// place on the screen.
    pub(crate) fn uv(&self, width: u64, height: u32) -> [f32; 8] {
        let [w, h] = [width as f32, height as f32];
        let source = self.source.map_or([0.0, 0.0, 1.0, 1.0], |[l, t, r, b]| {
            [l as f32 / w, t as f32 / h, r as f32 / w, b as f32 / h]
        });
        let dest = self.dest.unwrap_or([0.0, 0.0, 1.0, 1.0]);
        [
            source[0], source[1], source[2], source[3], dest[0], dest[1], dest[2], dest[3],
        ]
    }
}

/// How much of an output a picture of `source` fills without stretching:
/// `[width, height]` as fractions of the output, the rest left as bars.
pub(crate) fn fit_span(source: (u32, u32), output: (u32, u32)) -> [f32; 2] {
    let (source_width, source_height) = (source.0 as f32, source.1 as f32);
    let (output_width, output_height) = (output.0 as f32, output.1 as f32);
    if source_height == 0.0 || output_height == 0.0 {
        return [1.0, 1.0];
    }
    let source_aspect = source_width / source_height;
    let output_aspect = output_width / output_height;
    if source_aspect > output_aspect {
        [1.0, output_aspect / source_aspect]
    } else {
        [source_aspect / output_aspect, 1.0]
    }
}

/// Where a picture fitted by `span` lies in an output of `size`: top, left,
/// width, height in pixels. Used by the fit tests; the present path places
/// the same span as screen fractions ([`placement_for_span`]).
#[cfg(test)]
pub(crate) fn fit_rect(span: [f32; 2], (width, height): (u32, u32)) -> [u32; 4] {
    let w = ((span[0] * width as f32).round() as u32).min(width);
    let h = ((span[1] * height as f32).round() as u32).min(height);
    [(height - h) / 2, (width - w) / 2, w, h]
}

/// [`fit_span`] as a screen placement: the picture centred, bars outside it.
/// A span of the whole output is [`Placement::WHOLE`].
pub(crate) fn placement_for_span(span: [f32; 2]) -> Placement {
    let [sx, sy] = span;
    if (sx - 1.0).abs() <= f32::EPSILON && (sy - 1.0).abs() <= f32::EPSILON {
        return Placement::WHOLE;
    }
    let (left, top) = ((1.0 - sx) * 0.5, (1.0 - sy) * 0.5);
    Placement {
        source: None,
        dest: Some([left, top, left + sx, top + sy]),
    }
}

/// Whether a picture of `source` fills `output` without bars: their shapes
/// within 0.5 % (a desktop scaled by 175 % is 2194×1234 to a process that is
/// not DPI aware, and 1366×768 is sold as 16:9).
pub(crate) fn same_shape(source: (u32, u32), output: (u32, u32)) -> bool {
    if source.1 == 0 || output.1 == 0 {
        return true;
    }
    let ratio =
        (f64::from(source.0) / f64::from(source.1)) / (f64::from(output.0) / f64::from(output.1));
    (ratio - 1.0).abs() <= 0.005
}

/// Buffer and fit-shape for a picture of `source` on a monitor this process
/// sees as `monitor` whose mode in pixels is `mode`. `None` when the swap
/// chain can show the picture as it is (the mode's shape, and no larger).
pub(crate) fn fit_decision(
    source: (u32, u32),
    monitor: (u32, u32),
    mode: (u32, u32),
) -> Option<((u32, u32), (u32, u32))> {
    let larger = source.0 > mode.0 || source.1 > mode.1;
    (!same_shape(source, mode) || larger).then_some((monitor, mode))
}

/// Whether fullscreen fit is on. `fullscreen` is `REBAR_FULLSCREEN` (`1`
/// letterboxes; `stretch` fills). `fit_bars` / `fullscreen_bars` of `0` turn
/// the bars off. Ultrawide (`REBAR_NATIVE_ULTRAWIDE=1` after the patches
/// apply, or the same request as `REBAR_NATIVE_WIDE`) and FSR frame
/// generation stretch, and a forced `REBAR_FULLSCREEN_RES` keeps the window
/// path. The window module
/// ([`crate::fullscreen_fit_wanted`]) uses this same predicate so the
/// fullscreen window fills the monitor the swap chain is sized to.
pub fn fullscreen_fit_wanted(
    fullscreen: Option<&str>,
    fit_bars: Option<&str>,
    fullscreen_bars: Option<&str>,
    native_wide: Option<&str>,
    fsr_framegen: Option<&str>,
    fullscreen_res_set: bool,
) -> bool {
    if fullscreen_res_set || fullscreen != Some("1") {
        return false;
    }
    if fit_bars == Some("0") || fullscreen_bars == Some("0") {
        return false;
    }
    if native_wide == Some("1") {
        return false;
    }
    !matches!(fsr_framegen, Some("1") | Some("4"))
}

/// Picture sizes the title still asks for when it has not taken a wide
/// output: the 1440p target, the Series X 4K mode, and 1080p. A window or a
/// present at one of these is the 2560-wide seam under a 3440 settings size.
const HOST_PICTURES: [(u32, u32); 3] = [(2560, 1440), (3840, 2160), (1920, 1080)];

fn parse_output_pair(value: Option<&str>) -> Option<(u32, u32)> {
    let (w, h) = value?.trim().split_once(['x', 'X'])?;
    let (w, h) = (w.trim().parse::<u32>().ok()?, h.trim().parse::<u32>().ok()?);
    (w >= 320 && h >= 200).then_some((w, h))
}

/// `REBAR_OUTPUT_SIZE` while `REBAR_NATIVE_ULTRAWIDE=1`. Missing or unreadable
/// size is 3440x1440, the retail ultrawide output. `None` when ultrawide is
/// not on, so a bare wide settings size does not resize the window.
pub fn ultrawide_output_from(ultrawide: Option<&str>, output: Option<&str>) -> Option<(u32, u32)> {
    if ultrawide.map(str::trim) != Some("1") {
        return None;
    }
    Some(parse_output_pair(output).unwrap_or((3440, 1440)))
}

/// Swap-chain size when ultrawide is on and the presented picture is still a
/// 16:9 [`HOST_PICTURES`] size. `None` when the picture is already `output`
/// (copied as it is) or is not one of those sizes.
pub fn ultrawide_swapchain(source: (u32, u32), output: Option<(u32, u32)>) -> Option<(u32, u32)> {
    let output = output?;
    if source == output {
        return None;
    }
    HOST_PICTURES.contains(&source).then_some(output)
}

/// Top-level window size. A 16:9 picture the title asked for becomes the
/// ultrawide output, so the client is not left at 2560 while settings say
/// 3440. Child windows and any other size stay as asked.
pub fn ultrawide_client(
    top_level: bool,
    width: i32,
    height: i32,
    output: Option<(u32, u32)>,
) -> (i32, i32) {
    let Some((ow, oh)) = output.filter(|_| top_level) else {
        return (width, height);
    };
    let (Some(ow), Some(oh)) = (i32::try_from(ow).ok(), i32::try_from(oh).ok()) else {
        return (width, height);
    };
    if ow < 320 || oh < 200 {
        return (width, height);
    }
    let asked = (u32::try_from(width).ok(), u32::try_from(height).ok());
    if let (Some(w), Some(h)) = asked
        && HOST_PICTURES.contains(&(w, h))
    {
        (ow, oh)
    } else {
        (width, height)
    }
}

/// Root constants: each plane's source and place (8 each), whether there
/// is a second plane, the shadow lift, whether the output is HDR10 (PQ),
/// then the interface's paper white.
const CONSTANTS: u32 = 20;

pub(crate) const SOURCE: &str = crate::shader_sources::COMPOSE;

/// Whether the composer's clamp keeps a NaN from coming out black
/// (`REBAR_COMPOSE_NAN=0`: plain `saturate`, as before).
fn clean() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("REBAR_COMPOSE_NAN").is_none_or(|v| v != "0"))
}

pub(crate) struct Composer {
    root: ID3D12RootSignature,
    pso: ID3D12PipelineState,
    views: Vec<ID3D12DescriptorHeap>,
    step: u32,
    format: DXGI_FORMAT,
}
// SAFETY: D3D12 objects are free-threaded.
unsafe impl Send for Composer {}
// SAFETY: as above.
unsafe impl Sync for Composer {}

fn compile(entry: PCSTR, target: PCSTR) -> windows::core::Result<ID3DBlob> {
    let source = format!("#define CLEAN {}\n{SOURCE}", u8::from(clean()));
    // The system's compiler, then DXC (`crate::hlsl::compile_for`).
    // SAFETY: both are NUL-terminated literals of our own.
    let (entry, target) = unsafe {
        (
            entry.to_string().unwrap_or_default(),
            target.to_string().unwrap_or_default(),
        )
    };
    crate::hlsl::blob(&crate::hlsl::compile_for(
        "compose", &source, &entry, &target,
    )?)
}

impl Composer {
    pub(crate) fn new(host: &Host, format: DXGI_FORMAT) -> windows::core::Result<Self> {
        Self::for_device(&host.device, format)
    }

    /// Draws the first plane alone into a swap chain of `format`: for a
    /// plane no swap chain can be copied from (the packed float formats).
    /// [`Composer::record`] is given that plane twice; the second is unread.
    pub(crate) fn single(host: &Host, format: DXGI_FORMAT) -> windows::core::Result<Self> {
        Self::with_entry(&host.device, format, s!("ps_single"))
    }

    /// The back buffer format its pipeline draws into.
    pub(crate) fn format(&self) -> DXGI_FORMAT {
        self.format
    }

    fn for_device(device: &ID3D12Device, format: DXGI_FORMAT) -> windows::core::Result<Self> {
        Self::with_entry(device, format, s!("ps"))
    }

    fn with_entry(
        device: &ID3D12Device,
        format: DXGI_FORMAT,
        entry: PCSTR,
    ) -> windows::core::Result<Self> {
        let (vs, ps) = (
            compile(s!("vs"), s!("vs_5_1"))?,
            compile(entry, s!("ps_5_1"))?,
        );
        // SAFETY: the blobs' own bytes, alive through the calls.
        unsafe {
            let bytes = |b: &ID3DBlob| {
                std::slice::from_raw_parts(b.GetBufferPointer().cast::<u8>(), b.GetBufferSize())
            };
            crate::pipeline::samplers::know_own(device, bytes(&vs));
            let root: ID3D12RootSignature = device.CreateRootSignature(0, bytes(&vs))?;
            let code = |b: &ID3DBlob| D3D12_SHADER_BYTECODE {
                pShaderBytecode: b.GetBufferPointer(),
                BytecodeLength: b.GetBufferSize(),
            };
            let mut desc = D3D12_GRAPHICS_PIPELINE_STATE_DESC {
                pRootSignature: std::mem::transmute_copy(&root),
                VS: code(&vs),
                PS: code(&ps),
                SampleMask: u32::MAX,
                RasterizerState: D3D12_RASTERIZER_DESC {
                    FillMode: D3D12_FILL_MODE_SOLID,
                    CullMode: D3D12_CULL_MODE_NONE,
                    ..Default::default()
                },
                PrimitiveTopologyType: D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE,
                NumRenderTargets: 1,
                SampleDesc: DXGI_SAMPLE_DESC {
                    Count: 1,
                    Quality: 0,
                },
                ..Default::default()
            };
            desc.RTVFormats[0] = format;
            desc.BlendState.RenderTarget[0].RenderTargetWriteMask =
                D3D12_COLOR_WRITE_ENABLE_ALL.0 as u8;
            let pso = device.CreateGraphicsPipelineState(&desc)?;
            Ok(Composer {
                root,
                pso,
                views: Vec::new(),
                step: device
                    .GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV),
                format,
            })
        }
    }

    /// Each presenter command-list slot owns its own pair of SRVs. The swap
    /// chain may have several outstanding presents; the slot is selected by
    /// the completion fence, and its descriptors are only overwritten on reuse.
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn record(
        &mut self,
        host: &Host,
        slot: usize,
        list: &ID3D12GraphicsCommandList,
        base: (&ID3D12Resource, DXGI_FORMAT, Placement),
        overlay: Option<(&ID3D12Resource, DXGI_FORMAT, Placement)>,
        back: &ID3D12Resource,
        (width, height): (u32, u32),
    ) -> windows::core::Result<()> {
        let mut constants = [0u32; CONSTANTS as usize];
        let planes = [Some(base), overlay];
        for (i, plane) in planes.iter().enumerate() {
            let Some((resource, _, placement)) = plane else {
                continue;
            };
            // SAFETY: a live resource.
            let desc = unsafe { resource.GetDesc() };
            for (k, v) in placement
                .uv(desc.Width, desc.Height)
                .into_iter()
                .enumerate()
            {
                constants[i * 8 + k] = v.to_bits();
            }
        }
        constants[16] = u32::from(overlay.is_some());
        constants[17] = shadow_lift().to_bits();
        constants[18] =
            u32::from(self.format == DXGI_FORMAT_R10G10B10A2_UNORM && crate::host::hdr_active());
        constants[19] = crate::host::paper_white().to_bits();
        while self.views.len() <= slot {
            let heap = unsafe {
                host.device
                    .CreateDescriptorHeap(&D3D12_DESCRIPTOR_HEAP_DESC {
                        Type: D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,
                        NumDescriptors: 2,
                        Flags: D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE,
                        NodeMask: 0,
                    })?
            };
            crate::cardledger::descriptors(&heap);
            self.views.push(heap);
        }
        let views = &self.views[slot];
        // SAFETY: an open list; the views are made in slots no frame in flight
        // reads; live textures.
        unsafe {
            let (cpu, gpu) = (
                views.GetCPUDescriptorHandleForHeapStart(),
                views.GetGPUDescriptorHandleForHeapStart(),
            );
            for (i, plane) in planes.iter().enumerate() {
                let at = D3D12_CPU_DESCRIPTOR_HANDLE {
                    ptr: cpu.ptr + (i * self.step as usize),
                };
                // No second plane: an empty view (the shader does not read it).
                let (resource, format) =
                    plane.map_or((None, DXGI_FORMAT_R8G8B8A8_UNORM), |(r, f, _)| (Some(r), f));
                let desc = D3D12_SHADER_RESOURCE_VIEW_DESC {
                    Format: format,
                    ViewDimension: D3D12_SRV_DIMENSION_TEXTURE2D,
                    Shader4ComponentMapping: D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING,
                    Anonymous: D3D12_SHADER_RESOURCE_VIEW_DESC_0 {
                        Texture2D: D3D12_TEX2D_SRV {
                            MipLevels: 1,
                            ..Default::default()
                        },
                    },
                };
                crate::host::settle();
                host.device
                    .CreateShaderResourceView(resource, Some(&desc), at);
            }
            let rtv = host.rtv(Some(back), None);
            list.OMSetRenderTargets(1, Some(&rtv), false, None);
            list.SetDescriptorHeaps(&[Some(views.clone())]);
            list.SetGraphicsRootSignature(&self.root);
            list.SetPipelineState(&self.pso);
            list.SetGraphicsRoot32BitConstants(0, CONSTANTS, constants.as_ptr().cast(), 0);
            list.SetGraphicsRootDescriptorTable(1, gpu);
            list.IASetPrimitiveTopology(
                windows::Win32::Graphics::Direct3D::D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST,
            );
            list.RSSetViewports(&[D3D12_VIEWPORT {
                Width: width as f32,
                Height: height as f32,
                MaxDepth: 1.0,
                ..Default::default()
            }]);
            list.RSSetScissorRects(&[windows::Win32::Foundation::RECT {
                left: 0,
                top: 0,
                right: width as i32,
                bottom: height as i32,
            }]);
            list.DrawInstanced(3, 1, 0, 0);
        }
        Ok(())
    }
}

/// Select a legal float-sampled view of a display plane, preserving a typed
/// resource's format. Typeless resources use the corresponding display type.
/// sRGB planes are read as plain UNORM: the bytes go to the screen as they
/// are, as a one-plane present's copy does, not decoded to linear first.
pub(crate) fn view(d: &D3D12_RESOURCE_DESC) -> Option<DXGI_FORMAT> {
    if d.Dimension != D3D12_RESOURCE_DIMENSION_TEXTURE2D
        || d.DepthOrArraySize != 1
        || d.SampleDesc.Count != 1
        || d.Flags.contains(D3D12_RESOURCE_FLAG_DENY_SHADER_RESOURCE)
    {
        return None;
    }
    match d.Format.0 {
        9 => Some(DXGI_FORMAT_R16G16B16A16_FLOAT),
        23 => Some(DXGI_FORMAT_R10G10B10A2_UNORM),
        27 | 29 => Some(DXGI_FORMAT_R8G8B8A8_UNORM),
        90 | 91 => Some(DXGI_FORMAT_B8G8R8A8_UNORM),
        92 | 93 => Some(DXGI_FORMAT_B8G8R8X8_UNORM),
        10 | 11 | 13 | 24 | 26 | 28 | 31 | 67 | 87 | 88 => Some(d.Format),
        _ => None,
    }
}

#[cfg(all(test, feature = "diagnostics"))]
mod tests {
    use super::*;

    #[test]
    fn shadow_lift_preserves_highlights_and_opaque_ui_on_warp() {
        use crate::indirect::tests::WarpHarness;
        // Black, dark gray, a bright neutral, a saturated highlight, opaque
        // phone/UI, and a translucent overlay over black, respectively.
        let scenes = [
            [0.0; 4],
            [0.1, 0.1, 0.1, 1.0],
            [0.8, 0.8, 0.8, 1.0],
            [0.8, 0.0, 0.0, 1.0],
            [0.0; 4],
            [0.0; 4],
        ];
        let overlays = [
            [0.0; 4],
            [0.0; 4],
            [0.0; 4],
            [0.0; 4],
            [0.1, 0.2, 0.3, 1.0],
            [0.0, 0.25, 0.0, 0.5],
        ];
        for lift in [0.0f32, 0.03, 0.12, 0.3] {
            let mut gpu = WarpHarness::new().expect("a D3D12 WARP adapter");
            let format = DXGI_FORMAT_R8G8B8A8_UNORM;
            let composer = Composer::for_device(&gpu.device, format).unwrap();
            let (readback, mapped, _) = gpu.shared_buffer(256);
            // SAFETY: every resource and descriptor remains alive until the
            // harness fence completes; all transitions and view formats agree.
            unsafe {
                let texture = || {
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
                                Width: 6,
                                Height: 1,
                                DepthOrArraySize: 1,
                                MipLevels: 1,
                                Format: format,
                                SampleDesc: DXGI_SAMPLE_DESC {
                                    Count: 1,
                                    Quality: 0,
                                },
                                Flags: D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET,
                                ..Default::default()
                            },
                            D3D12_RESOURCE_STATE_RENDER_TARGET,
                            None,
                            &mut texture,
                        )
                        .unwrap();
                    texture.unwrap()
                };
                let base: ID3D12Resource = texture();
                let overlay = texture();
                let output = texture();
                let rtvs: ID3D12DescriptorHeap = gpu
                    .device
                    .CreateDescriptorHeap(&D3D12_DESCRIPTOR_HEAP_DESC {
                        Type: D3D12_DESCRIPTOR_HEAP_TYPE_RTV,
                        NumDescriptors: 3,
                        ..Default::default()
                    })
                    .unwrap();
                let views: ID3D12DescriptorHeap = gpu
                    .device
                    .CreateDescriptorHeap(&D3D12_DESCRIPTOR_HEAP_DESC {
                        Type: D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,
                        NumDescriptors: 2,
                        Flags: D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE,
                        ..Default::default()
                    })
                    .unwrap();
                let rtv_step = gpu
                    .device
                    .GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_RTV)
                    as usize;
                let rtv = |i| D3D12_CPU_DESCRIPTOR_HANDLE {
                    ptr: rtvs.GetCPUDescriptorHandleForHeapStart().ptr + i * rtv_step,
                };
                let l = &gpu.list;
                for (i, resource) in [&base, &overlay, &output].iter().enumerate() {
                    gpu.device.CreateRenderTargetView(*resource, None, rtv(i));
                }
                for (i, colors) in [&scenes, &overlays].iter().enumerate() {
                    for (x, color) in colors.iter().enumerate() {
                        l.ClearRenderTargetView(
                            rtv(i),
                            color,
                            Some(&[windows::Win32::Foundation::RECT {
                                left: x as i32,
                                right: x as i32 + 1,
                                top: 0,
                                bottom: 1,
                            }]),
                        );
                    }
                }
                let srv_step = gpu
                    .device
                    .GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV)
                    as usize;
                for (i, resource) in [&base, &overlay].iter().enumerate() {
                    gpu.device.CreateShaderResourceView(
                        *resource,
                        None,
                        D3D12_CPU_DESCRIPTOR_HANDLE {
                            ptr: views.GetCPUDescriptorHandleForHeapStart().ptr + i * srv_step,
                        },
                    );
                }
                crate::barstat::rb(
                    l,
                    &[
                        crate::host::transition(
                            &base,
                            D3D12_RESOURCE_STATE_RENDER_TARGET,
                            D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,
                        ),
                        crate::host::transition(
                            &overlay,
                            D3D12_RESOURCE_STATE_RENDER_TARGET,
                            D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,
                        ),
                    ],
                );
                l.OMSetRenderTargets(1, Some(&rtv(2)), false, None);
                l.SetDescriptorHeaps(&[Some(views.clone())]);
                l.SetGraphicsRootSignature(&composer.root);
                l.SetPipelineState(&composer.pso);
                // Both planes whole over the whole screen, then the lift.
                let mut constants = [0u32; CONSTANTS as usize];
                for (i, v) in Placement::WHOLE
                    .uv(1, 1)
                    .into_iter()
                    .cycle()
                    .take(16)
                    .enumerate()
                {
                    constants[i] = v.to_bits();
                }
                constants[16] = 1;
                constants[17] = lift.to_bits();
                l.SetGraphicsRoot32BitConstants(0, CONSTANTS, constants.as_ptr().cast(), 0);
                l.SetGraphicsRootDescriptorTable(1, views.GetGPUDescriptorHandleForHeapStart());
                l.IASetPrimitiveTopology(
                    windows::Win32::Graphics::Direct3D::D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST,
                );
                l.RSSetViewports(&[D3D12_VIEWPORT {
                    Width: 6.0,
                    Height: 1.0,
                    MaxDepth: 1.0,
                    ..Default::default()
                }]);
                l.RSSetScissorRects(&[windows::Win32::Foundation::RECT {
                    left: 0,
                    right: 6,
                    top: 0,
                    bottom: 1,
                }]);
                l.DrawInstanced(3, 1, 0, 0);
                crate::barstat::rb(
                    l,
                    &[crate::host::transition(
                        &output,
                        D3D12_RESOURCE_STATE_RENDER_TARGET,
                        D3D12_RESOURCE_STATE_COPY_SOURCE,
                    )],
                );
                let destination = D3D12_TEXTURE_COPY_LOCATION {
                    pResource: std::mem::transmute_copy(&readback),
                    Type: D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
                    Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                        PlacedFootprint: D3D12_PLACED_SUBRESOURCE_FOOTPRINT {
                            Offset: 0,
                            Footprint: D3D12_SUBRESOURCE_FOOTPRINT {
                                Format: format,
                                Width: 6,
                                Height: 1,
                                Depth: 1,
                                RowPitch: 256,
                            },
                        },
                    },
                };
                let source = D3D12_TEXTURE_COPY_LOCATION {
                    pResource: std::mem::transmute_copy(&output),
                    Type: D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX,
                    Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                        SubresourceIndex: 0,
                    },
                };
                l.CopyTextureRegion(&destination, 0, 0, 0, &source, None);
                gpu.submit_and_wait();
                let actual = std::slice::from_raw_parts(mapped, 24);
                // Render-target clears quantize the input before composition.
                let quantize = |v: f32| (v * 255.0).round() / 255.0;
                for x in 0..6 {
                    let s = scenes[x].map(quantize);
                    let o = overlays[x].map(quantize);
                    let dark = (1.0 - 2.0 * s[0].max(s[1]).max(s[2])).clamp(0.0, 1.0);
                    for channel in 0..4 {
                        let expected = if channel == 3 {
                            255
                        } else {
                            ((o[channel] + (s[channel] + lift * dark * dark) * (1.0 - o[3]))
                                .clamp(0.0, 1.0)
                                * 255.0)
                                .round() as u8
                        };
                        assert!(
                            actual[x * 4 + channel].abs_diff(expected) <= 1,
                            "lift={lift}, pixel={x}, channel={channel}: {actual:?}, expected {expected}"
                        );
                    }
                }
                eprintln!("shadow lift {lift}: WARP RGBA {actual:?}");
            }
        }
    }

    #[test]
    fn composes_scaled_premultiplied_plane_on_gpu() {
        check_composite(DXGI_FORMAT_R8G8B8A8_UNORM);
    }

    #[test]
    fn composes_bgrx_scene_with_rgba_overlay() {
        check_composite(DXGI_FORMAT_B8G8R8X8_UNORM);
    }

    #[test]
    fn bgrx_plane_selects_a_typed_view() {
        for (storage, expected) in [
            (DXGI_FORMAT_B8G8R8X8_TYPELESS, DXGI_FORMAT_B8G8R8X8_UNORM),
            (DXGI_FORMAT_B8G8R8X8_UNORM, DXGI_FORMAT_B8G8R8X8_UNORM),
            (
                DXGI_FORMAT_B8G8R8X8_UNORM_SRGB,
                DXGI_FORMAT_B8G8R8X8_UNORM_SRGB,
            ),
        ] {
            let desc = D3D12_RESOURCE_DESC {
                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                DepthOrArraySize: 1,
                SampleDesc: DXGI_SAMPLE_DESC {
                    Count: 1,
                    Quality: 0,
                },
                Format: storage,
                ..Default::default()
            };
            assert_eq!(view(&desc), Some(expected));
        }
    }

    fn check_composite(base_format: DXGI_FORMAT) {
        let Some(host) = crate::host::host() else {
            eprintln!("skipping display-plane readback: no D3D12 device");
            return;
        };
        let format = DXGI_FORMAT_R8G8B8A8_UNORM;
        let mut compositor = Composer::new(host, format).unwrap();
        let list = host.new_list().unwrap();
        let texture = |width: u64, format: DXGI_FORMAT| -> ID3D12Resource {
            let mut resource = None;
            let desc = D3D12_RESOURCE_DESC {
                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                Width: width,
                Height: 1,
                DepthOrArraySize: 1,
                MipLevels: 1,
                Format: format,
                SampleDesc: DXGI_SAMPLE_DESC {
                    Count: 1,
                    Quality: 0,
                },
                Flags: D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET,
                ..Default::default()
            };
            unsafe {
                host.device
                    .CreateCommittedResource(
                        &D3D12_HEAP_PROPERTIES {
                            Type: D3D12_HEAP_TYPE_DEFAULT,
                            ..Default::default()
                        },
                        D3D12_HEAP_FLAG_NONE,
                        &desc,
                        D3D12_RESOURCE_STATE_RENDER_TARGET,
                        None,
                        &mut resource,
                    )
                    .unwrap()
            };
            resource.unwrap()
        };
        // A half-red base at one resolution. The overlay at output resolution
        // contains transparent, half-opaque green and fully opaque blue pixels.
        let base = texture(1, base_format);
        let overlay = texture(3, format);
        let output = texture(3, format);
        let target = D3D12_RESOURCE_STATE_RENDER_TARGET;
        let read = D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE;
        let cmds = &list.list;
        unsafe {
            cmds.ClearRenderTargetView(host.rtv(Some(&base), None), &[0.5, 0.0, 0.0, 1.0], None);
            let overlay_rtv = host.rtv(Some(&overlay), None);
            let colors = [
                [0.0, 0.0, 0.0, 0.0],
                [0.0, 0.5, 0.0, 0.5],
                [0.0, 0.0, 1.0, 1.0],
            ];
            for (i, color) in colors.iter().enumerate() {
                let rect = windows::Win32::Foundation::RECT {
                    left: i as i32,
                    right: i as i32 + 1,
                    top: 0,
                    bottom: 1,
                };
                cmds.ClearRenderTargetView(overlay_rtv, color, Some(&[rect]));
            }
            crate::barstat::rb(
                cmds,
                &[
                    crate::host::transition(&base, target, read),
                    crate::host::transition(&overlay, target, read),
                ],
            );
            compositor
                .record(
                    host,
                    0,
                    cmds,
                    (
                        &base,
                        view(&base.GetDesc()).expect("sampled display plane"),
                        Placement::WHOLE,
                    ),
                    Some((&overlay, format, Placement::WHOLE)),
                    &output,
                    (3, 1),
                )
                .unwrap();
            crate::barstat::rb(
                cmds,
                &[crate::host::transition(
                    &output,
                    target,
                    D3D12_RESOURCE_STATE_COPY_SOURCE,
                )],
            );
            let (buffer, footprint) =
                crate::capture::read_back(&host.device, cmds, &output).unwrap();
            list.close();
            host.execute(&[&list]);
            host.device.GetDeviceRemovedReason().unwrap();
            let mut mapped = std::ptr::null_mut();
            buffer.Map(0, None, Some(&mut mapped)).unwrap();
            let start = mapped.cast::<u8>().add(footprint.Offset as usize);
            let pixels: [u8; 12] = std::slice::from_raw_parts(start, 12).try_into().unwrap();
            buffer.Unmap(0, None);
            for (actual, expected) in pixels
                .iter()
                .zip([128, 0, 0, 255, 64, 128, 0, 255, 0, 0, 255, 255])
            {
                assert!(
                    actual.abs_diff(expected) <= 1,
                    "unexpected composite {pixels:?}"
                );
            }
            eprintln!("D3D12 display-plane readback RGBA: {pixels:?}");
        }
    }

    /// One plane, part of it shown (a dynamic resolution's source
    /// rectangle), then all of it in the right half of the screen.
    #[test]
    fn shows_a_planes_source_rectangle_in_its_place() {
        let Some(host) = crate::host::host() else {
            eprintln!("skipping display-plane readback: no D3D12 device");
            return;
        };
        let format = DXGI_FORMAT_R8G8B8A8_UNORM;
        let mut composer = Composer::new(host, format).unwrap();
        let texture = |width: u64| -> ID3D12Resource {
            let mut resource = None;
            let desc = D3D12_RESOURCE_DESC {
                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                Width: width,
                Height: 1,
                DepthOrArraySize: 1,
                MipLevels: 1,
                Format: format,
                SampleDesc: DXGI_SAMPLE_DESC {
                    Count: 1,
                    Quality: 0,
                },
                Flags: D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET,
                ..Default::default()
            };
            // SAFETY: a description and an out pointer of ours.
            unsafe {
                host.device
                    .CreateCommittedResource(
                        &D3D12_HEAP_PROPERTIES {
                            Type: D3D12_HEAP_TYPE_DEFAULT,
                            ..Default::default()
                        },
                        D3D12_HEAP_FLAG_NONE,
                        &desc,
                        D3D12_RESOURCE_STATE_RENDER_TARGET,
                        None,
                        &mut resource,
                    )
                    .unwrap()
            };
            resource.unwrap()
        };
        let mut shown = |placement: Placement| -> [u8; 8] {
            let list = host.new_list().unwrap();
            // Red, green, blue, white.
            let base = texture(4);
            let output = texture(2);
            let (target, read) = (
                D3D12_RESOURCE_STATE_RENDER_TARGET,
                D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,
            );
            let cmds = &list.list;
            // SAFETY: an open list and live textures of ours.
            unsafe {
                let rtv = host.rtv(Some(&base), None);
                let colors = [
                    [1.0, 0.0, 0.0, 1.0],
                    [0.0, 1.0, 0.0, 1.0],
                    [0.0, 0.0, 1.0, 1.0],
                    [1.0; 4],
                ];
                for (i, color) in colors.iter().enumerate() {
                    let rect = windows::Win32::Foundation::RECT {
                        left: i as i32,
                        right: i as i32 + 1,
                        top: 0,
                        bottom: 1,
                    };
                    cmds.ClearRenderTargetView(rtv, color, Some(&[rect]));
                }
                cmds.ResourceBarrier(&[crate::host::transition(&base, target, read)]);
                composer
                    .record(
                        host,
                        0,
                        cmds,
                        (&base, format, placement),
                        None,
                        &output,
                        (2, 1),
                    )
                    .unwrap();
                cmds.ResourceBarrier(&[crate::host::transition(
                    &output,
                    target,
                    D3D12_RESOURCE_STATE_COPY_SOURCE,
                )]);
                let (buffer, footprint) =
                    crate::capture::read_back(&host.device, cmds, &output).unwrap();
                list.close();
                host.execute(&[&list]);
                host.device.GetDeviceRemovedReason().unwrap();
                let mut mapped = std::ptr::null_mut();
                buffer.Map(0, None, Some(&mut mapped)).unwrap();
                let start = mapped.cast::<u8>().add(footprint.Offset as usize);
                let pixels = std::slice::from_raw_parts(start, 8).try_into().unwrap();
                buffer.Unmap(0, None);
                eprintln!("crop-readback {pixels:?}");
                pixels
            }
        };
        // Texels 1 and 2 (green, blue) over the two pixels of the screen.
        assert_eq!(
            shown(Placement {
                source: Some([1, 0, 3, 1]),
                dest: None
            }),
            [0, 255, 0, 255, 0, 0, 255, 255]
        );
        // The first texel alone, in the right half: black, then red.
        assert_eq!(
            shown(Placement {
                source: Some([0, 0, 1, 1]),
                dest: Some([0.5, 0.0, 1.0, 1.0])
            }),
            [0, 0, 0, 255, 255, 0, 0, 255]
        );
        // Linear filtering inside a three-texel crop still mixes neighbours.
        assert_eq!(
            shown(Placement {
                source: Some([0, 0, 3, 1]),
                dest: None
            }),
            [191, 64, 0, 255, 0, 64, 191, 255]
        );
        // Enlarge the green texel to fill the screen. Neither excluded
        // neighbour (red on its left, blue on its right) belongs in it.
        assert_eq!(
            shown(Placement {
                source: Some([1, 0, 2, 1]),
                dest: None
            }),
            [0, 255, 0, 255, 0, 255, 0, 255]
        );
    }
}

#[cfg(test)]
mod placement_tests {
    use super::Placement;

    #[test]
    fn placements_are_texture_coordinates_and_screen_fractions() {
        assert!(Placement::WHOLE.is_whole(1920, 1080));
        // A source rectangle that is the whole texture is whole too.
        let all = Placement {
            source: Some([0, 0, 1920, 1080]),
            dest: Some([0.0, 0.0, 1.0, 1.0]),
        };
        assert!(all.is_whole(1920, 1080));
        // A dynamic resolution's 1280x720 of a 1920x1080 texture.
        let part = Placement {
            source: Some([0, 0, 1280, 720]),
            dest: None,
        };
        assert!(!part.is_whole(1920, 1080));
        let uv = part.uv(1920, 1080);
        assert!(
            (uv[2] - 2.0 / 3.0).abs() < 1e-6 && (uv[3] - 2.0 / 3.0).abs() < 1e-6,
            "{uv:?}"
        );
        assert_eq!(&uv[4..], &[0.0, 0.0, 1.0, 1.0]);
        let placed = Placement {
            source: None,
            dest: Some([0.25, 0.0, 0.75, 1.0]),
        };
        assert_eq!(placed.uv(8, 8), [0.0, 0.0, 1.0, 1.0, 0.25, 0.0, 0.75, 1.0]);
    }
}

#[cfg(test)]
mod fit_tests {
    use super::{
        Placement, fit_decision, fit_rect, fit_span, fullscreen_fit_wanted, placement_for_span,
        same_shape, ultrawide_client, ultrawide_output_from, ultrawide_swapchain,
    };

    fn close(got: [f32; 2], want: [f32; 2]) {
        assert!(
            (got[0] - want[0]).abs() < 1e-4 && (got[1] - want[1]).abs() < 1e-4,
            "{got:?} {want:?}"
        );
    }

    #[test]
    fn fits_content_inside_the_output_without_distortion() {
        close(fit_span((3840, 2160), (3440, 1440)), [2560.0 / 3440.0, 1.0]);
        close(fit_span((3840, 2160), (2560, 1600)), [1.0, 0.9]);
        close(fit_span((3440, 1440), (3840, 2160)), [1.0, 32.0 / 43.0]);
        assert_eq!(fit_span((3840, 2160), (2560, 1440)), [1.0, 1.0]);
    }

    #[test]
    fn the_fitted_rectangle_is_centred() {
        assert_eq!(
            fit_rect(fit_span((2560, 1440), (3440, 1440)), (3440, 1440)),
            [0, 440, 2560, 1440]
        );
        assert_eq!(
            fit_rect(fit_span((2560, 1440), (2560, 1600)), (2560, 1600)),
            [80, 0, 2560, 1440]
        );
        assert_eq!(fit_rect([1.0, 1.0], (2560, 1440)), [0, 0, 2560, 1440]);
    }

    /// A picture larger than the monitor's mode is composed into a
    /// monitor-sized buffer even with the monitor's shape (the program's own
    /// 3840×2160 on a 2560×1440 monitor); one of its shape and no larger is
    /// left to the swap chain; the fit follows the mode in pixels where the
    /// process sees the monitor scaled.
    #[test]
    fn larger_pictures_are_scaled_down_by_the_composer() {
        let qhd = (2560, 1440);
        assert_eq!(fit_decision((3840, 2160), qhd, qhd), Some((qhd, qhd)));
        assert_eq!(fit_decision((2560, 1440), qhd, qhd), None);
        assert_eq!(fit_decision((1920, 1080), qhd, qhd), None);
        assert_eq!(
            fit_decision((2560, 1440), (1707, 1067), (2560, 1600)),
            Some(((1707, 1067), (2560, 1600)))
        );
        assert_eq!(fit_decision((2560, 1440), (2194, 1234), (3840, 2160)), None);
    }

    #[test]
    fn near_shapes_take_no_bars() {
        assert!(same_shape((2560, 1440), (3840, 2160)));
        assert!(same_shape((2560, 1440), (2194, 1234)));
        assert!(same_shape((2560, 1440), (1366, 768)));
        assert!(!same_shape((2560, 1440), (3440, 1440)));
        assert!(!same_shape((2560, 1440), (2560, 1600)));
        assert!(!same_shape((2560, 1440), (5120, 1440)));
    }

    #[test]
    fn a_whole_span_is_the_whole_screen_and_bars_are_centred() {
        assert_eq!(placement_for_span([1.0, 1.0]), Placement::WHOLE);
        let bars = placement_for_span(fit_span((2560, 1440), (3440, 1440)));
        let dest = bars.dest.expect("pillarbox");
        assert!((dest[0] - (1.0 - 2560.0 / 3440.0) * 0.5).abs() < 1e-4);
        assert_eq!(dest[1], 0.0);
        assert!((dest[2] - (1.0 - dest[0])).abs() < 1e-4);
        assert_eq!(dest[3], 1.0);
    }

    #[test]
    fn fullscreen_fit_is_on_only_for_letterboxed_fullscreen() {
        let on = |fullscreen, bars, wide, fsr, res| {
            fullscreen_fit_wanted(fullscreen, bars, None, wide, fsr, res)
        };
        assert!(on(Some("1"), None, None, None, false));
        assert!(!on(Some("stretch"), None, None, None, false));
        assert!(!on(None, None, None, None, false));
        assert!(!on(Some("1"), Some("0"), None, None, false));
        assert!(!on(Some("1"), None, Some("1"), None, false));
        assert!(!on(Some("1"), None, None, Some("1"), false));
        assert!(!on(Some("1"), None, None, Some("4"), false));
        assert!(!on(Some("1"), None, None, None, true));
        assert!(!fullscreen_fit_wanted(
            Some("1"),
            None,
            Some("0"),
            None,
            None,
            false
        ));
    }

    #[test]
    fn ultrawide_replaces_a_16_by_9_window_and_swapchain() {
        let out = ultrawide_output_from(Some("1"), Some("3440x1440"));
        assert_eq!(out, Some((3440, 1440)));
        assert_eq!(ultrawide_output_from(Some("1"), None), Some((3440, 1440)));
        assert_eq!(ultrawide_output_from(None, Some("3440x1440")), None);
        assert_eq!(ultrawide_output_from(Some("0"), Some("3440x1440")), None);
        assert_eq!(ultrawide_client(true, 2560, 1440, out), (3440, 1440));
        assert_eq!(ultrawide_client(true, 3840, 2160, out), (3440, 1440));
        assert_eq!(ultrawide_client(true, 1920, 1080, out), (3440, 1440));
        // Already wide, a child, or some other window: left alone.
        assert_eq!(ultrawide_client(true, 3440, 1440, out), (3440, 1440));
        assert_eq!(ultrawide_client(false, 2560, 1440, out), (2560, 1440));
        assert_eq!(ultrawide_client(true, 800, 600, out), (800, 600));
        assert_eq!(ultrawide_client(true, 2560, 1440, None), (2560, 1440));
        assert_eq!(ultrawide_swapchain((2560, 1440), out), Some((3440, 1440)));
        assert_eq!(ultrawide_swapchain((3840, 2160), out), Some((3440, 1440)));
        assert_eq!(ultrawide_swapchain((3440, 1440), out), None);
        assert_eq!(ultrawide_swapchain((1280, 720), out), None);
        assert_eq!(ultrawide_swapchain((2560, 1440), None), None);
    }
}
