constant bool ropeSwing [[function_constant(0)]];
constant bool lightRays [[function_constant(1)]];
constant bool hangingLeaves [[function_constant(2)]];
constant bool fallingLeaves [[function_constant(3)]];
constant bool timeOfDay [[function_constant(4)]];

static uint2 scramble(uint2 v) {
    v = v * 1664525u + 1013904223u;
    for (int i = 0; i < 2; i++) {
        v.x += v.y * 1664525u;
        v.y += v.x * 1664525u;
        v ^= v >> 16;
    }
    return v;
}

constant float noisePeriod = 128.0;

static float4 chances(float2 corner) {
    uint2 cell = uint2(corner - noisePeriod * floor(corner / noisePeriod));
    return float4(float2(scramble(cell)), float2(scramble(cell + 1000))) / 4294967296.0;
}

static float4 noise(float2 p) {
    float2 corner = floor(p);
    float2 t = smoothstep(0.0, 1.0, fract(p));
    float4 top = mix(chances(corner), chances(corner + float2(1.0, 0.0)), t.x);
    float4 bottom = mix(chances(corner + float2(0.0, 1.0)), chances(corner + float2(1.0, 1.0)), t.x);
    return mix(top, bottom, t.y) * 2.0 - 1.0;
}

// How far noise has moved at this speed, in units a second. Add it after any scaling.
static float drift(float speed, constant SceneInput &in) {
    return noisePeriod * in.loop(noisePeriod / speed);
}

static float sway(float seconds, float offset, constant SceneInput &in) {
    return sin(2.0 * M_PI_F * in.loop(seconds) + offset);
}

// Counting cells from the middle keeps the pattern still while the artwork is resized.
static float4 chancesForStroke(float2 p, constant SceneInput &in) {
    float2 middleCell = floor(in.extent * in.cellsAlongShortSide * 0.5);
    return chances(floor(p * in.cellsAlongShortSide) - middleCell);
}

static float glow(float2 p) {
    return exp(-dot(p, p));
}

// A stroke looks the same after half a turn, so any angle has an equal one between -45 and 135 degrees.
static float sameAngle(float angle) {
    return angle - M_PI_F * floor(angle / M_PI_F + 0.25);
}

static Stroke paintOver(Stroke under, Stroke over, float opacity) {
    // Turning whichever way is shorter would make half-covered strokes flip as things sway, because
    // leaves, ropes and grass are nearly square to the water.
    float underAngle = sameAngle(under.angle);

    Stroke stroke;
    stroke.colour = mix(under.colour, over.colour, opacity);
    stroke.length = mix(under.length, over.length, opacity);
    stroke.thickness = mix(under.thickness, over.thickness, opacity);
    stroke.angle = mix(underAngle, over.angle, opacity);
    stroke.squareness = mix(under.squareness, over.squareness, opacity);
    return stroke;
}

struct Daylight {
    float gold;  // 1 when the evening sun is at its most golden
    float skyGold;  // the sky and the lake turn gold sooner than the land, and stay gold for longer
    float night;
};

static Daylight daylightAt(float hour) {
    if (!timeOfDay) return Daylight{0.0, 0.0, 0.0};
    float sunrise = smoothstep(5.0, 6.5, hour) * smoothstep(10.0, 6.5, hour);
    float sunset = smoothstep(15.0, 17.5, hour) * smoothstep(19.5, 17.5, hour);
    float gold = max(0.55 * sunrise, sunset);
    return Daylight{gold, sqrt(gold), smoothstep(6.8, 5.0, hour) + smoothstep(17.5, 19.5, hour)};
}

static Stroke inDaylight(Stroke stroke, Daylight daylight, constant SceneInput &in) {
    stroke.colour *= mix(float3(1.0), float3(1.0, 0.76, 0.58), daylight.gold);
    float brightness = dot(stroke.colour, float3(0.3, 0.59, 0.11));
    // Snow is so pale that it needs less light to stand out.
    float3 moonlight = in.season == Season::winter ? float3(0.22, 0.31, 0.46) : float3(0.3, 0.46, 0.72);
    float3 moonlit = mix(stroke.colour, float3(brightness), 0.65) * moonlight;
    stroke.colour = mix(stroke.colour, moonlit, daylight.night);
    return stroke;
}

// Things are placed by how far across and down the artwork they are, from 0 to 1, so that the scene
// suits any shape.

constant float farShore = 0.55;
constant float bankTop = 0.755;
constant float trunkPlace = 0.925;
constant float trunkFoot = 0.8;

struct Palette {
    float3 highSky;
    float3 lowSky;
    float3 highGoldenSky;
    float3 darkWood;
    float3 lightWood;
    float3 haze;
    float3 shallowWater;
    float3 openWater;
    float3 deepWater;
};

// These are in the same order as Season.
constant Palette palettes[] = {
    {
        float3(0.4, 0.57, 0.51), float3(0.25, 0.42, 0.37), float3(0.34, 0.35, 0.46),
        float3(0.1, 0.22, 0.2), float3(0.17, 0.32, 0.28), float3(0.44, 0.58, 0.54),
        float3(0.28, 0.46, 0.42), float3(0.24, 0.58, 0.58), float3(0.1, 0.39, 0.45),
    },
    {
        float3(0.53, 0.48, 0.28), float3(0.37, 0.34, 0.19), float3(0.34, 0.35, 0.46),
        float3(0.07, 0.16, 0.06), float3(0.17, 0.24, 0.1), float3(0.5, 0.46, 0.32),
        float3(0.2184, 0.3864, 0.3696), float3(0.1872, 0.4872, 0.5104), float3(0.078, 0.3276, 0.396),
    },
    {
        float3(0.72, 0.8, 0.88), float3(0.54, 0.6, 0.69), float3(0.5, 0.52, 0.66),
        float3(0.13, 0.17, 0.26), float3(0.21, 0.26, 0.35), float3(0.54, 0.61, 0.7),
        float3(0.42, 0.49, 0.57), float3(0.38, 0.45, 0.55), float3(0.19, 0.27, 0.37),
    },
    {
        float3(0.6, 0.75, 0.84), float3(0.48, 0.61, 0.66), float3(0.46, 0.44, 0.58),
        float3(0.12, 0.24, 0.16), float3(0.25, 0.38, 0.22), float3(0.55, 0.64, 0.62),
        float3(0.32, 0.48, 0.49), float3(0.26, 0.54, 0.6), float3(0.11, 0.36, 0.46),
    },
};

