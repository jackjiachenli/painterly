constant bool lilyPads [[function_constant(0)]];
constant bool willow [[function_constant(1)]];
constant bool rosettes [[function_constant(2)]];
constant bool duckweed [[function_constant(3)]];
constant bool waterWeed [[function_constant(4)]];
constant bool timeOfDay [[function_constant(5)]];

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

static float4 cornerValues(float2 corner) {
    uint2 cell = uint2(corner - noisePeriod * floor(corner / noisePeriod));
    return float4(float2(scramble(cell)), float2(scramble(cell + 1000))) / 4294967296.0;
}

// Four separate layers of noise, each from -1 to 1.
static float4 noise(float2 p) {
    float2 corner = floor(p);
    float2 t = fract(p);
    float4 top = mix(cornerValues(corner), cornerValues(corner + float2(1.0, 0.0)), t.x);
    float4 bottom = mix(cornerValues(corner + float2(0.0, 1.0)), cornerValues(corner + float2(1.0, 1.0)), t.x);
    return mix(top, bottom, t.y) * 2.0 - 1.0;
}

// How far noise has moved at this speed, in units a second. Add it after any scaling.
static float drift(float speed, constant SceneInput &in) {
    return noisePeriod * in.loop(noisePeriod / speed);
}

// How far a wave has turned at this speed, in radians a second.
static float turned(float speed, constant SceneInput &in) {
    return 2.0 * M_PI_F * in.loop(2.0 * M_PI_F / speed);
}

static float glow(float2 p) {
    return exp(-dot(p, p));
}

static float2 rotated(float2 p, float angle) {
    return float2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle));
}

static Stroke paintOver(Stroke under, Stroke over, float opacity) {
    // A stroke looks the same after half a turn, so never turn it more than a quarter.
    float turn = over.angle - under.angle;
    turn -= M_PI_F * round(turn / M_PI_F);

    Stroke stroke;
    stroke.colour = mix(under.colour, over.colour, opacity);
    stroke.length = mix(under.length, over.length, opacity);
    stroke.thickness = mix(under.thickness, over.thickness, opacity);
    stroke.angle = under.angle + turn * opacity;
    stroke.squareness = mix(under.squareness, over.squareness, opacity);
    stroke.canLeave = under.canLeave;
    return stroke;
}

// Small slopes are exaggerated, so that faint ripples still show.
static float2 rippleSlope(float2 p, constant SceneInput &in) {
    float2 slope = in.pond.slope(p);
    return slope / sqrt(0.0625 + dot(slope, slope));
}

constant float2 towardsLight = float2(-0.76, -0.65);

// Where a point is on a fish, as if the fish were straight. Measured in body lengths.
struct PlaceOnFish {
    float along;  // 0 at the nose, 1 at the tip of the tail
    float across;  // 0 on the spine, negative on the fish's right
    float angle;  // the way the spine points there, towards the tail
};

static PlaceOnFish placeOnFish(float2 p, constant Koi &koi) {
    const int segments = jointsPerKoi - 1;
    const float pastEnds = 1.0;
    float nearest = INFINITY;
    float along = 0.0;
    float2 offset = 0.0;
    float2 forwards = float2(1.0, 0.0);
    for (int i = 0; i < segments; i++) {
        Joint front = koi.spine[i], back = koi.spine[i + 1];
        float2 segment = back.position - front.position;
        float t = dot(p - front.position, segment) / dot(segment, segment);
        t = clamp(t, i == 0 ? -pastEnds : 0.0, i == segments - 1 ? 1.0 + pastEnds : 1.0);
        float2 away = p - front.position - segment * t;
        float distance = length(away);
        if (distance < nearest) {
            nearest = distance;
            offset = away;
            along = (i + t) / segments;
            forwards = mix(front.direction, back.direction, saturate(t));
        }
    }
    float side = dot(offset, float2(forwards.y, -forwards.x));
    return {along, sign(side) * nearest / koi.length, atan2(-forwards.y, -forwards.x)};
}

constant float3 pearl = float3(0.99, 0.92, 0.8);

