struct UBO {
    float4x4 mvp;
};

// Resource bindings follow SDL's conventions, see src/shaderc/shaderc.odin
[[vk::binding(0, 1)]] ConstantBuffer<UBO> ubo : register(b0, space1);
[[vk::binding(0, 2)]] Sampler2D tex : register(t0, space2);

struct VertexInput {
    float3 position : POSITION;
    float3 normal : NORMAL; // unused here, see litmodel.slang
    float2 uv : TEXCOORD0;
};

struct VertexOutput {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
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
