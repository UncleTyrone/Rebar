// Ported from foxhound @ 7dbcdcb.
//
// Streamline stretch (C3) and other foxhound-only helpers: only forms landed here
// are precompiled in build.rs; Sandbar's other HLSL stays inline in its modules.

/// Moved unchanged from `streamline/stretch.rs` (used there under its old name).
pub(crate) const STRETCH: &str = r#"
#define ROOT "RootConstants(num32BitConstants=6, b0), DescriptorTable(SRV(t0), UAV(u0)), StaticSampler(s0, filter=FILTER_MIN_MAG_MIP_LINEAR, addressU=TEXTURE_ADDRESS_CLAMP, addressV=TEXTURE_ADDRESS_CLAMP)"
cbuffer Sizes : register(b0) {
    uint2 out_size;
    float2 inv_out;
    float2 uv_scale;
};
Texture2D<float4> scene : register(t0);
RWTexture2D<float4> output : register(u0);
SamplerState smooth_ : register(s0);
[RootSignature(ROOT)]
[numthreads(8, 8, 1)]
void stretch(uint3 id : SV_DispatchThreadID) {
    if (any(id.xy >= out_size)) return;
    float2 uv = (float2(id.xy) + 0.5) * inv_out * uv_scale;
    output[id.xy] = scene.SampleLevel(smooth_, uv, 0);
}
"#;

/// Every form the crate precompiles for foxhound stretch / FSR fallback wiring.
#[allow(dead_code)]
pub(crate) fn forms() -> Vec<(String, &'static str, &'static str)> {
    vec![(STRETCH.to_owned(), "stretch", "cs_5_1")]
}

/// What a compiled form is found by: its whole source, entry and target.
#[allow(dead_code)]
pub(crate) fn form_key(source: &str, entry: &str, target: &str) -> [u8; 32] {
    let mut hash = blake3::Hasher::new();
    for part in [source, entry, target] {
        hash.update(&(part.len() as u64).to_le_bytes());
        hash.update(part.as_bytes());
    }
    *hash.finalize().as_bytes()
}