static Stroke paintFarSide(float2 p, float2 place, Daylight daylight, constant SceneInput &in) {
    Palette palette = palettes[int(in.season)];
    bool isWinter = in.season == Season::winter;
    float3 colour = mix(palette.highSky, palette.lowSky, smoothstep(0.2, 0.43, place.y));
    float3 goldenSky = mix(palette.highGoldenSky, float3(0.8, 0.6, 0.42), smoothstep(0.2, 0.47, place.y));
    colour = mix(colour, goldenSky, daylight.skyGold);
    if (isWinter || in.season == Season::spring) {
        float cloud = 0.6 * noise(p * float2(3.0, 6.0)).x + 0.4 * noise(p * float2(9.0, 16.0)).y;
        colour *= 0.94 + 0.13 * cloud + 0.16 * glow((place - float2(0.2, 0.17)) / float2(0.3, 0.12));
    }
    float crowns = 0.018 * noise(p * 13.0).x + 0.012 * noise(p * 38.0).y;
    float trees = smoothstep(-0.01, 0.01, place.y - farShore + 0.115 + crowns);
    float leafiness = 0.5 + 0.5 * noise(p * float2(40.0, 17.0)).z;
    float3 wood = mix(palette.darkWood, palette.lightWood, leafiness);
    wood = mix(wood, wood * float3(1.9, 1.0, 1.0), daylight.skyGold);
    colour = mix(colour, wood, trees);

    float mist = smoothstep(farShore - 0.065, farShore - 0.012, place.y);
    mist *= 0.85 + 0.3 * noise(p * float2(7.0, 30.0)).x;
    colour = mix(colour, mix(palette.haze, float3(0.8, 0.58, 0.44), daylight.skyGold), 0.8 * mist);
    float shoreLine = smoothstep(0.012, 0.004, abs(place.y - farShore + 0.008));
    colour = mix(colour, mix(float3(0.56, 0.62, 0.68), float3(1.0, 0.8, 0.6), daylight.skyGold), 0.6 * shoreLine);
    if (isWinter && chancesForStroke(p, in).x < 0.16 * trees) {
        colour = mix(colour, float3(0.84, 0.9, 0.96), 0.4 + 0.5 * leafiness);
    }
    return Stroke{colour, 0.9, 0.7, 0.4 * noise(p * 15.0).w, 0.1};
}

static Stroke paintLake(float2 p, float2 place, Daylight daylight, constant SceneInput &in) {
    Palette palette = palettes[int(in.season)];
    float depth = (place.y - farShore) / (bankTop - farShore);
    float2 wave = float2(p.x * 8.0, 20.0 * pow(depth, 0.75));
    // Two sets crossing each other make the light flicker instead of sliding past.
    float swell = 0.5 * noise(wave + float2(drift(0.3, in), drift(-0.22, in))).x
        + 0.5 * noise(wave * 1.7 + float2(drift(-0.34, in), drift(-0.2, in))).y;
    float fine = noise(wave * float2(3.5, 2.5) + float2(drift(0.5, in), drift(-0.6, in))).z;

    float open = smoothstep(0.05, 0.3, depth + 0.08 * swell);
    float3 colour = mix(palette.shallowWater, palette.openWater, open);
    float deep = smoothstep(0.35, 1.0, depth + 0.5 * abs(place.x - 0.36) - 0.1 + 0.15 * swell);
    colour = mix(colour, palette.deepWater, 0.9 * deep);
    float nearby = smoothstep(0.0, 0.8, depth + 0.15 * swell);
    float3 goldenWater = mix(float3(0.62, 0.48, 0.42), float3(0.13, 0.26, 0.36), nearby);
    colour = mix(colour, goldenWater, 0.85 * daylight.skyGold);
    colour *= 1.0 + 0.22 * swell + 0.1 * fine;

    float sunny = glow((place - float2(0.32, 0.665)) / float2(0.19, 0.065));
    float twinkles = 0.05;
    if (in.season == Season::winter) {
        sunny *= 0.3;
        twinkles = 0.015;
    }
    colour += mix(float3(0.1, 0.17, 0.14), float3(0.45, 0.24, 0.08), daylight.skyGold) * sunny;

    float4 chance = chancesForStroke(p, in);
    float glint = smoothstep(0.62, 0.84, 0.8 * sunny + 0.4 * swell + 0.45 * fine + 0.55 * (chance.z - 0.5));
    float twinkle = pow(0.5 + 0.5 * sway(5.0, 2.0 * M_PI_F * chance.y, in), 6.0);
    glint = max(glint, 0.85 * twinkle * step(chance.x, twinkles + 0.3 * sunny));

    float3 glintColour = mix(float3(0.93, 1.0, 0.93), float3(1.0, 1.05, 0.95), daylight.skyGold);
    // Night dims everything, but moonlight on water should still stand out.
    glintColour *= 1.0 + 0.9 * daylight.night * daylight.night;
    colour = mix(colour, glintColour, glint);
    return Stroke{colour, 0.92, mix(0.6 + 0.12 * swell, 0.8, glint), 0.35 * swell, 0.1};
}

struct Ray {
    float acrossPerDown;
    float spread;
    float brightness;
};

constant Ray rays[] = {{-0.17, 0.08, 0.6}, {0.25, 0.04, 0.3}, {0.55, 0.1, 1.2}};

