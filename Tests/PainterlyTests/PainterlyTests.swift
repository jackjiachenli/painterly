import Metal
import Testing

// Scenes are compiled while the app runs, so people can add one without rebuilding.
@Test func metalCompilesShadersAtRuntime() throws {
    let device = try #require(MTLCreateSystemDefaultDevice())
    let source = "kernel void probe(device float *out [[buffer(0)]]) { out[0] = 1.0; }"
    let library = try device.makeLibrary(source: source, options: nil)
    #expect(library.functionNames == ["probe"])
}
