import Metal

final class Renderer {
    private let device: MTLDevice
    private let scene: CompiledScene
    private var cells: (colours: MTLTexture, shapes: MTLTexture)?

    static func defaultDevice() throws -> MTLDevice {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw Failure("This Mac has no Metal graphics device.")
        }
        return device
    }

    init(device: MTLDevice, scene: CompiledScene) {
        self.device = device
        self.scene = scene
    }

    func draw(_ layout: Layout, seconds: Double, to target: MTLTexture, using commands: MTLCommandBuffer) {
        let cells = cellTextures(size: layout.grid)

        var input = SceneInput(
            extent: layout.extent,
            cellsBeforeArtwork: SIMD2<Float>(layout.cellsBeforeArtwork),
            cellsAlongShortSide: Float(layout.cellsAlongShortSide),
            clock: clock(at: seconds))
        pass(to: [cells.colours, cells.shapes], using: commands) { encoder in
            encoder.setRenderPipelineState(scene.scenePipeline)
            encoder.setFragmentBytes(&input, length: MemoryLayout<SceneInput>.stride, index: 0)
        }

        var canvas = CanvasInput(
            artworkOrigin: SIMD2<Float>(layout.artworkOriginPixels),
            cellsBeforeArtwork: SIMD2<Float>(layout.cellsBeforeArtwork),
            pixelsPerCell: Float(layout.pixelsPerCell))
        pass(to: [target], using: commands) { encoder in
            encoder.setRenderPipelineState(scene.canvasPipeline)
            encoder.setFragmentBytes(&canvas, length: MemoryLayout<CanvasInput>.stride, index: 0)
            encoder.setFragmentTexture(cells.colours, index: 0)
            encoder.setFragmentTexture(cells.shapes, index: 1)
        }
    }

    private func cellTextures(size: SIMD2<Int>) -> (colours: MTLTexture, shapes: MTLTexture) {
        if let cells, cells.colours.width == size.x, cells.colours.height == size.y { return cells }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: CompiledScene.cellFormat, width: size.x, height: size.y, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let textures = (
            colours: device.makeTexture(descriptor: descriptor)!, shapes: device.makeTexture(descriptor: descriptor)!)
        cells = textures
        return textures
    }

    private func pass(
        to textures: [MTLTexture], using commands: MTLCommandBuffer, configure: (MTLRenderCommandEncoder) -> Void
    ) {
        let descriptor = MTLRenderPassDescriptor()
        for (index, texture) in textures.enumerated() {
            descriptor.colorAttachments[index].texture = texture
            descriptor.colorAttachments[index].loadAction = .dontCare
            descriptor.colorAttachments[index].storeAction = .store
        }
        let encoder = commands.makeRenderCommandEncoder(descriptor: descriptor)!
        configure(encoder)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }
}

/// A Float would get too coarse for smooth motion after a few days, so scenes get a whole
/// number that goes round once every 24 hours.
private func clock(at seconds: Double) -> UInt32 {
    UInt32(truncatingIfNeeded: Int64(seconds / 86400 * 0x1p32))
}

// These two must match the structs of the same name in Shaders.

private struct SceneInput {
    var extent: SIMD2<Float>
    var cellsBeforeArtwork: SIMD2<Float>
    var cellsAlongShortSide: Float
    var clock: UInt32
}

private struct CanvasInput {
    var artworkOrigin: SIMD2<Float>
    var cellsBeforeArtwork: SIMD2<Float>
    var pixelsPerCell: Float
}