static float rayLight(float2 p, constant SceneInput &in) {
    if (!lightRays) return 0.0;
    float2 fromGap = p - float2(0.47, 0.1) * in.extent;
    if (fromGap.y <= 0.0) return 0.0;
    float acrossPerDown = fromGap.x / fromGap.y;
    float light = 0.0;
    for (int i = 0; i < 3; i++) {
        Ray ray = rays[i];
        float away = abs(acrossPerDown - ray.acrossPerDown - 0.02 * sway(19.0, 2.0 * i, in)) / ray.spread;
        light += ray.brightness * (0.75 + 0.25 * sway(11.0, 2.4 * i, in)) * smoothstep(1.0, 0.3, away);
    }
    float dust = 1.0 + 0.3 * noise(p * 26.0 + float2(drift(0.2, in), drift(-0.15, in))).x;
    return light * dust * smoothstep(0.95, 0.4, p.y / in.extent.y);
}

struct Ramp {
    float3 colours[6];

    float3 at(float light) constant {
        float3 colour = mix(colours[0], colours[1], smoothstep(0.0, 0.2, light));
        colour = mix(colour, colours[2], smoothstep(0.15, 0.42, light));
        colour = mix(colour, colours[3], smoothstep(0.38, 0.62, light));
        colour = mix(colour, colours[4], smoothstep(0.58, 0.85, light));
        return mix(colour, colours[5], smoothstep(0.85, 1.15, light));
    }
};

constant Ramp greenLeaves = {{
    float3(0.045, 0.09, 0.05), float3(0.12, 0.23, 0.08), float3(0.25, 0.4, 0.11),
    float3(0.48, 0.6, 0.15), float3(0.71, 0.83, 0.27), float3(0.95, 1.0, 0.48),
}};
constant Ramp autumnLeaves = {{
    float3(0.15, 0.055, 0.03), float3(0.35, 0.11, 0.04), float3(0.62, 0.22, 0.06),
    float3(0.88, 0.42, 0.12), float3(0.98, 0.6, 0.2), float3(1.0, 0.82, 0.42),
}};
constant Ramp blossom = {{
    float3(0.12, 0.06, 0.075), float3(0.3, 0.165, 0.2), float3(0.55, 0.34, 0.4),
    float3(0.8, 0.58, 0.63), float3(0.95, 0.78, 0.81), float3(1.0, 0.93, 0.93),
}};
constant Ramp springGrass = {{
    float3(0.05, 0.1, 0.045), float3(0.14, 0.27, 0.08), float3(0.3, 0.47, 0.12),
    float3(0.53, 0.69, 0.19), float3(0.74, 0.88, 0.33), float3(0.93, 1.0, 0.56),
}};
constant Ramp autumnGrass = {{
    float3(0.075, 0.075, 0.04), float3(0.17, 0.17, 0.065), float3(0.36, 0.33, 0.11),
    float3(0.62, 0.54, 0.17), float3(0.85, 0.73, 0.25), float3(1.0, 0.9, 0.42),
}};

static float3 leafColour(float light, constant SceneInput &in) {
    if (in.season == Season::spring) return blossom.at(light + 0.1);
    return in.season == Season::autumn ? autumnLeaves.at(light) : greenLeaves.at(light);
}

static float3 grassColour(float light, float4 blade, constant SceneInput &in) {
    if (in.season == Season::spring) return springGrass.at(light);
    if (in.season != Season::autumn) return greenLeaves.at(light);
    return mix(autumnGrass.at(light), greenLeaves.at(light), 0.25 * smoothstep(0.55, 0.9, blade.w));
}

static float canopyEdge(float x) {
    return 0.21 + 0.17 * smoothstep(0.46, 0.24, x) + 0.16 * smoothstep(0.54, 0.95, x);
}

static float gapsInCanopy(float2 place) {
    return glow((place - float2(0.02, 0.2)) / float2(0.1, 0.05))
        + glow((place - float2(0.215, 0.145)) / float2(0.035, 0.055))
        + 0.75 * glow((place - float2(0.69, 0.16)) / float2(0.035, 0.018))
        + glow((place - float2(0.77, -0.01)) / float2(0.06, 0.03));
}

static float branchHeight(float x) {
    float along = saturate((trunkPlace - x) / 0.45);
    float droop = max(0.47 - x, 0.0);
    return mix(0.47, 0.208, 1.0 - (1.0 - along) * (1.0 - along)) + 0.6 * droop * droop;
}

static float highBranchHeight(float x) {
    return 0.024 + 0.14 * pow(saturate((x - 0.45) / 0.43), 2.3) + 0.006 * noise(float2(x * 7.0, 60.0)).x;
}

static float blossomCover(float2 p, float2 place, float chance, constant SceneInput &in) {
    float fromBranch = min(abs(place.y - branchHeight(place.x)), abs(place.y - highBranchHeight(place.x)));
    float cover = 0.33 + 0.28 * noise(p * 8.0 + 20.0).x + 0.35 * noise(p * 24.0).y + 0.35 * (chance - 0.5);
    cover += 0.2 * smoothstep(0.08, 0.0, fromBranch * in.extent.y);
    return smoothstep(-0.07, 0.07, cover);
}

