struct Camera {
    float4x4 view_proj;
    float4 time; // x: seconds since start
};

// float4 instead of float3 + float so the layout is identical in SPIR-V and Metal
struct Instance {
    float4 offset_phase; // xyz: world position, w: rotation phase in radians
};

// Every member is a float4 so the layout is identical in SPIR-V and Metal
struct Light {
    float4 direction;
    float4 color;
    float4 ambient;
};

// Resource bindings follow SDL's conventions, see src/shaderc/shaderc.odin.
// In Metal storage buffers come after the uniform buffers, hence t1 for the first storage buffer.
[[vk::binding(0, 1)]] ConstantBuffer<Camera> camera : register(b0, space1);
[[vk::binding(0, 0)]] StructuredBuffer<Instance> instances : register(t1, space0);
[[vk::binding(0, 2)]] Sampler2D tex : register(t0, space2);
[[vk::binding(0, 3)]] ConstantBuffer<Light> light : register(b0, space3);

static const float ROTATION_SPEED = 1.0; // radians per second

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

float3 rotate_y(float3 v, float angle) {
    float s = sin(angle);
    float c = cos(angle);
    return float3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

[shader("vertex")]
VertexOutput vertexMain(VertexInput input, uint instance_id : SV_InstanceID) {
    Instance instance = instances[instance_id];
    float angle = camera.time.x * ROTATION_SPEED + instance.offset_phase.w;

    VertexOutput output;
    float3 world_position = rotate_y(input.position, angle) + instance.offset_phase.xyz;
    output.position = mul(camera.view_proj, float4(world_position, 1));
    output.normal = rotate_y(input.normal, angle);
    output.uv = input.uv;
    return output;
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target0 {
    float diffuse = max(dot(normalize(input.normal), -normalize(light.direction.xyz)), 0);
    float4 albedo = tex.Sample(input.uv);
    return float4(albedo.rgb * (light.ambient.rgb + light.color.rgb * diffuse), albedo.a);
}
