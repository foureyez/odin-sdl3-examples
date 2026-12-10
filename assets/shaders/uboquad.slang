struct UBO {
    float4x4 mvp;
};

// SDL GPU expects vertex uniform buffers in descriptor set 1 for SPIR-V
[[vk::binding(0, 1)]] ConstantBuffer<UBO> ubo;

struct VertexInput {
    [[vk::location(0)]] float3 position : POSITION;
    [[vk::location(1)]] float4 color : COLOR;
};

struct VertexOutput {
    float4 position : SV_Position;
    [[vk::location(0)]] float4 color : COLOR;
};

[shader("vertex")]
VertexOutput vertexMain(VertexInput input) {
    VertexOutput output;
    output.position = mul(ubo.mvp, float4(input.position, 1));
    output.color = input.color;
    return output;
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target0 {
    return input.color;
}
