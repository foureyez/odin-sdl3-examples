struct Transforms {
    float4x4 mvp;
    float4x4 model;
};

// Every member is a float4 so the layout is identical in SPIR-V and Metal
struct Light {
    float4 direction; // xyz: world space direction the light travels in
    float4 color;     // rgb: diffuse color
    float4 ambient;   // rgb: ambient color
};

// Resource bindings follow SDL's conventions, see src/shaderc/shaderc.odin
[[vk::binding(0, 1)]] ConstantBuffer<Transforms> transforms : register(b0, space1);
[[vk::binding(0, 2)]] Sampler2D tex : register(t0, space2);
[[vk::binding(0, 3)]] ConstantBuffer<Light> light : register(b0, space3);

struct VertexInput {
    float3 position : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
};

struct VertexOutput {
    float4 position : SV_Position;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
VertexOutput vertexMain(VertexInput input) {
    VertexOutput output;
    output.position = mul(transforms.mvp, float4(input.position, 1));
    // Fine for rotations and uniform scale, non-uniform scale would need the inverse transpose
    output.normal = mul(transforms.model, float4(input.normal, 0)).xyz;
    output.uv = input.uv;
    return output;
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target0 {
    float diffuse = max(dot(normalize(input.normal), -normalize(light.direction.xyz)), 0);
    float4 albedo = tex.Sample(input.uv);
    return float4(albedo.rgb * (light.ambient.rgb + light.color.rgb * diffuse), albedo.a);
}
