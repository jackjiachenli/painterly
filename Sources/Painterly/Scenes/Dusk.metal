static float random(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

constant float noisePeriod = 128.0;

static float cornerValue(float2 corner) {
    return random(corner - noisePeriod * floor(corner / noisePeriod));
}

static float noise(float2 p) {
    float2 corner = floor(p);
    float2 t = smoothstep(0.0, 1.0, fract(p));
    float top = mix(cornerValue(corner), cornerValue(corner + float2(1.0, 0.0)), t.x);
    float bottom = mix(cornerValue(corner + float2(0.0, 1.0)), cornerValue(corner + float2(1.0, 1.0)), t.x);
    return mix(top, bottom, t.y);
}

// The scales are whole numbers so that every layer repeats after noisePeriod.
static float layeredNoise(float2 p) {
    return 0.53 * noise(p) + 0.3 * noise(p * 2.0 + 7.3) + 0.17 * noise(p * 4.0 + 3.7);
}

// How far noise has moved at this speed, in units a second. Add it after any scaling.
static float drift(float speed, constant SceneInput &in) {
    return noisePeriod * in.loop(noisePeriod / speed);
}

static Stroke sky(float2 p, float2 sun, float horizon, constant SceneInput &in) {
    float height = (horizon - p.y) / horizon;
    float distance = length(p - sun);
    float3 colour = mix(float3(0.95, 0.42, 0.16), float3(0.05, 0.07, 0.2), smoothstep(0.0, 0.85, height));
    colour += float3(0.45, 0.2, 0.06) * exp(-distance * 7.0);
    float disc = smoothstep(0.1, 0.09, distance);
    colour = mix(colour, float3(1.0, 0.87, 0.6), disc);

    // Stretched sideways, and bent by more noise so the clouds look wispy.
    float2 stretched = p * float2(2.6, 9.0);
    float wisps = layeredNoise(stretched * 0.7 + float2(0.0, drift(0.01, in)));
    float density = layeredNoise(stretched + float2(drift(-0.012, in), 0.0) + wisps);
    float cloud = smoothstep(0.46, 0.68, density) * (1.0 - 0.6 * disc);
    float sunlit = max(disc, smoothstep(0.75, 0.45, density) * exp(-distance * 2.5));
    colour = mix(colour, mix(float3(0.16, 0.08, 0.17), float3(1.0, 0.5, 0.25), sunlit), cloud);

    Stroke stroke;
    stroke.colour = colour;
    stroke.thickness = mix(mix(0.4, 0.62, cloud), 0.9, disc * (1.0 - cloud));
    stroke.angle = 1.6 * (layeredNoise(stretched * 0.8 + float2(drift(-0.0096, in), 0.0) + 20.0) - 0.5);
    return stroke;
}

static Stroke water(float2 p, float2 sun, float horizon, constant SceneInput &in) {
    float depth = (p.y - horizon) / (1.0 - horizon);
    // Waves are packed closer together towards the horizon.
    float2 wave = float2(p.x * 7.0, 30.0 * pow(depth, 0.6));
    // Two sets crossing each other make the light flicker instead of sliding past.
    float swell = 0.5 * layeredNoise(wave + float2(drift(0.35, in), drift(-0.25, in)))
        + 0.5 * layeredNoise(wave * 1.3 + 11.0 + float2(drift(-0.3, in), drift(-0.2, in)));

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
    Stroke stroke = p.y < horizon ? sky(p, sun, horizon, in) : water(p, sun, horizon, in);

    // Small differences between neighbouring strokes make the grid less obvious.
    // Counting cells from the middle keeps the pattern still while the artwork is resized.
    float2 middleCell = floor(in.extent * in.cellsAlongShortSide * 0.5);
    float variation = random(floor(p * in.cellsAlongShortSide) - middleCell) - 0.5;
    stroke.colour *= 1.0 + 0.2 * variation;
    stroke.length += 0.1 * variation;
    stroke.angle += 0.25 * variation;
    return stroke;
}
