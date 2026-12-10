struct UBO {
    float4x4 mvp;
};

// SDL GPU expects vertex uniform buffers in descriptor set 1 and fragment samplers in set 2 for SPIR-V
[[vk::binding(0, 1)]] ConstantBuffer<UBO> ubo;
[[vk::binding(0, 2)]] Sampler2D tex;

struct VertexInput {
    [[vk::location(0)]] float3 position : POSITION;
    [[vk::location(1)]] float2 uv : TEXCOORD0;
};

struct VertexOutput {
    float4 position : SV_Position;
    [[vk::location(0)]] float2 uv : TEXCOORD0;
};

[shader("vertex")]
VertexOutput vertexMain(VertexInput input) {
    VertexOutput output;
    output.position = mul(ubo.mvp, float4(input.position, 1));
    output.uv = input.uv;
    return output;
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target0 {
    return tex.Sample(input.uv);
}
