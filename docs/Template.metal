// A small scene to copy and change. docs/making-scenes.md explains the ideas behind it.

// People can turn this part off in the Scene menu, where it's called Mist.
constant bool mist [[function_constant(0)]];

// A number from 0 to 1 that looks random, but is always the same for the same cell.
static float random(float2 cell) {
    return fract(sin(dot(cell, float2(127.1, 311.7))) * 43758.5453);
}

// Soft, uneven patches from 0 to 1. A bigger p gives smaller patches.
static float noise(float2 p) {
    float2 corner = floor(p);
    float2 t = smoothstep(0.0, 1.0, fract(p));
    float top = mix(random(corner), random(corner + float2(1.0, 0.0)), t.x);
    float bottom = mix(random(corner + float2(0.0, 1.0)), random(corner + float2(1.0, 1.0)), t.x);
    return mix(top, bottom, t.y);
}

// Large patches with smaller ones on top look more natural than either alone.
static float unevenness(float2 p) {
    return 0.6 * noise(p) + 0.4 * noise(3.0 * p);
}

// Goes smoothly from -1 to 1 and back every so many seconds. Changing start across the picture makes the
// movement travel, and a start of 1 is the same as 0.
static float wave(float seconds, float start, constant SceneInput &in) {
    return sin(2.0 * M_PI_F * (in.loop(seconds) + start));
}

static Stroke paintSky(float2 p, float2 sun, float3 light) {
    float glow = exp(-7.0 * distance(p, sun));
    float disc = smoothstep(0.05, 0.03, distance(p, sun));
    float low = smoothstep(0.1, 0.6, p.y);

    float3 colour = mix(float3(0.06, 0.19, 0.32), float3(0.36, 0.46, 0.44), low);

    Stroke stroke;
    stroke.colour = colour * light * (0.5 + unevenness(p * float2(5.0, 14.0)));
    stroke.colour += glow * float3(0.6, 0.34, 0.12);
    stroke.colour = mix(stroke.colour, float3(1.0, 0.85, 0.55), disc);
    stroke.thickness = 0.4 + 0.35 * glow;
    stroke.angle = 0.5 * (noise(p * 5.0) - 0.5);
    return stroke;
}

static Stroke paintHill(float2 p, float3 colour, float3 light) {
    Stroke stroke;
    stroke.colour = colour * light * (0.1 + 1.7 * unevenness(p * float2(9.0, 18.0)));
    stroke.thickness = 0.55;
    stroke.angle = 0.9 * (noise(p * 7.0) - 0.5);
    return stroke;
}

static Stroke paintGrass(float2 p, float top, float3 light, constant SceneInput &in) {
    Stroke stroke = paintHill(p, float3(0.14, 0.2, 0.07), light);
    // The top of the hill catches the light.
    stroke.colour *= 0.7 + 1.3 * smoothstep(0.1, 0.0, p.y - top);
    stroke.thickness = 0.45;
    // Upright blades, all leaning a little as each gust crosses from left to right.
    float gust = wave(9.0, -0.8 * p.x + 0.3 * noise(p * 4.0), in);
    stroke.angle = M_PI_2_F + 0.12 + 0.12 * gust;
    return stroke;
}

// Painterly calls this once for every brushstroke, in every frame.
Stroke scene(float2 p, constant SceneInput &in) {
    // Measured from the middle, so that the picture stays centred on a wide screen.
    float middle = 0.5 * in.extent.x;
    float x = p.x - middle;

    // The sun rises on the left at 6, is highest at 12 and sets on the right at 18, in every season.
    float turn = M_PI_F * (in.hour - 6.0) / 12.0;
    float height = sin(turn);
    float2 sun = float2(middle - 0.4 * cos(turn), 0.6 - 0.42 * height);
    float3 light = mix(float3(0.34, 0.48, 0.85), float3(1.05, 0.8, 0.6), smoothstep(-0.25, 0.1, height));
    light = mix(light, float3(1.0), smoothstep(0.1, 0.6, height));

    // Bigger y is further down.
    float farHill = 0.57 + 0.045 * sin(5.0 * x + 1.0) + 0.015 * sin(13.0 * x);
    float grass = 0.75 + 0.05 * sin(3.0 * x + 4.0) + 0.01 * sin(17.0 * x);

    // Paint what is furthest away first, because each part covers the one before.
    Stroke stroke = paintSky(p, sun, light);
    if (p.y > farHill) stroke = paintHill(p, float3(0.08, 0.17, 0.17), light);

    if (mist) {
        float level = 0.68 + 0.015 * wave(40.0, x, in);
        float band = smoothstep(0.1, 0.0, abs(p.y - level));
        float patches = noise(float2(5.0 * x + wave(90.0, 0.0, in), 14.0 * p.y));
        stroke.colour = mix(stroke.colour, float3(0.5, 0.56, 0.55) * light, 0.85 * band * patches);
    }

    if (p.y > grass) stroke = paintGrass(p, grass, light, in);

    // Small differences between neighbouring strokes make it look painted by hand. Counting cells from the
    // middle of the artwork keeps the pattern still while the size changes.
    float2 middleCell = floor(0.5 * in.extent * in.cellsAlongShortSide);
    float difference = random(floor(p * in.cellsAlongShortSide) - middleCell) - 0.5;
    stroke.colour *= 1.0 + 0.35 * difference;
    stroke.length += 0.1 * difference;
    stroke.angle += 0.2 * difference;
    return stroke;
}
