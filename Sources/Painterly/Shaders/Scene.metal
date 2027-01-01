// Goes in front of every scene file before it is compiled.

#include <metal_stdlib>
using namespace metal;

struct SceneInput {
    float2 extent;  // size of the artwork: (1, 1) for a square, wider for a wide screen
    float2 cellsBeforeArtwork;
    float cellsAlongShortSide;
    float time;  // seconds
};

// Each scene file defines this. It returns the colour of the cell centred on p, where
// (0, 0) is the top left of the artwork and the shorter side is one unit long.
float3 scene(float2 p, constant SceneInput &in);

vertex float4 fullScreenTriangle(uint id [[vertex_id]]) {
    return float4(float2((id << 1) & 2, id & 2) * 2.0 - 1.0, 0.0, 1.0);
}

fragment float4 sceneFragment(float4 position [[position]], constant SceneInput &in [[buffer(0)]]) {
    float2 p = (position.xy - in.cellsBeforeArtwork) / in.cellsAlongShortSide;
    if (any(p < 0.0) || any(p > in.extent)) return float4(0.0, 0.0, 0.0, 1.0);
    return float4(scene(p, in), 1.0);
}
