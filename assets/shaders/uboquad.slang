struct UBO {
    float4x4 mvp;
};

// Resource bindings follow SDL's conventions, see src/shaderc/shaderc.odin
[[vk::binding(0, 1)]] ConstantBuffer<UBO> ubo : register(b0, space1);

struct VertexInput {
    float3 position : POSITION;
    float4 color : COLOR;
};

struct VertexOutput {
    float4 position : SV_Position;
    float4 color : COLOR;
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
