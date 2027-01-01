constant bool sailingBoat [[function_constant(0)]];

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

struct Boat {
    float2 position;  // the foot of the mast, level with the water
    float lean;  // radians clockwise
};

constant float boatHeight = 0.17;

static Boat placeBoat(constant SceneInput &in) {
    const float speed = 0.004;
    const float margin = 0.1;
    float journey = in.extent.x + 2.0 * margin;
    // Starts a third of the way across, so there's a boat to see straight away.
    float travelled = fract(0.33 + in.loop(journey / speed));

    Boat boat;
    boat.position = float2(journey * travelled - margin, 0.63 + 0.0015 * sin(2.0 * M_PI_F * in.loop(5.0)));
    boat.lean = 0.05 + 0.03 * sin(2.0 * M_PI_F * in.loop(7.0));
    return boat;
}

// Positive on the left when facing from start to end, with y going up.
static float distanceLeftOf(float2 start, float2 end, float2 p) {
    float2 along = normalize(end - start);
    return along.x * (p.y - start.y) - along.y * (p.x - start.x);
}

struct Paint {
    float3 colour;
    float opacity;
};

static Paint boatPaint(float2 p, Boat boat, float edgeWidth) {
    if (!sailingBoat) return Paint{float3(0.0), 0.0};

    // From here on, y goes up and the mast is one unit tall.
    float2 q = (p - boat.position) / boatHeight;
    q = float2(q.x * cos(boat.lean) + q.y * sin(boat.lean), q.x * sin(boat.lean) - q.y * cos(boat.lean));

    float billow = 0.06 * sin(M_PI_F * saturate(q.y));
    float mainsail = min3(0.04 - q.x, q.y - 0.06, distanceLeftOf(float2(0.02, 1.0), float2(-0.38, 0.06), q) + billow);
    float jib = min3(q.x, q.y - 0.06, distanceLeftOf(float2(0.38, 0.06), float2(0.0, 0.86), q) + 0.5 * billow);
    float deck = 0.08 + 0.3 * min(q.x * q.x, 0.15);
    float hull = min3(deck - q.y, q.x + 0.33 + 0.3 * q.y, 0.27 + 1.3 * q.y - q.x);

    float3 inShape = saturate(0.5 + float3(mainsail, jib, hull) * boatHeight / edgeWidth);
    Paint paint;
    paint.colour = mix(float3(0.3, 0.1, 0.09), float3(0.44, 0.17, 0.11), inShape.y);
    paint.colour = mix(paint.colour, float3(0.05, 0.025, 0.04), inShape.z);
    paint.opacity = max3(inShape.x, inShape.y, inShape.z);
    return paint;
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

static Stroke water(float2 p, float2 sun, float horizon, Boat boat, constant SceneInput &in) {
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

    float below = max(p.y - boat.position.y, 0.0);
    float2 mirrored = float2(p.x + 0.9 * (swell - 0.5) * below, boat.position.y - below);
    Paint reflection = boatPaint(mirrored, boat, 1.0 / in.cellsAlongShortSide + 0.15 * below);
    float broken = smoothstep(0.45, 0.6, swell) * smoothstep(0.0, 0.05, below);
    float reflected = below > 0.0 ? 0.9 * reflection.opacity * (1.0 - broken) : 0.0;
    glint *= 1.0 - reflected;

    colour = mix(colour, float3(1.0, 0.72, 0.38), glint);
    colour = mix(colour, 0.8 * reflection.colour, reflected);

    Stroke stroke;
    stroke.colour = colour;
    stroke.length = 0.95;
    stroke.thickness = mix(mix(0.3 + 0.2 * swell, 0.65, reflected), 0.8, glint);
    stroke.angle = 0.9 * (swell - 0.5);
    return stroke;
}

Stroke scene(float2 p, constant SceneInput &in) {
    const float horizon = 0.6;
    float2 sun = float2(in.extent.x * 0.5, 0.42);
    Boat boat = placeBoat(in);
    Stroke stroke = p.y < horizon ? sky(p, sun, horizon, in) : water(p, sun, horizon, boat, in);

    if (p.y < boat.position.y) {
        Paint paint = boatPaint(p, boat, 1.0 / in.cellsAlongShortSide);
        stroke.colour = mix(stroke.colour, paint.colour, paint.opacity);
        stroke.thickness = mix(stroke.thickness, 0.75, paint.opacity);
    }

    // Small differences between neighbouring strokes make the grid less obvious.
    // Counting cells from the middle keeps the pattern still while the artwork is resized.
    float2 middleCell = floor(in.extent * in.cellsAlongShortSide * 0.5);
    float variation = random(floor(p * in.cellsAlongShortSide) - middleCell) - 0.5;
    stroke.colour *= 1.0 + 0.2 * variation;
    stroke.length += 0.1 * variation;
    stroke.angle += 0.25 * variation;
    return stroke;
}