static Stroke paintCanopy(Stroke stroke, float2 p, float2 place, Daylight daylight, constant SceneInput &in) {
    float4 chance = chancesForStroke(p, in);
    float2 q = p + 0.005 * float2(sway(7.0, 9.0 * p.x, in), sway(9.0, 7.0 * p.y, in));
    float4 sprays = noise(q * float2(44.0, 58.0));
    float ragged = 0.03 * noise(q * 9.0).x + 0.02 * sprays.x + 0.05 * (chance.x - 0.6);
    float above = canopyEdge(place.x) + ragged - place.y;
    float edge = smoothstep(-0.5, 0.5, above * in.cellsAlongShortSide);
    bool isSpring = in.season == Season::spring;
    if (isSpring && edge > 0.0) edge *= blossomCover(q, place, chance.x, in);
    if (edge <= 0.0) return stroke;

    float2 bend = 0.06 * noise(q * 5.0 + 3.0).xy + 0.015 * noise(q * 17.0).zw;
    float2 bough = (q + bend) * float2(4.2, 7.0);
    float light = 0.24 + 0.33 * noise(bough + 2.6).x + 0.17 * noise(bough * 2.3 + 5.0).y;
    light += 0.4 * smoothstep(0.085, 0.01, above) * (0.85 + 0.4 * sprays.z);
    light += 0.5 * glow((place - float2(0.16, 0.345)) / float2(0.1, 0.055));
    light += 0.25 * glow((place - float2(0.33, 0.06)) / float2(0.06, 0.1));

    light += 0.11 * sprays.y + 0.13 * (chance.y - 0.5) + 0.05 * sway(3.7, 2.0 * M_PI_F * chance.w, in);
    light += chance.z > 0.975 ? 0.25 : 0.0;
    if (isSpring) light = 0.06 + 0.88 * light;
    float3 colour = leafColour(light, in);
    if (chance.z < 0.05) colour = mix(colour, float3(0.8, 0.7, 0.42), 0.6 * smoothstep(0.55, 0.9, light));

    float twig = abs(noise(q * float2(8.0, 15.0) + 11.0).x) + 0.25 * chance.w;
    float twigs = smoothstep(0.16, 0.08, twig) * smoothstep(0.13, 0.03, above);
    colour = mix(colour, float3(0.2, 0.16, 0.09), 0.8 * twigs);

    float gaps = (isSpring ? 0.0 : gapsInCanopy(place)) + 0.25 * sprays.w + 0.5 * (chance.x - 0.5);
    colour = mix(colour, leafColour(0.9, in), 0.6 * smoothstep(0.1, 0.6, gaps));
    float3 sky = mix(float3(0.72, 0.93, 0.84), float3(0.95, 0.85, 0.72), daylight.skyGold);
    sky *= 1.0 - 0.3 * daylight.night;
    colour = mix(colour, sky, smoothstep(0.58, 0.66, gaps));
    Stroke leaves{colour, 0.86, 0.66 + 0.14 * chance.y, 1.1 * sprays.z + 0.8 * (chance.w - 0.5), 0.0};
    return paintOver(stroke, leaves, edge);
}

static float branchHalfWidth(float x) {
    return mix(0.005, 0.013, smoothstep(0.0, 0.45, x)) + 0.017 * smoothstep(0.45, 0.9, x);
}

static float gustAt(float2 p, constant SceneInput &in) {
    float strength = 0.75 * noise(float2(1.2 * p.x - drift(0.38, in), 1.5 * p.y)).x
        + 0.25 * noise(float2(3.1 * p.x - drift(1.2, in), 4.0 * p.y)).y;
    return 0.12 + 0.88 * smoothstep(-0.3, 0.45, strength);
}

constant float leavesPerUnit = 90.0;

static Stroke paintHangingLeaves(Stroke stroke, float2 p, float2 place, constant SceneInput &in) {
    if (!hangingLeaves) return stroke;
    bool isWinter = in.season == Season::winter;
    bool isSpring = in.season == Season::spring;
    for (int row = 0; row < 3; row++) {
        float strandsPerUnit = 19.0 + 4.0 * row;
        float below = max(place.y - 0.3, 0.0);
        float push = 0.13 * (gustAt(float2(p.x, 0.4), in) - 0.35);
        push += 0.025 * sway(3.6, 5.0 * p.x + 4.0 * p.y + row, in);
        float stillX = p.x - push * below;
        float strand = round(stillX * strandsPerUnit + 0.37 * row);
        float4 chance = chances(float2(strand, 50.0 + row));
        float home = (strand - 0.37 * row) / strandsPerUnit;
        float x = home / in.extent.x;

        if (isWinter && chance.z > 0.4) continue;
        if ((isWinter || isSpring) && x > trunkPlace) continue;
        float reach = (0.08 + 0.23 * chance.x) * smoothstep(0.44, 0.36, x)
            + 0.13 * chance.x * smoothstep(0.7, 0.78, x);
        float top = isWinter || isSpring ? branchHeight(x) : canopyEdge(x) - 0.05;
        if (isSpring) reach += max(canopyEdge(x) - 0.05 - top, 0.0);
        float along = (place.y - top) / (reach + 0.05);
        if (along < 0.0 || along > 1.0 || reach < 0.01) continue;

        float fromStem = abs(stillX - home) * in.cellsAlongShortSide;
        if (isWinter) {
            float3 colour = mix(float3(0.3, 0.25, 0.17), float3(0.56, 0.47, 0.3), chance.w);
            float seen = smoothstep(1.0, 0.2, fromStem) * smoothstep(1.0, 0.7, along);
            stroke = paintOver(stroke, Stroke{colour, 1.0, 0.5, M_PI_2_F, 0.0}, seen);
            continue;
        }
        Stroke stem{isSpring ? float3(0.34, 0.26, 0.19) : leafColour(0.42, in), 0.95, 0.5, M_PI_2_F, 0.0};
        stroke = paintOver(stroke, stem, 0.7 * smoothstep(1.0, 0.2, fromStem));

        float leafPosition = leavesPerUnit * p.y + chance.y;
        float side = fmod(floor(leafPosition), 2.0) * 2.0 - 1.0;
        float4 leaf = chances(float2(strand + 200.0 * row, floor(leafPosition)));
        if (leaf.w < 0.08 + 0.2 * along) continue;
        float leafPlace = home + 0.004 * side + 0.003 * (leaf.y - 0.5);
        float2 fromLeaf = float2(stillX - leafPlace, (fract(leafPosition) - 0.5) / leavesPerUnit);
        fromLeaf.x -= 0.5 * side * fromLeaf.y;
        float away = length(fromLeaf / (float2(0.0045, 0.0075) + 0.25 / in.cellsAlongShortSide));
        float light = 0.68 + 0.2 * (chance.w - 0.5) + 0.4 * (leaf.z - 0.5) - 0.1 * row + 0.1 * along;
        float3 colour = mix(leafColour(light, in), float3(0.84, 0.72, 0.45), !isSpring && leaf.x < 0.1 ? 0.7 : 0.0);
        Stroke leaves{colour, 0.85, 0.68, M_PI_2_F - 0.6 * side, 0.0};
        stroke = paintOver(stroke, leaves, smoothstep(1.15, 0.7, away));
    }
    return stroke;
}