enum class Coat { redPatches, orange, silverBlue, blackPatches, yellow };

static float3 coatColour(Coat coat, float2 place, float fromSpine, float scales, float blotches) {
    switch (coat) {
    case Coat::redPatches: {
        float patches = max3(
            glow((place - float2(0.139, -0.027)) / float2(0.079, 0.074)),
            glow((place - float2(0.319, 0.039)) / float2(0.131, 0.071)),
            glow((place - float2(0.497, -0.034)) / float2(0.091, 0.055)));
        float red = smoothstep(0.27, 0.46, patches + 0.15 * blotches + 0.065 * scales);
        return mix(pearl, float3(1.0, 0.334, 0.16), red);
    }
    case Coat::orange:
        return mix(float3(1.0, 0.38, 0.081), float3(1.0, 0.766, 0.18), saturate(0.78 - 0.54 * fromSpine + 0.26 * blotches));
    case Coat::silverBlue:
        return mix(float3(0.48, 0.61, 0.68), float3(0.96, 0.98, 0.99), saturate(0.96 - 0.68 * fromSpine + 0.22 * blotches));
    case Coat::blackPatches: {
        float patches = max(
            glow((place - float2(0.32, -0.04)) / float2(0.1, 0.092)),
            glow((place - float2(0.58, 0.02)) / float2(0.073, 0.066)));
        float3 colour = mix(pearl, float3(0.082, 0.098, 0.14), smoothstep(0.27, 0.5, patches + 0.18 * blotches));
        float crown = length((place - float2(0.139, 0.0)) / float2(0.093, 0.074));
        return mix(float3(0.96, 0.14, 0.065), colour, smoothstep(0.81, 1.18, crown));
    }
    case Coat::yellow: {
        float3 colour = mix(float3(0.91, 0.58, 0.087), float3(1.0, 0.96, 0.55), saturate(0.94 - 0.74 * fromSpine + 0.13 * scales));
        return colour + float3(0.05, 0.08, 0.23) * smoothstep(0.032, 0.0, abs(place.y));
    }
    }
}

static float3 finColour(Coat coat, float rays) {
    switch (coat) {
    case Coat::redPatches: return mix(pearl, float3(1.0, 0.58, 0.17), 0.05);
    case Coat::orange: return mix(pearl, float3(1.0, 0.58, 0.17), 0.75);
    case Coat::silverBlue: return float3(0.73, 0.84, 0.93);
    case Coat::blackPatches: return mix(float3(0.38, 0.45, 0.52), pearl, rays);
    case Coat::yellow: return float3(1.0, 0.87, 0.43);
    }
}

