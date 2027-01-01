float3 scene(float2 p, constant SceneInput &in) {
    const float horizon = 0.6;
    float2 sun = float2(in.extent.x * 0.5, 0.42);

    bool water = p.y > horizon;
    float depth = p.y - horizon;
    if (water) {
        p.y = horizon - depth;
        p.x += 0.03 * sin(depth * 90.0 - in.time * 1.5) * (0.3 + depth * 3.0);
    }

    float3 colour = mix(float3(0.98, 0.5, 0.25), float3(0.13, 0.16, 0.38), smoothstep(0.0, 0.6, horizon - p.y));
    float distance = length(p - sun);
    colour += float3(0.5, 0.25, 0.1) * exp(-distance * 6.0);
    colour = mix(colour, float3(1.0, 0.87, 0.6), smoothstep(0.1, 0.09, distance));

    return water ? colour * float3(0.55, 0.62, 0.75) : colour;
}
