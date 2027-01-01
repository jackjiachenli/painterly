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

fragment float4 canvasFragment(float4 position [[position]],
                               constant CanvasInput &in [[buffer(0)]],
                               texture2d<float> cells [[texture(0)]]) {
    float2 cell = (position.xy - in.artworkOrigin) / in.pixelsPerCell + in.cellsBeforeArtwork;
    return cells.read(uint2(cell));
}