static Stroke paintKoi(Stroke stroke, float2 p, int index, float sunlight, constant SceneInput &in) {
    constant Koi &koi = in.pond.koi[index];
    if (distance(p, koi.spine[jointsPerKoi / 2].position) > 0.61 * koi.length) return stroke;

    const float widths[] = {0.115, 0.103, 0.091, 0.103, 0.091};
    const float width = widths[index % 5];
    const Coat coat = Coat(index % 5);

    PlaceOnFish place = placeOnFish(p, koi);
    float along = place.along;
    float fromSpine = abs(place.across);
    float side = sign(place.across);
    float softness = 0.68 / (in.cellsAlongShortSide * koi.length);

    float snout = max(0.0, 1.0 - along / 0.195);
    float halfWidth = width * (1.0 - 0.83 * smoothstep(0.26, 0.78, along)) * sqrt(saturate(1.0 - snout * snout));
    float fromBody = max3(-along, along - 0.755, fromSpine - halfWidth);

    float brightness = 0.78 + 0.33 * sunlight + 0.11 * sin(29.0 * p.y + 17.0 * p.x - turned(0.9, in));
    brightness *= 1.0 - 0.32 * koi.depth;

    float band = smoothstep(0.084, 0.0, fromBody) * smoothstep(0.86, 0.74, along);
    stroke.colour *= 1.0 - 0.43 * band;

    float fork = saturate((along - 0.72) / 0.28);
    float forkWidth = 0.022 + fork * (0.19 + 0.038 * sin(koi.beat + 1.0) - 0.021 * koi.effort);
    float tip = 1.0 - 0.119 * exp(-fromSpine * fromSpine / 0.003) - 0.061 * smoothstep(0.125, 0.19, fromSpine);
    float fromTail = max3(0.708 - along, along - tip, fromSpine - forkWidth);
    float rays = 0.5 + 0.5 * cos(34.0 * atan2(place.across, max(0.02, along - 0.68)));
    float3 fins = finColour(coat, rays) * brightness;

    Stroke tail{fins * (0.64 + 0.25 * rays), 0.89, 0.39};
    tail.angle = place.angle + atan2(place.across, max(0.02, along - 0.697));
    tail.squareness = 0.04;
    stroke = paintOver(stroke, tail, 0.84 * smoothstep(softness, -softness, fromTail));

    float flick = sin(koi.beat + 1.0 + 0.65 * side);
    float sweep = -0.62 - 0.31 * flick + 0.24 * koi.effort;
    float2 fromFin = rotated(float2(along - 0.327, fromSpine - 0.11 - 0.011 * flick), sweep);
    float bigFin = smoothstep(1.15, 0.78, length(fromFin / float2(0.134, 0.058)));
    float smallFin = smoothstep(1.15, 0.75, length((float2(along, fromSpine) - float2(0.544, 0.067)) / float2(0.071, 0.032)));

    Stroke fin{fins * 0.72, 0.84, 0.38};
    fin.angle = place.angle + side * (0.82 + 0.26 * flick);
    fin.squareness = 0.05;
    stroke = paintOver(stroke, fin, 0.8 * saturate(bigFin + 0.72 * smallFin));

    float2 onBody = float2(along, place.across);
    float ownPattern = 10.0 * index;
    float scales = noise(onBody * float2(39.0, 34.0) + ownPattern).x;
    float blotches = noise(onBody * float2(11.0, 15.0) + ownPattern).y;
    float toEdge = fromSpine / max(0.012, halfWidth);
    float3 colour = coatColour(coat, onBody, toEdge, scales, blotches);

    float litSide = dot(float2(-sin(place.angle), cos(place.angle)), towardsLight) * place.across / max(0.015, halfWidth);
    colour *= brightness * (1.04 - 0.36 * toEdge * toEdge + 0.16 * litSide + 0.064 * scales);
    colour += float3(0.22, 0.2, 0.17) * glow(float2((place.across - 0.014) / 0.017, (along - 0.26) / 0.241));
    float eye = smoothstep(0.028, 0.012, distance(float2(along, fromSpine), float2(0.109, 0.075)));
    colour *= 1.0 - 0.81 * eye;
    colour += float3(0.19, 0.164, 0.134) * smoothstep(0.016, 0.002, abs(along - 0.224 + 0.39 * fromSpine));
    colour = mix(colour, float3(0.09, 0.29, 0.31), 0.21 * koi.depth);

    Stroke body{colour, 0.927, 0.79 + 0.08 * scales, place.angle, 0.12};
    return paintOver(stroke, body, smoothstep(softness, -softness, fromBody));
}

// Plants are placed by how far across and down the pond they are, from 0 to 1, so that they suit
// any shape. Their sizes are in the same units as p.

struct Ribbon {
    float2 root;
    float length;
    float spread;  // how far it strays from the current, in radians
};

constant Ribbon ribbons[] = {
    {{0.04, 0.37}, 0.3, -0.16}, {{0.05, 0.4}, 0.34, -0.03}, {{0.04, 0.43}, 0.27, 0.1}, {{0.06, 0.46}, 0.2, 0.2},
    {{0.44, 0.96}, 0.28, -0.18}, {{0.46, 0.97}, 0.35, -0.06}, {{0.48, 0.98}, 0.24, 0.05},
};

