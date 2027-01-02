// Goes in front of every scene file before it is compiled.

#include <metal_stdlib>
using namespace metal;

constant int jointsPerKoi = 15;

struct Joint {
    float2 position;
    float2 direction;  // towards the nose
};

struct Koi {
    Joint spine[jointsPerKoi];  // nose first
    float length;
    float depth;  // 0 is at the surface, 1 is at the bottom
    float effort;  // 0 to 1
    float beat;  // where the tail is in its swing, 0 to 2π
};

// Fish and ripples, which move by themselves. They only swim in scenes that mention in.pond.
struct Pond {
    constant Koi *koi;
    constant float *heights;
    int2 size;  // of the grid of heights
    float cellsPerUnit;
    int koiCount;

    float height(float2 cell) constant {
        cell = clamp(cell, 0.0, float2(size - 1));
        int2 a = int2(cell), b = min(a + 1, size - 1);
        float2 t = fract(cell);
        float top = mix(heights[a.y * size.x + a.x], heights[a.y * size.x + b.x], t.x);
        float bottom = mix(heights[b.y * size.x + a.x], heights[b.y * size.x + b.x], t.x);
        return mix(top, bottom, t.y);
    }

    // How steeply the ripples rise to the right and downwards.
    float2 slope(float2 p) constant {
        float2 cell = p * cellsPerUnit;
        return float2(
            height(cell + float2(1.0, 0.0)) - height(cell - float2(1.0, 0.0)),
            height(cell + float2(0.0, 1.0)) - height(cell - float2(0.0, 1.0)));
    }
};

enum class Season : int { summer, autumn, winter, spring };

struct SceneInput {
    float2 extent;  // size of the artwork: (1, 1) for a square, wider for a wide screen
    float2 cellsBeforeArtwork;
    float cellsAlongShortSide;
    uint clock;  // goes round once every 24 hours, using the whole range of a uint
    float hour;  // the time of day, from 0 to 24, where the sun rises at 6 and sets at 18 in every season
    Season season;
    float seasonProgress;  // 0 when the season starts, 1 when it ends
    Pond pond;

    // Goes from 0 to 1 every so many seconds, or from 1 to 0 if seconds is negative.
    // The period is adjusted to fit a whole number of times into 24 hours, so that
    // nothing jumps when the clock goes round. Keep it well under 24 hours.
    float loop(float seconds) constant {
        int timesPerDay = int(round(86400.0 / seconds));
        // Overflow is harmless here: it only drops whole turns.
        return float(clock * uint(timesPerDay)) / 4294967296.0;
    }
};

// The artwork is a grid of cells with one brushstroke in the middle of each.
struct Stroke {
    float3 colour;
    float length = 0.9;  // 0 to 1, where 1 reaches across the cell
    float thickness = 0.5;  // 0 to 1, the same scale as length
    float angle = 0.0;  // radians clockwise from horizontal
    float squareness = 0.0;  // 0 is an oval, 1 is a rectangle
    bool canLeave = false;  // true to show it on the black around the artwork too, if the scene uses in.pond
};

// Each scene file defines this. It returns the stroke for the cell centred on p, where
// (0, 0) is the top left of the artwork and the shorter side is one unit long.
// If the scene uses in.pond, p can be outside the artwork too.
Stroke scene(float2 p, constant SceneInput &in);

vertex float4 fullScreenTriangle(uint id [[vertex_id]]) {
    return float4(float2((id << 1) & 2, id & 2) * 2.0 - 1.0, 0.0, 1.0);
}

struct CellOutput {
    float4 colour [[color(0)]];
    float4 shape [[color(1)]];
};

fragment CellOutput sceneFragment(float4 position [[position]], constant SceneInput &in [[buffer(0)]]) {
    float2 p = (position.xy - in.cellsBeforeArtwork) / in.cellsAlongShortSide;
    bool isOutside = any(p < 0.0) || any(p > in.extent);
    if (isOutside && in.pond.koiCount == 0) return {float4(0.0), float4(0.0)};

    Stroke stroke = scene(p, in);
    bool isBlack = all(stroke.colour < 0.002);
    if (isOutside && (isBlack || !stroke.canLeave)) return {float4(0.0), float4(0.0)};
    // A stroke looks the same after half a turn, so the angle fits in 0 to 1.
    float halfTurns = fract(stroke.angle / M_PI_F);
    return {float4(stroke.colour, 1.0), float4(stroke.length, stroke.thickness, halfTurns, stroke.squareness)};
}