static float3 snowColour(float light) {
    return mix(float3(0.42, 0.53, 0.72), float3(0.95, 0.98, 1.0), light);
}

constant float swingPlace = 0.6;
constant float seatHeight = 0.7;
constant float ropeSpread = 0.08;
constant float swingReach = 0.048;

static float seatShift(constant SceneInput &in) {
    return swingReach * in.extent.y * sway(4.6, 0.0, in) * (0.75 + 0.25 * sway(37.0, 0.0, in));
}

// The seat swings in an arc, so it's highest at each end. The true rise would be less than one stroke,
// too little to see, so this is a few times higher.
static float seatRise(constant SceneInput &in) {
    float swung = seatShift(in) / (swingReach * in.extent.y);
    return 0.012 * in.extent.y * swung * swung;
}

static Stroke paintBark(float2 placeOnBark, float direction, float light, float4 chance) {
    float2 wander = 0.3 * noise(placeOnBark * float2(1.5, 6.0)).xy
        + 0.12 * noise(placeOnBark * float2(5.0, 25.0)).zw;
    float2 q = placeOnBark + wander;
    float ridge = smoothstep(0.0, 0.7, noise(q * float2(3.6, 6.0) + 5.0).x);
    float crack = smoothstep(0.25, 0.0, abs(noise(q * float2(3.0, 9.0) + 7.0).y));
    float4 flakes = noise(q * float2(8.0, 30.0));
    light *= 0.8 + 1.2 * ridge + flakes.x - 0.8 * crack;
    light += 0.13 * (chance.x - 0.5);

    float3 colour = mix(float3(0.04, 0.035, 0.03), float3(0.13, 0.085, 0.06), smoothstep(0.0, 0.25, light));
    colour = mix(colour, float3(0.29, 0.19, 0.125), smoothstep(0.2, 0.6, light));
    colour = mix(colour, float3(0.45, 0.37, 0.27), smoothstep(0.6, 1.0, light));
    float angle = direction + 1.6 * wander.x + 0.7 * flakes.y + 0.5 * (chance.z - 0.5);
    return Stroke{colour, 0.82 + 0.1 * flakes.z, 0.62 + 0.15 * flakes.w, angle, 0.1};
}

static Stroke paintBranch(
    Stroke stroke, float2 p, float above, float halfWidth, float direction, constant SceneInput &in
) {
    float softness = 0.5 / in.cellsAlongShortSide;
    float light = 0.2 + 0.2 * above / halfWidth;
    Stroke branch = paintBark(float2(above / 0.08, p.x), direction, light, chancesForStroke(p, in));
    return paintOver(stroke, branch, smoothstep(softness, -softness, abs(above) - halfWidth));
}

struct Twig {
    float start;  // how far along the branch it grows from
    float2 end;
};

constant Twig highTwigs[] = {
    {0.09, {0.01, 0.11}}, {0.2, {0.155, 0.125}}, {0.34, {0.325, 0.175}}, {0.46, {0.425, 0.14}},
    {0.62, {0.61, 0.12}}, {0.69, {0.665, 0.14}}, {0.025, {0.01, -0.03}}, {0.17, {0.185, -0.03}},
    {0.62, {0.63, -0.03}}, {0.8, {0.83, -0.02}},
};
constant Twig swingTwigs[] = {
    {0.095, {0.065, 0.215}}, {0.46, {0.385, 0.13}}, {0.57, {0.69, 0.1}}, {0.63, {0.74, 0.12}},
    {0.78, {0.835, 0.17}}, {0.2, {0.085, 0.36}}, {0.13, {0.005, 0.37}}, {0.29, {0.225, 0.35}},
    {0.36, {0.31, 0.3}}, {0.35, {0.355, 0.36}}, {0.74, {0.75, 0.33}},
};
constant int highTwigCount = sizeof(highTwigs) / sizeof(Twig);
constant int swingTwigCount = sizeof(swingTwigs) / sizeof(Twig);

static Stroke paintTwigs(Stroke stroke, float2 p, constant SceneInput &in) {
    float cell = 1.0 / in.cellsAlongShortSide;
    float2 wander = 0.012 * noise(p * 14.0).xy + 0.005 * noise(p * 45.0).xy;
    for (int i = 0; i < highTwigCount + swingTwigCount; i++) {
        bool isHigh = i < highTwigCount;
        Twig twig = isHigh ? highTwigs[i] : swingTwigs[i - highTwigCount];
        float startHeight = isHigh ? highBranchHeight(twig.start) : branchHeight(twig.start);
        float2 start = float2(twig.start, startHeight) * in.extent;
        float2 whole = twig.end * in.extent - start;
        float size = length(whole);
        float2 direction = whole / size;
        // Wandering less near the branch keeps the twig joined to it.
        float2 fromStart = p - start + wander * saturate(4.0 * dot(p - start, direction) / size);
        float along = dot(fromStart, direction) / size;
        float aside = dot(fromStart, float2(-direction.y, direction.x));
        if (along < 0.0 || along > 1.3 || abs(aside) > 0.5 * size) continue;

        float outside = along < 1.0 ? abs(aside) - mix(0.008, 0.002, along) : INFINITY;
        float lean = 0.0;
        for (int shoot = 0; shoot < 3; shoot++) {
            float4 chance = chances(float2(i, 120.0 + shoot));
            float side = (i + shoot) % 2 == 0 ? 1.0 : -1.0;
            float fromFork = along - 0.25 - 0.22 * shoot - 0.1 * chance.x;
            float reach = 0.15 + 0.2 * chance.y;
            if (fromFork < 0.0 || fromFork > reach) continue;
            float slope = side * (0.5 + 0.7 * chance.z);
            float fromShoot = abs(aside - slope * fromFork * size) / sqrt(1.0 + slope * slope) - 0.002;
            if (fromShoot < outside) {
                outside = fromShoot;
                lean = atan(slope);
            }
        }
        float seen = saturate(0.8 - outside / cell);
        float3 colour = float3(0.13, 0.11, 0.1) * (1.0 + 0.8 * (chancesForStroke(p, in).y - 0.3));
        float angle = sameAngle(atan2(direction.y, direction.x) + lean);
        stroke = paintOver(stroke, Stroke{colour, 0.95, 0.6, angle, 0.1}, seen);
    }
    return stroke;
}