static Stroke paintWeed(Stroke stroke, float2 p, constant SceneInput &in) {
    float softness = 0.75 / in.cellsAlongShortSide;
    // One current bends all the weed the same way, and its waves reach each root in turn.
    float current = -0.25 + 0.1 * sin(turned(0.13, in));
    for (int i = 0; i < int(sizeof(ribbons) / sizeof(Ribbon)); i++) {
        Ribbon ribbon = ribbons[i];
        float angle = current + ribbon.spread;
        float2 direction = float2(cos(angle), sin(angle));
        float2 fromRoot = (p - ribbon.root * in.extent) / ribbon.length;
        float along = dot(fromRoot, direction);
        float across = dot(fromRoot, float2(-direction.y, direction.x));
        if (along < -0.05 || along > 1.05 || abs(across) > 0.25) continue;

        along = saturate(along);
        float wave = turned(1.3, in) - 5.0 * along - 6.0 * ribbon.root.x + 0.5 * i;
        float sway = 0.06 * along * sin(wave);
        float steepness = 0.06 * sin(wave) - 0.3 * along * cos(wave);

        float halfWidth = 0.0075 * (1.0 - 0.35 * along);
        float outside = abs(across - sway) * ribbon.length - halfWidth;
        float3 green = mix(float3(0.11, 0.26, 0.22), float3(0.3, 0.47, 0.25), along);

        Stroke weed{mix(stroke.colour, green, 0.3 + 0.45 * along), 0.95, 0.24, angle + atan(steepness), 0.1};
        stroke = paintOver(stroke, weed, smoothstep(softness, -softness, outside));
    }
    return stroke;
}

static float duckweedThickness(float2 p, constant SceneInput &in) {
    float2 corner = p - float2(0.12, 0.93) * in.extent;
    float2 bank = p - float2(0.95, 0.3) * in.extent;
    float rafts = glow(corner / float2(0.17, 0.09)) + glow(bank / float2(0.08, 0.17));
    return saturate(1.3 * rafts + 0.45 * noise(p * 13.0).z - 0.45);
}

static Stroke paintDuckweed(Stroke stroke, float2 p, constant SceneInput &in) {
    stroke.colour *= 1.0 - 0.22 * duckweedThickness(p + 0.02 * towardsLight, in);
    float thickness = duckweedThickness(p, in);
    if (thickness == 0.0) return stroke;

    // Each square of a fine grid holds up to one leaf, which can reach into the squares around it.
    const float squareSize = 0.026;
    float softness = 0.75 / in.cellsAlongShortSide;
    float2 home = floor(p / squareSize);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float2 square = home + float2(x, y);
            float4 chance = cornerValues(square);
            if (chance.x > thickness) continue;

            float angle = 2.0 * M_PI_F * chance.w;
            float2 centre = (square + 0.2 + 0.6 * chance.yz) * squareSize;
            float2 q = rotated(p - centre, -angle);
            float radius = 0.008 + 0.004 * fract(7.0 * chance.y);
            float outside = (length(q / float2(1.0, 0.75)) - radius) * 0.75;
            float3 green = mix(float3(0.4, 0.58, 0.27), float3(0.54, 0.66, 0.29), fract(5.0 * chance.z));
            Stroke leaf{green, 0.55, 0.5, angle};
            stroke = paintOver(stroke, leaf, smoothstep(softness, -softness, outside));
        }
    }
    return stroke;
}

struct Rosette {
    float2 place;
    float radius;
    int leaves;
    bool hasBud;
};

constant Rosette rosettePlants[] = {
    {{0.08, 0.5}, 0.055, 6, false}, {{0.17, 0.63}, 0.06, 7, false}, {{0.27, 0.72}, 0.04, 6, false},
    {{0.58, 0.88}, 0.062, 5, true},
};

// Where a point is on a rosette, as if it had one straight leaf.
struct PlaceOnRosette {
    float outside;  // how far the point is from the plant, negative on it
    float along;  // 0 at the heart, 1 at the tips
    float across;  // -1 to 1 from one edge of the leaf to the other
    float angle;  // the way the leaf points there
};

