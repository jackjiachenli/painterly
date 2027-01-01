static float random(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float noise(float2 p) {
    float2 corner = floor(p);
    float2 t = smoothstep(0.0, 1.0, fract(p));
    float top = mix(random(corner), random(corner + float2(1.0, 0.0)), t.x);
    float bottom = mix(random(corner + float2(0.0, 1.0)), random(corner + float2(1.0, 1.0)), t.x);
    return mix(top, bottom, t.y);
}

static float layeredNoise(float2 p) {
    return 0.53 * noise(p) + 0.3 * noise(p * 2.1 + 7.0) + 0.17 * noise(p * 4.3 + 3.0);
}

static Stroke sky(float2 p, float2 sun, float horizon, float time) {
    float height = (horizon - p.y) / horizon;
    float distance = length(p - sun);
    float3 colour = mix(float3(0.95, 0.42, 0.16), float3(0.05, 0.07, 0.2), smoothstep(0.0, 0.85, height));
    colour += float3(0.45, 0.2, 0.06) * exp(-distance * 7.0);
    float disc = smoothstep(0.1, 0.09, distance);
    colour = mix(colour, float3(1.0, 0.87, 0.6), disc);

    // Stretched sideways, and bent by more noise so the clouds look wispy.
    float2 drift = float2(p.x * 2.6 - time * 0.012, p.y * 9.0);
    float density = layeredNoise(drift + layeredNoise(drift * 0.7 + time * 0.01));
    float cloud = smoothstep(0.46, 0.68, density) * (1.0 - 0.6 * disc);
    float sunlit = max(disc, smoothstep(0.75, 0.45, density) * exp(-distance * 2.5));
    colour = mix(colour, mix(float3(0.16, 0.08, 0.17), float3(1.0, 0.5, 0.25), sunlit), cloud);

    Stroke stroke;
    stroke.colour = colour;
    stroke.thickness = mix(mix(0.4, 0.62, cloud), 0.9, disc * (1.0 - cloud));
    stroke.angle = 1.6 * (layeredNoise(drift * 0.8 + 20.0) - 0.5);
    return stroke;
}

static Stroke water(float2 p, float2 sun, float horizon, float time) {
    float depth = (p.y - horizon) / (1.0 - horizon);
    // Waves are packed closer together towards the horizon.
    float2 wave = float2(p.x * 7.0, 30.0 * pow(depth, 0.6));
    // Two sets crossing each other make the light flicker instead of sliding past.
    float swell = 0.5 * layeredNoise(wave + time * float2(0.35, -0.25))
        + 0.5 * layeredNoise(wave * 1.3 + 11.0 + time * float2(-0.3, -0.2));

    float3 colour = mix(float3(0.32, 0.14, 0.11), float3(0.03, 0.06, 0.14), smoothstep(0.0, 0.7, depth));
    colour *= 0.5 + 1.1 * swell;
    float acrossPath = (p.x - sun.x) / (0.05 + 0.13 * depth);
    float glint = smoothstep(0.48, 0.6, swell) * exp(-acrossPath * acrossPath);
    colour = mix(colour, float3(1.0, 0.72, 0.38), glint);

    Stroke stroke;
    stroke.colour = colour;
    stroke.length = 0.95;
    stroke.thickness = mix(0.3 + 0.2 * swell, 0.8, glint);
    stroke.angle = 0.9 * (swell - 0.5);
    return stroke;
}

Stroke scene(float2 p, constant SceneInput &in) {
    const float horizon = 0.6;
    float2 sun = float2(in.extent.x * 0.5, 0.42);
    Stroke stroke = p.y < horizon ? sky(p, sun, horizon, in.time) : water(p, sun, horizon, in.time);

    // Small differences between neighbouring strokes make the grid less obvious.
    float variation = random(floor(p * in.cellsAlongShortSide)) - 0.5;
    stroke.colour *= 1.0 + 0.2 * variation;
    stroke.length += 0.1 * variation;
    stroke.angle += 0.25 * variation;
    return stroke;
}