static Stroke paintTree(Stroke stroke, float2 p, float2 place, constant SceneInput &in) {
    float4 chance = chancesForStroke(p, in);
    float softness = 0.5 / in.cellsAlongShortSide;
    float4 rough = noise(p * float2(30.0, 16.0));

    bool showsBranches = in.season == Season::winter || in.season == Season::spring;
    if (showsBranches) {
        stroke = paintTwigs(stroke, p, in);
        if (place.x < trunkPlace) {
            float above = (highBranchHeight(place.x) - place.y) * in.extent.y;
            float halfWidth = mix(0.011, 0.024, smoothstep(0.3, 0.9, place.x)) + 0.004 * rough.x;
            stroke = paintBranch(stroke, p, above, halfWidth, 0.3, in);
        }
    }
    if (place.x > (showsBranches ? 0.0 : 0.47) && place.x < trunkPlace) {
        float above = (branchHeight(place.x) - place.y) * in.extent.y + 0.003 * rough.z;
        float shreds = noise(float2(p.x * 110.0, p.y * 20.0)).x;
        float hangingBark = above < 0.0 ? 0.02 * smoothstep(0.1, 0.9, shreds) : 0.0;
        float fromRope = abs(abs(p.x - swingPlace * in.extent.x) - ropeSpread);
        hangingBark *= smoothstep(0.015, 0.03, fromRope);
        float halfWidth = branchHalfWidth(place.x) + 0.004 * rough.x + hangingBark;
        stroke = paintBranch(stroke, p, above, halfWidth, 0.5, in);
    }

    float x = p.x - trunkPlace * in.extent.x + 0.008 * sin(9.0 * place.y) + 0.005 * rough.y;
    float roots = smoothstep(0.64, 0.84, place.y);
    float halfWidth = 0.078 + 0.06 * roots * roots;
    float foot = trunkFoot + 0.012 * noise(float2(p.x * 20.0, 3.0)).x;
    float across = x / halfWidth;
    float light = 0.12 + 0.2 * smoothstep(0.2, -0.8, across) + 0.25 * smoothstep(-0.84, -0.96, across);
    light *= 1.0 + 0.3 * roots;
    Stroke trunk = paintBark(float2(across, p.y), M_PI_2_F, light, chance);
    return paintOver(stroke, trunk, smoothstep(softness, -softness, max(abs(x) - halfWidth, place.y - foot)));
}

static Stroke paintRopeTurns(Stroke stroke, float2 p, float fromRope, float nightBoost, constant SceneInput &in) {
    float cell = 1.0 / in.cellsAlongShortSide;
    float2 halfSize = float2(max(0.012, 1.3 * cell), branchHalfWidth(p.x / in.extent.x) + 0.004);
    float fromBranch = p.y - branchHeight(p.x / in.extent.x) * in.extent.y;

    // Small artworks have too few strokes to show the separate turns.
    float detail = smoothstep(1.5, 2.1, halfSize.x / cell);
    float turns = 0.5 + 0.5 * detail * cos(3.0 * M_PI_F * fromRope / halfSize.x);
    float roundness = 1.0 - 0.45 * smoothstep(0.3, 1.0, abs(fromBranch) / halfSize.y);
    float3 colour = mix(float3(0.17, 0.12, 0.085), float3(0.46, 0.38, 0.25), turns) * roundness;
    float2 outside = (abs(float2(fromRope, fromBranch)) - halfSize) / cell;
    Stroke rope{colour * nightBoost, 1.0, 0.65, M_PI_2_F, 0.1};
    return paintOver(stroke, rope, saturate(0.5 - max(outside.x, outside.y)));
}

static Stroke paintSwing(Stroke stroke, float2 p, Daylight daylight, constant SceneInput &in) {
    if (!ropeSwing) return stroke;
    float cell = 1.0 / in.cellsAlongShortSide;
    float shift = seatShift(in);
    float x = p.x - swingPlace * in.extent.x;
    // At its lowest the seat is lined up with a row of strokes, or it would flash while the artwork is
    // resized.
    float seat = (floor(seatHeight * in.extent.y / cell) + 0.5) * cell - seatRise(in);
    float nightBoost = 1.0 + 0.8 * daylight.night;
    float4 grain = noise(float2((x - shift) * 45.0, (p.y - seat) * 60.0));

    for (float ropeX : {-ropeSpread, ropeSpread}) {
        stroke = paintRopeTurns(stroke, p, x - ropeX, nightBoost, in);

        float ropePlace = swingPlace + ropeX / in.extent.x;
        float top = branchHeight(ropePlace) * in.extent.y + branchHalfWidth(ropePlace) + 0.004;
        if (p.y < top || p.y > seat) continue;
        float slope = shift / (seat - top);
        float split = 0.35 * max(p.y - seat + 0.045, 0.0);
        float away = abs(abs(x - ropeX - slope * (p.y - top)) - split) / cell;
        float3 twisted = mix(float3(0.58, 0.45, 0.32), float3(0.78, 0.72, 0.46), 0.5 + 0.5 * grain.y);
        Stroke rope{twisted * nightBoost, 1.0, 0.6, M_PI_2_F - slope, 0.1};
        stroke = paintOver(stroke, rope, smoothstep(1.0, 0.1, away));
    }
    // Any thinner and the seat would fade between two rows of strokes as it rises.
    float halfThickness = max(0.8 * cell, 0.009);
    float outside = max(abs(x - shift) - 0.105, abs(p.y - seat) - halfThickness);
    float lit = smoothstep(0.004, -0.002, p.y - seat);
    float3 wood = mix(float3(0.34, 0.27, 0.18), float3(0.74, 0.62, 0.43), lit);
    wood *= (1.0 + 0.18 * grain.x) * nightBoost;
    stroke = paintOver(stroke, Stroke{wood, 1.0, 0.8, 0.0, 0.5}, saturate(0.5 - outside / cell));
    if (in.season != Season::winter) return stroke;

    float halfSnow = max(0.5 * cell, 0.008);
    float snowTop = seat - 0.5 * cell - 2.0 * halfSnow;
    outside = max(abs(x - shift) - 0.1, abs(p.y - snowTop - halfSnow) - halfSnow);
    Stroke snow{snowColour(0.85 + 0.1 * grain.y) * nightBoost, 0.95, 0.8, 0.0, 0.3};
    return paintOver(stroke, snow, saturate(0.5 - outside / cell));
}