static PlaceOnRosette placeOnRosette(float2 q, Rosette rosette) {
    const float curl = 0.9;
    float fromHeart = length(q);
    float along = fromHeart / rosette.radius;
    float angle = atan2(q.y, q.x);
    float leafAngle = 2.0 * M_PI_F / rosette.leaves;
    float offMiddle = angle + curl * along;
    offMiddle -= leafAngle * round(offMiddle / leafAngle);

    float x = fromHeart * sin(offMiddle);
    float halfWidth = 0.36 * rosette.radius * sqrt(along * max(1.0 - along * along, 0.0));
    float leaf = max(abs(x) - halfWidth, fromHeart - rosette.radius);
    float heart = fromHeart - 0.12 * rosette.radius;
    return {min(leaf, heart), along, clamp(x / max(halfWidth, 0.0001), -1.0, 1.0), angle - offMiddle - atan(curl * along)};
}

static Stroke paintRosette(Stroke stroke, float2 p, int index, constant SceneInput &in) {
    Rosette rosette = rosettePlants[index];
    float2 centre = rosette.place * in.extent;
    if (distance(p, centre) > rosette.radius + 0.07) return stroke;

    float seed = index + 1.0;
    centre += 0.014 * noise(centre * 6.0 + float2(drift(0.18, in), drift(-0.22, in))).xy;
    centre += 0.008 * float2(sin(turned(0.11, in) + seed), cos(turned(0.13, in) + 1.7 * seed));
    float2 rock = rippleSlope(centre, in);
    centre += 0.006 * rock;
    float spin = 2.4 * seed + 0.3 * sin(turned(0.07, in) + seed) + 0.12 * rock.x;

    float shadow = placeOnRosette(rotated(p + 0.02 * towardsLight - centre, -spin), rosette).outside;
    stroke.colour *= 1.0 - 0.4 * smoothstep(0.012, -0.01, shadow);

    PlaceOnRosette place = placeOnRosette(rotated(p - centre, -spin), rosette);
    float angle = place.angle + spin;
    float2 leafSide = float2(-sin(angle), cos(angle));
    float onLeaf = step(0.15, place.along);
    float3 colour = mix(float3(0.46, 0.6, 0.33), float3(0.25, 0.44, 0.29), smoothstep(0.1, 0.9, place.along));
    colour *= 0.93 + 0.07 * cos(9.42 * place.across);
    colour *= 1.0 - 0.2 * onLeaf * exp(-30.0 * place.across * place.across);
    colour *= 0.92 - 0.18 * place.across * dot(leafSide, towardsLight) - 0.15 * dot(rock, towardsLight);
    colour = mix(colour, float3(0.66, 0.72, 0.42), 0.35 * onLeaf * smoothstep(0.7, 1.0, abs(place.across)));
    if (rosette.hasBud) colour = mix(float3(0.9, 0.86, 0.62), colour, smoothstep(0.1, 0.18, place.along));

    float softness = 0.75 / in.cellsAlongShortSide;
    return paintOver(stroke, Stroke{colour, 0.85, 0.4, angle, 0.25}, smoothstep(softness, -softness, place.outside));
}

struct LilyPad {
    float2 place;
    float radius;
    float slitAngle;
    float brightness;
};

constant LilyPad pads[] = {
    {{0.89, 0.25}, 0.095, 2.21, 0.68}, {{0.705, 0.345}, 0.046, 2.48, 1.39}, {{0.785, 0.395}, 0.07, 0.36, 1.39},
    {{0.965, 0.47}, 0.078, 1.65, 1.2}, {{0.075, 0.82}, 0.075, 0.84, 0.75}, {{0.185, 0.91}, 0.046, -1.76, 0.68},
    {{0.87, 0.89}, 0.055, -0.81, 0.75},
};

static float lightAboveWater(float sunlight) {
    return 0.68 + 0.69 * sunlight;
}

