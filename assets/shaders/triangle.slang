static const float2 POSITIONS[3] = { float2(-0.5, -0.5), float2(0, 0.5), float2(0.5, -0.5) };

[shader("vertex")]
float4 vertexMain(uint vertex_id: SV_VertexID) : SV_Position {
    return float4(POSITIONS[vertex_id], 0, 1);
}

[shader("fragment")]
float4 fragmentMain() : SV_Target0 {
    return float4(1, 0, 0, 1);
}
