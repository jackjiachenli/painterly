import Metal

final class Renderer {
    private let device: MTLDevice
    var scene: CompiledScene
    private(set) var pond: Pond?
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

    func movePond(in layout: Layout, to seconds: Double, catchingUp limit: Double) {
        guard scene.usesPond else { return pond = nil }
        if pond?.extent != layout.extent { pond = Pond(extent: layout.extent, seed: 1) }
        pond?.margin = layout.margin
        pond?.advance(to: seconds, catchingUp: limit)
    }

    func draw(
        _ layout: Layout, seconds: Double, hour: Double, timeOfYear: TimeOfYear, to target: MTLTexture,
        using commands: MTLCommandBuffer
    ) {
        let cells = cellTextures(size: layout.grid)

        var input = SceneInput(
            extent: layout.extent,
            cellsBeforeArtwork: SIMD2<Float>(layout.cellsBeforeArtwork),
            cellsAlongShortSide: Float(layout.cellsAlongShortSide),
            clock: clock(at: seconds),
            hour: Float(timeOfYear.sunHour(at: hour)),
            season: Int32(Season.allCases.firstIndex(of: timeOfYear.season)!),
            seasonProgress: Float(timeOfYear.progress))
        // Long enough for the slowest frame rate, and too short to see the fish jump.
        movePond(in: layout, to: seconds, catchingUp: 0.25)
        let pondBuffers = pond.map { input.pond.fill(from: $0, device: device) } ?? []
        pass(to: [cells.colours, cells.shapes], using: commands) { encoder in
            encoder.setRenderPipelineState(scene.scenePipeline)
            encoder.useResources(pondBuffers, usage: .read, stages: .fragment)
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

// These must match SceneInput, Pond and CanvasInput in Shaders.

private struct SceneInput {
    var extent: SIMD2<Float>
    var cellsBeforeArtwork: SIMD2<Float>
    var cellsAlongShortSide: Float
    var clock: UInt32
    var hour: Float
    var season: Int32
    var seasonProgress: Float
    var pond = PondInput()
}

private struct PondInput {
    var koi: UInt64 = 0
    var heights: UInt64 = 0
    var size = SIMD2<Int32>()
    var cellsPerUnit: Float = 0
    var koiCount: Int32 = 0

    mutating func fill(from pond: Pond, device: MTLDevice) -> [MTLBuffer] {
        let koi = pond.koi.flatMap { koi in
            koi.spine.flatMap { [$0.position, $0.direction] }
                + [SIMD2(koi.length, koi.depth), SIMD2(koi.effort, koi.beat)]
        }
        let heights = pond.ripples.heights
        let buffers = [
            device.makeBuffer(bytes: koi, length: koi.count * MemoryLayout<SIMD2<Float>>.stride)!,
            device.makeBuffer(bytes: heights, length: heights.count * MemoryLayout<Float>.stride)!,
        ]
        self.koi = buffers[0].gpuAddress
        self.heights = buffers[1].gpuAddress
        size = SIMD2(Int32(pond.ripples.width), Int32(pond.ripples.height))
        cellsPerUnit = Ripples.cellsPerUnit
        koiCount = Int32(pond.koi.count)
        return buffers
    }
}

private struct CanvasInput {
    var artworkOrigin: SIMD2<Float>
    var cellsBeforeArtwork: SIMD2<Float>
    var pixelsPerCell: Float
}