static Stroke paintLilyPad(
    Stroke stroke, float2 p, int index, float2 ripple, float sunlight, constant SceneInput &in
) {
    LilyPad pad = pads[index];
    float pace = 0.69 + 0.037 * index;
    float bob = turned(pace, in) + 3.0 * index;
    float2 centre = pad.place * in.extent + 0.0035 * ripple;
    centre += 0.0022 * float2(sin(bob), cos(turned(0.81 * pace, in) + 2.4 * index));
    float slit = pad.slitAngle + 0.031 * sin(bob);

    float2 q = (p - centre) / pad.radius;
    if (length(q) > 1.5) return stroke;
    stroke.colour *= 1.0 - 0.56 * smoothstep(1.32, 0.84, distance(q, float2(0.07, 0.16)));

    float angle = atan2(q.y, q.x);
    float wavy = length(q) + 0.019 * sin(7.0 * angle + slit) + 0.012 * sin(12.0 * angle + 1.0);
    float softness = 0.61 / (in.cellsAlongShortSide * pad.radius);
    float fromSlit = abs(angle - slit - 2.0 * M_PI_F * round((angle - slit) / (2.0 * M_PI_F)));
    float covered = smoothstep(1.0 + softness, 1.0 - softness, wavy);
    covered *= smoothstep(-0.017, 0.066, (fromSlit - 0.174) * wavy);

    float veins = pow(0.5 + 0.5 * cos(15.0 * angle + 0.82 * sin(5.0 * wavy) + slit), 5.0);
    float shine = saturate(0.75 * dot(q, towardsLight) + 0.35);
    float lit = (0.43 + 0.49 * shine + 0.14 * noise(p * 31.0).z) * lightAboveWater(sunlight) * pad.brightness;
    lit *= 1.0 + 0.098 * sin(bob + q.x);
    float3 colour = mix(float3(0.112, 0.273, 0.159), float3(0.494, 0.74, 0.33), saturate(lit));
    colour += float3(0.28, 0.285, 0.26) * shine * shine * lit;
    colour *= mix(0.68, 1.0, saturate(lit + 0.08)) * (1.0 - 0.42 * veins - 0.26 * smoothstep(0.88, 1.0, wavy));

    Stroke leaf{colour, 0.876, 0.842 - 0.4 * veins, veins > 0.3 ? angle : 0.0, 0.83};
    return paintOver(stroke, leaf, covered);
}

static Stroke paintWillow(Stroke stroke, float2 p, float sunlight, constant SceneInput &in) {
    if (p.y > 0.6) return stroke;
    float light = lightAboveWater(sunlight);
    float across = p.x / in.extent.x;

    for (int row = 0; row < 2; row++) {
        float strandsPerUnit = row == 0 ? 13.0 : 11.0;
        float breeze = 0.013 * sin(13.0 * (p.x + p.y) + turned(0.87, in) + row);
        breeze += 0.012 * sin(5.0 * p.x + turned(1.25, in) + row);
        float x = (p.x - breeze * p.y) * strandsPerUnit + 0.43 * row;
        float strand = round(x);
        float4 chance = cornerValues(float2(strand, 31.0 + row)) * 2.0 - 1.0;

        float length = (0.33 + 0.13 * chance.x) * smoothstep(0.62, 0.03, across) + 0.04;
        if (across > 0.54) length = across < 0.745 ? 0.0 : 0.04 + 0.11 * abs(chance.y);
        if (row == 1) length *= 0.51;
        if (p.y > length) continue;

        float fromStem = (x - strand) / strandsPerUnit + 0.005 * chance.w;
        Stroke stem{float3(0.33, 0.56, 0.18) * light, 0.96, 0.337, M_PI_2_F, 0.21};
        stroke = paintOver(stroke, stem, smoothstep(0.0043, 0.0015, abs(fromStem)));

        float leafPosition = 64.0 * p.y + chance.z;
        float side = fmod(floor(leafPosition + 2.0), 2.0) * 2.0 - 1.0;
        float fromLeaf = abs(fromStem - 0.0095 * side) + 0.004 * abs(fract(leafPosition) - 0.5);
        float yellow = saturate(0.54 + 0.37 * chance.y + 0.21 * sin(23.0 * p.y + chance.y));
        float3 colour = mix(float3(0.184, 0.455, 0.174), float3(0.875, 0.852, 0.267), yellow);
        Stroke leaf{colour * (0.64 + 0.34 * light), 0.973, 0.425, 0.916 * side, 0.15};
        stroke = paintOver(stroke, leaf, smoothstep(0.0063, 0.0026, fromLeaf));
    }

    float edge = 0.04 + 0.024 * cos(5.96 * across - 0.33) + 0.01 * sin(21.0 * p.x) + 0.012 * noise(p * 32.0).w;
    float4 clumps = noise(p * float2(24.0, 30.0) + float2(drift(0.09, in), 0.0));
    float pale = saturate(0.3 + 0.2 * cos(4.0 * across) + 0.5 * clumps.x - 0.2 * p.y / edge);
    Stroke canopy{mix(float3(0.023, 0.215, 0.131), float3(0.49, 0.667, 0.249), pale) * (0.72 + 0.31 * light), 0.99, 0.51};
    canopy.angle = M_PI_2_F + 0.46 * sin(53.0 * p.x + turned(0.67, in)) + 0.27 * clumps.z;
    canopy.squareness = 0.13;
    return paintOver(stroke, canopy, smoothstep(edge + 0.009, edge - 0.009, p.y));
}