static float swingShadow(float2 p, constant SceneInput &in) {
    if (!ropeSwing) return 0.0;
    float2 middle = float2(swingPlace * in.extent.x + seatShift(in), 0.81 * in.extent.y);
    return glow((p - middle) / float2(0.1, 0.014));
}

static float groundLight(float2 p, constant SceneInput &in) {
    float2 place = p / in.extent;
    float2 fromShade = (place - float2(0.58, 0.9)) / float2(0.37, 0.125);
    float shade = length(fromShade) + 0.55 * noise(p * float2(5.0, 9.0) + 4.0).x
        + 0.2 * noise(p * float2(13.0, 24.0)).y;
    float sun = smoothstep(0.88, 1.12, shade);
    float light = mix(0.2, 0.66, sun);
    light -= 0.16 * sun * smoothstep(0.0, 0.6, noise(float2(p.x * 11.0, p.y * 5.0) + 20.0).x);
    light += 0.28 * sun * glow((place - float2(0.13, 0.86)) / float2(0.1, 0.08));
    light += 0.14 * smoothstep(0.03, 0.0, place.y - bankTop);
    light -= 0.12 * smoothstep(0.9, 1.0, place.y);
    light *= 1.0 - 0.6 * glow(float2((p.x - trunkPlace * in.extent.x) / 0.15, (place.y - trunkFoot) / 0.03));
    return light - 0.17 * swingShadow(p, in);
}

static Stroke paintSnow(Stroke stroke, float2 p, float2 place, constant SceneInput &in) {
    float4 chance = chancesForStroke(p, in);
    float lumps = 0.006 * noise(float2(p.x * 9.0, 30.0)).x + 0.006 * noise(float2(p.x * 50.0, 31.0)).x
        + 0.005 * noise(float2(p.x * 120.0, 32.0)).x;
    float top = bankTop + 0.02 - 0.035 * place.x + lumps;
    float seen = saturate((place.y - top) * in.extent.y * in.cellsAlongShortSide + 0.5);

    float drifts = 0.6 * noise(p * float2(3.0, 8.0) + 9.0).x + 0.4 * noise(p * float2(9.0, 22.0)).y;
    float light = 0.78 + 0.4 * drifts - 0.45 * smoothstep(0.88, 1.02, place.y + 0.05 * drifts);
    light -= 0.35 * glow((place - float2(trunkPlace - 0.07, 0.85)) / float2(0.13, 0.03));
    light -= 0.4 * swingShadow(p, in);
    light += 0.12 * (chance.y - 0.5);
    Stroke snow{snowColour(saturate(light)), 0.9, 0.75, 0.5 * drifts + 0.4 * (chance.z - 0.5), 0.1};
    return paintOver(stroke, snow, seen);
}

constant float grassRowGap = 0.022;
constant float tallestBlade = 0.08;

static Stroke paintGrass(Stroke stroke, float2 p, float firstRoot, float rootLimit, constant SceneInput &in) {
    float4 chance = chancesForStroke(p, in);
    bool isFallenLeaf = in.season == Season::autumn && chance.w > 0.985;
    bool isPetal = in.season == Season::spring && chance.w > 0.975;
    for (float row = ceil(p.y / grassRowGap); row * grassRowGap < p.y + tallestBlade; row++) {
        float ground = row * grassRowGap;
        if (ground < firstRoot || ground >= rootLimit) continue;

        float height = ground - p.y;
        float gust = gustAt(float2(p.x, ground), in);
        float4 clump = noise(float2(p.x * 9.0, row * 0.6));

        // A blade bends along a circle and keeps its length, so its tip comes down as it leans over.
        float curve = 5.0 * gust + 5.0 * clump.y * (1.0 - 0.7 * gust);
        curve += (0.5 + 1.5 * gust) * sway(1.9, 9.0 * clump.z - 12.0 * p.x, in);
        float turned = clamp(height * curve, -0.95, 0.95);
        float root = p.x - height * turned / (1.0 + sqrt(1.0 - turned * turned));

        // There is one blade for each column of strokes. Fading from one to the next keeps the sway smooth.
        float column = (root - 0.5 * in.extent.x) * in.cellsAlongShortSide - 0.5;
        float4 left = chances(float2(floor(column), row));
        float4 right = chances(float2(floor(column) + 1.0, row));
        float fade = smoothstep(0.1, 0.9, fract(column));
        float2 tall = 0.038 + 0.03 * float2(left.x * left.x, right.x * right.x) + 0.012 * clump.x;
        tall *= 1.0 - pow(tall * curve, 2.0) / 6.0;
        float2 covered = saturate((tall - height) * in.cellsAlongShortSide + 0.5) * float2(1.0 - fade, fade);
        float shape = covered.x + covered.y;
        if (shape <= 0.0) continue;
        float4 blade = mix(left, right, covered.y / shape);

        float along = saturate(height / mix(tall.x, tall.y, covered.y / shape));
        float light = mix(0.35, 0.75, smoothstep(0.2, 0.7, along)) + 0.25 * along;
        light += 0.15 * clump.x + 0.55 * (blade.y - 0.5) + 0.18 * (chance.y - 0.5) + 0.3 * gust * along;
        light *= groundLight(float2(root, ground), in);
        float angle = M_PI_2_F + asin(turned) + 0.2 * (blade.z - 0.5);
        Stroke grass{grassColour(light, blade, in), 0.95, 0.5 + 0.15 * chance.z, angle, 0.0};
        if (isFallenLeaf) grass = Stroke{autumnLeaves.at(light + 0.15), 0.8, 0.6, chance.x - 0.5, 0.0};
        if (isPetal) grass = Stroke{blossom.at(light + 0.3), 0.8, 0.6, chance.x - 0.5, 0.0};
        stroke = paintOver(stroke, grass, shape);
    }
    return stroke;
}

