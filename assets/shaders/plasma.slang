struct Params {
    float4 time_size; // x: seconds since start, zw: output size in pixels
};

// Resource bindings follow SDL's conventions for compute shaders, see src/shaderc/shaderc.odin
[[vk::binding(0, 1)]] RWTexture2D<float4> output : register(u0, space1);
[[vk::binding(0, 2)]] ConstantBuffer<Params> params : register(b0, space2);

[shader("compute")]
[numthreads(8, 8, 1)]
void computeMain(uint3 id : SV_DispatchThreadID) {
    float2 size = params.time_size.zw;
    if (any(float2(id.xy) >= size)) {
        return;
    }

    float t = params.time_size.x;
    float2 p = (float2(id.xy) - size * 0.5) / size.y * 8.0;
    float v = sin(p.x + t) + sin((p.y + t) * 0.5) + sin((p.x + p.y + t) * 0.5) + sin(length(p) + t * 1.5);
    float3 color = 0.5 + 0.5 * cos(v + float3(0, 2.1, 4.2));
    output[id.xy] = float4(color, 1);
}
