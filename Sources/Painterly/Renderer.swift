import Foundation
import Metal

final class Renderer {
    private static let cellFormat = MTLPixelFormat.rgba8Unorm

    private let device: MTLDevice
    private let scenePipeline: MTLRenderPipelineState
    private let canvasPipeline: MTLRenderPipelineState
    private var cells: MTLTexture?

    static func defaultDevice() throws -> MTLDevice {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw Failure("This Mac has no Metal graphics device.")
        }
        return device
    }

    init(device: MTLDevice, scene: Scene, canvasFormat: MTLPixelFormat) throws {
        self.device = device

        let shaders = Bundle.resources.resourceURL!.appending(path: "Shaders")
        let prelude = try String(contentsOf: shaders.appending(path: "Scene.metal"), encoding: .utf8)
        let source = try String(contentsOf: scene.url, encoding: .utf8)
        let sceneLibrary = try device.makeLibrary(
            source: "\(prelude)\n#line 1 \"\(scene.url.lastPathComponent)\"\n\(source)", options: nil)
        let canvasLibrary = try device.makeLibrary(
            source: String(contentsOf: shaders.appending(path: "Canvas.metal"), encoding: .utf8), options: nil)

        scenePipeline = try Self.pipeline(device, sceneLibrary, "sceneFragment", Self.cellFormat)
        canvasPipeline = try Self.pipeline(device, canvasLibrary, "canvasFragment", canvasFormat)
    }

    func draw(_ layout: Layout, seconds: Double, to target: MTLTexture, using commands: MTLCommandBuffer) {
        let cells = cellTexture(size: layout.grid)

        var input = SceneInput(
            extent: layout.extent,
            cellsBeforeArtwork: SIMD2<Float>(layout.cellsBeforeArtwork),
            cellsAlongShortSide: Float(layout.cellsAlongShortSide),
            time: Float(seconds))
        pass(to: cells, using: commands) { encoder in
            encoder.setRenderPipelineState(scenePipeline)
            encoder.setFragmentBytes(&input, length: MemoryLayout<SceneInput>.stride, index: 0)
        }

        var canvas = CanvasInput(
            artworkOrigin: SIMD2<Float>(layout.artworkOriginPixels),
            cellsBeforeArtwork: SIMD2<Float>(layout.cellsBeforeArtwork),
            pixelsPerCell: Float(layout.pixelsPerCell))
        pass(to: target, using: commands) { encoder in
            encoder.setRenderPipelineState(canvasPipeline)
            encoder.setFragmentBytes(&canvas, length: MemoryLayout<CanvasInput>.stride, index: 0)
            encoder.setFragmentTexture(cells, index: 0)
        }
    }

    private func cellTexture(size: SIMD2<Int>) -> MTLTexture {
        if let cells, cells.width == size.x, cells.height == size.y { return cells }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.cellFormat, width: size.x, height: size.y, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let texture = device.makeTexture(descriptor: descriptor)!
        cells = texture
        return texture
    }

    private func pass(
        to texture: MTLTexture, using commands: MTLCommandBuffer, configure: (MTLRenderCommandEncoder) -> Void
    ) {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = texture
        descriptor.colorAttachments[0].loadAction = .dontCare
        descriptor.colorAttachments[0].storeAction = .store
        let encoder = commands.makeRenderCommandEncoder(descriptor: descriptor)!
        configure(encoder)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private static func pipeline(
        _ device: MTLDevice, _ library: MTLLibrary, _ fragment: String, _ format: MTLPixelFormat
    ) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullScreenTriangle")
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        descriptor.colorAttachments[0].pixelFormat = format
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }
}

// These two must match the structs of the same name in Shaders.

private struct SceneInput {
    var extent: SIMD2<Float>
    var cellsBeforeArtwork: SIMD2<Float>
    var cellsAlongShortSide: Float
    var time: Float
}

private struct CanvasInput {
    var artworkOrigin: SIMD2<Float>
    var cellsBeforeArtwork: SIMD2<Float>
    var pixelsPerCell: Float
}