struct FallingLeaf {
    float2 start;
    float2 end;
    float seconds;
    float headStart;
    float maxTurn;
    float light;
};

static FallingLeaf fallingLeaf(int i, constant SceneInput &in) {
    if (in.season != Season::summer) {
        float4 chance = chances(float2(i, 90.0));
        float across = 1.1 * chance.z - 0.15;
        // These leaves start below the canopy and turn less than an eighth of a turn each way. Otherwise
        // paintOver would make strokes flip where they overlap the canopy or each other.
        float2 start = float2(across, canopyEdge(across) + 0.07);
        float2 end = float2(start.x + 0.08 + 0.12 * chance.w, 0.78 + 0.2 * chance.w);
        return FallingLeaf{start, end, 14.0 + 12.0 * chance.x, chance.y, 0.7, 0.85};
    }
    const float seconds[] = {17.0, 23.0, 31.0};
    return FallingLeaf{float2(0.3 + 0.17 * i, 0.27), float2(0.42 + 0.14 * i, 0.9), seconds[i], 0.0, 2.0, 0.72};
}

static Stroke paintFallingLeaves(Stroke stroke, float2 p, constant SceneInput &in) {
    if (!fallingLeaves) return stroke;
    int count = in.season == Season::autumn ? 24 : in.season == Season::spring ? 12 : 3;
    for (int i = 0; i < count; i++) {
        FallingLeaf leaf = fallingLeaf(i, in);
        float fallen = fract(in.loop(leaf.seconds) + leaf.headStart);
        float2 middle = mix(leaf.start, leaf.end, fallen) * in.extent;
        float size = max(0.006, 1.1 / in.cellsAlongShortSide);
        if (abs(p.y - middle.y) > size) continue;
        middle.x += 0.03 * sway(leaf.seconds / 5.0, i, in);
        float seen = smoothstep(0.0, 0.05, fallen) * smoothstep(1.0, 0.95, fallen);
        float turned = leaf.maxTurn * sway(leaf.seconds / 7.0, i, in);
        Stroke falling{leafColour(leaf.light + 0.15 * sin(turned), in), 0.9, 0.55, turned, 0.0};
        stroke = paintOver(stroke, falling, seen * smoothstep(1.0, 0.4, distance(p, middle) / size));
    }
    return stroke;
}

static Stroke paintFallingSnow(Stroke stroke, float2 p, constant SceneInput &in) {
    if (!fallingLeaves) return stroke;
    for (int layer = 0; layer < 3; layer++) {
        float tilesPerUnit = 4.0 + layer;
        float2 q = p * tilesPerUnit - float2(drift(0.08 + 0.03 * layer, in), drift(0.3 + 0.08 * layer, in));
        float4 chance = chances(floor(q) + 40.0 * layer);
        float2 middle = 0.3 + 0.4 * chance.xy;
        middle.x += 0.08 * sway(6.0, 2.0 * M_PI_F * chance.w, in);
        float size = max(0.0065, 1.1 / in.cellsAlongShortSide) * (chance.z > 0.8 ? 1.4 : 1.0);
        float away = distance(fract(q), middle) / (tilesPerUnit * size);
        Stroke flake{float3(0.93, 0.97, 1.0), 0.8, 0.8, sameAngle(stroke.angle), 0.0};
        stroke = paintOver(stroke, flake, smoothstep(1.0, 0.4, away));
    }
    return stroke;
}

Stroke scene(float2 p, constant SceneInput &in) {
    float2 place = p / in.extent;
    Daylight daylight = daylightAt(in.hour);
    Stroke stroke = place.y < farShore ? paintFarSide(p, place, daylight, in) : paintLake(p, place, daylight, in);
    if (in.season == Season::winter) {
        stroke = paintHangingLeaves(stroke, p, place, in);
        stroke = paintSnow(stroke, p, place, in);
        stroke = paintTree(stroke, p, place, in);
        stroke = paintSwing(stroke, p, daylight, in);
        stroke = paintFallingSnow(stroke, p, in);
    } else {
        float3 sunbeam = in.season == Season::autumn ? float3(0.23, 0.17, 0.12) : float3(0.17, 0.21, 0.18);
        stroke.colour += mix(sunbeam, float3(0.34, 0.24, 0.12), daylight.skyGold) * rayLight(p, in);
        stroke.colour += float3(0.35, 0.4, 0.33) * glow((place - float2(0.5, 0.2)) / float2(0.07, 0.025));
        stroke = paintHangingLeaves(stroke, p, place, in);
        float foot = trunkFoot * in.extent.y;
        stroke = paintGrass(stroke, p, bankTop * in.extent.y, foot, in);
        stroke = paintTree(stroke, p, place, in);
        stroke = paintGrass(stroke, p, foot, INFINITY, in);
        stroke = paintSwing(stroke, p, daylight, in);
        stroke = paintCanopy(stroke, p, place, daylight, in);
        stroke = paintFallingLeaves(stroke, p, in);
    }

    stroke = inDaylight(stroke, daylight, in);
    // Small differences between neighbouring strokes make the grid less obvious.
    stroke.colour *= 0.92 + 0.16 * chancesForStroke(p, in).w;
    return stroke;
}
