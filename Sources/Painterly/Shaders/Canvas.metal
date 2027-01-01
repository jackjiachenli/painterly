#include <metal_stdlib>
using namespace metal;

struct CanvasInput {
    float2 artworkOrigin;
    float2 cellsBeforeArtwork;
    float pixelsPerCell;
};

vertex float4 fullScreenTriangle(uint id [[vertex_id]]) {
    return float4(float2((id << 1) & 2, id & 2) * 2.0 - 1.0, 0.0, 1.0);
}

static float coverage(float2 cellsFromCentre, float4 shape, float pixelsPerCell) {
    float2 radius = max(shape.xy * 0.5, 0.001);
    float angle = shape.z * M_PI_F;
    float squareness = shape.w;

    float2 along = float2(cos(angle), sin(angle));
    float2 across = float2(-along.y, along.x);
    float2 q = abs(float2(dot(cellsFromCentre, along), dot(cellsFromCentre, across)));

    float oval = (length(q / radius) - 1.0) * min(radius.x, radius.y);
    float rectangle = max(q.x - radius.x, q.y - radius.y);
    float distance = mix(oval, rectangle, squareness);
    return saturate(0.5 - distance * pixelsPerCell);
}

fragment float4 canvasFragment(float4 position [[position]],
                               constant CanvasInput &in [[buffer(0)]],
                               texture2d<float> colours [[texture(0)]],
                               texture2d<float> shapes [[texture(1)]]) {
    float2 cell = (position.xy - in.artworkOrigin) / in.pixelsPerCell + in.cellsBeforeArtwork;
    float4 colour = colours.read(uint2(cell));
    if (colour.a == 0.0) return float4(0.0, 0.0, 0.0, 1.0);

    constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 size = float2(colours.get_width(), colours.get_height());
    float4 blur = colours.sample(smooth, cell / size);
    for (float2 corner : {float2(-1.0, -1.0), float2(1.0, -1.0), float2(-1.0, 1.0), float2(1.0, 1.0)}) {
        blur += colours.sample(smooth, (cell + corner) / size);
    }
    // Dividing by alpha leaves out the empty cells, which would darken the artwork's edges.
    float3 nearby = blur.rgb / blur.a;
    float3 gap = 0.35 * nearby;
    // Squaring means only bright paint glows.
    float3 glow = 0.2 * nearby * nearby;

    float stroke = coverage(fract(cell) - 0.5, shapes.read(uint2(cell)), in.pixelsPerCell);
    return float4(mix(gap, colour.rgb, stroke) + glow, 1.0);
}