struct Daylight {
    float gold;  // 1 when the evening sun is at its most golden
    float night;
};

static Daylight daylight(float hour) {
    if (!timeOfDay) return Daylight{0.0, 0.0};
    float sunrise = smoothstep(5.0, 6.5, hour) * smoothstep(10.0, 6.5, hour);
    float sunset = smoothstep(15.0, 17.5, hour) * smoothstep(19.5, 17.5, hour);
    return Daylight{max(0.55 * sunrise, sunset), smoothstep(6.8, 5.0, hour) + smoothstep(17.5, 19.5, hour)};
}

static Stroke inDaylight(Stroke stroke, Daylight light) {
    stroke.colour *= mix(float3(1.0), float3(1.14, 0.93, 0.72), light.gold);
    stroke.colour *= mix(float3(1.0), float3(0.45, 0.57, 0.85), light.night);
    return stroke;
}

static Stroke paintAllKoi(Stroke stroke, float2 p, float sunlight, constant SceneInput &in) {
    for (int i = in.pond.koiCount - 1; i >= 0; i--) {
        stroke = paintKoi(stroke, p, i, sunlight, in);
    }
    return stroke;
}

Stroke scene(float2 p, constant SceneInput &in) {
    Daylight light = daylight(in.hour);
    float fromBank = min(min(p.x, in.extent.x - p.x), min(p.y, in.extent.y - p.y));
    // The light is placed by how far across the pond it is, so that it suits any shape.
    float2 across = p / in.extent;
    float2 sun = float2(0.29 + 0.091 * sin(turned(0.201, in)), 0.185 + 0.046 * sin(turned(0.441, in)));
    float sunlight = glow((across - sun) / float2(0.385, 0.36));

    if (fromBank < 0.0) {
        Stroke black{float3(0.0)};
        black.canLeave = true;
        return inDaylight(paintAllKoi(black, p, sunlight, in), light);
    }

    float2 flow = noise(p * 6.0 + float2(drift(0.18, in), drift(-0.22, in))).xy;
    float2 ripple = rippleSlope(p + 0.016 * flow * smoothstep(0.0, 0.045, fromBank), in);
    float2 q = p + 0.023 * flow + 0.043 * ripple;
    float4 coarse = noise(q * float2(14.0, 18.0) + float2(drift(0.44, in), drift(-0.39, in)));
    float4 fine = noise(q * float2(36.0, 42.0) + float2(drift(-0.53, in), drift(0.48, in)));

    float2 swell = float2(
        cos(dot(q, float2(14.0, 9.0)) - turned(0.8, in)), sin(dot(q, float2(-5.0, 20.0)) + turned(1.12, in)));
    float2 chop = float2(
        sin(dot(q, float2(33.0, -18.0)) - turned(0.99, in)), cos(dot(q, float2(24.0, 35.0)) + turned(1.39, in)));
    float2 slope = 0.42 * swell + 0.33 * chop + 0.61 * coarse.xy + 0.27 * fine.zw + 0.72 * ripple;

    float2 offSun = slope + 2.3 * (across - sun);
    float patch = glow(2.45 * offSun);
    float glint = glow(11.0 * offSun);
    float flecks = glow(8.8 * (offSun + 0.49 * fine.xy));

    float shimmer = 0.5 + 0.5 * sin(19.0 * q.x + 15.0 * q.y + 3.0 * flow.y - turned(0.52, in));
    float lightOnFloor = smoothstep(0.27, 0.03, abs(coarse.y + 0.42 * fine.x));
    float shallows = 0.83 * glow((across - float2(0.065, 0.06)) / float2(0.71, 0.83));
    shallows += 0.27 * shimmer + 0.14 * coarse.w + 0.11 * flow.x;
    float sheen = patch * (0.27 + 0.68 * sunlight) + 0.15 * lightOnFloor * shimmer + 0.16 * sunlight * shimmer;
    float flare = saturate(0.6 * patch + 0.68 * sunlight - 0.16 + 0.13 * coarse.z);
    flare *= flare;

    float3 colour = mix(float3(0.047, 0.192, 0.226), float3(0.102, 0.322, 0.344), saturate(shallows));
    colour += sheen * float3(0.06, 0.285, 0.235);
    colour = mix(colour, colour * float3(1.3, 0.85, 0.85) + float3(0.03, 0.004, 0.006), light.gold);
    colour = mix(colour, colour * float3(0.9, 0.9, 1.1) + float3(0.01, 0.012, 0.05), light.night);
    float3 skyColour = mix(float3(0.11, 0.85, 0.79), float3(1.0, 0.55, 0.2), 0.85 * light.gold);
    float3 sunColour = mix(float3(0.96, 0.93, 0.88), float3(1.0, 0.72, 0.36), light.gold);
    colour = mix(colour, skyColour, 0.53 * flare);
    colour += sunColour * glint * (0.63 + 0.85 * sunlight);

    // The side of each ripple that faces the sun catches some light, so the rings show in dark water.
    float rim = max(0.0, -dot(ripple, towardsLight));
    colour += 0.6 * rim * float3(0.11, 0.6, 0.57);

    float twist = smoothstep(0.38, 1.05, abs(slope.x)) * sin(2.5 * slope.x + slope.y);
    float weight = saturate(0.055 + 0.63 * sheen + 0.18 * flare + glint + 0.35 * rim + 0.11 * abs(twist));
    Stroke stroke;
    stroke.colour = colour;
    stroke.length = 0.57 + 0.17 * weight + 0.13 * abs(twist);
    stroke.thickness = 0.125 + 0.62 * weight;
    stroke.angle = 1.44 * twist + 0.066 * slope.y;
    stroke.squareness = 0.04;

    float2 underwater = p + 0.012 * ripple * smoothstep(0.0, 0.04, fromBank);
    if (waterWeed) stroke = paintWeed(stroke, underwater, in);
    stroke = paintAllKoi(stroke, underwater, sunlight, in);

    float sparkle = saturate((0.61 * glint + 0.5 * flecks) * (0.62 + 1.21 * sunlight));
    stroke.colour = mix(stroke.colour, mix(float3(1.0), float3(1.0, 0.85, 0.55), light.gold), 0.91 * sparkle);

    if (duckweed) stroke = paintDuckweed(stroke, p - 0.014 * flow - 0.004 * ripple, in);
    if (rosettes) {
        for (int i = 0; i < int(sizeof(rosettePlants) / sizeof(Rosette)); i++) stroke = paintRosette(stroke, p, i, in);
    }
    if (lilyPads) {
        for (int i = 0; i < int(sizeof(pads) / sizeof(LilyPad)); i++) stroke = paintLilyPad(stroke, p, i, ripple, sunlight, in);
    }
    if (willow) stroke = paintWillow(stroke, p, sunlight, in);

    return inDaylight(stroke, light);
}
