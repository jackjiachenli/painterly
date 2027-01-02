import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

struct Snapshot {
    static let pixelsPerPoint = 2.0
    static let longestSwim = 60.0

    var scene: Scene
    var turnedOff: Set<String> = []
    var size = ArtworkSize.square(points: 480)
    var screen: SIMD2<Int>?
    var seconds = 0.0
    var hour = TimeOfDay.noon
    var timeOfYear = TimeOfYear()

    func render() throws -> CGImage {
        let device = try Renderer.defaultDevice()
        let canvas: SIMD2<Int>
        switch (screen, size) {
        case (let screen?, _): canvas = screen &* Int(Self.pixelsPerPoint)
        case (nil, .square(let side)): canvas = SIMD2(repeating: Int((side * Self.pixelsPerPoint).rounded()))
        case (nil, .fillScreen): throw Failure("--size fill also needs --screen.")
        }
        let layout = Layout(canvasPixels: canvas, size: size, pixelsPerPoint: Self.pixelsPerPoint)

        let format = MTLPixelFormat.rgba8Unorm
        let compiled = try CompiledScene(scene, turnedOff: turnedOff, device: device, canvasFormat: format)
        if let unknown = turnedOff.subtracting(compiled.options.map(\.name)).min() {
            throw Failure("\(scene.name) doesn't have an option called \(unknown).")
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: canvas.x, height: canvas.y, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .private
        let bytesPerRow = canvas.x * 4
        guard let target = device.makeTexture(descriptor: descriptor),
            let pixels = device.makeBuffer(length: bytesPerRow * canvas.y, options: .storageModeShared),
            let commands = device.makeCommandQueue()?.makeCommandBuffer()
        else { throw Failure("Not enough graphics memory for the image.") }

        let renderer = Renderer(device: device, scene: compiled)
        renderer.movePond(in: layout, to: seconds, catchingUp: Self.longestSwim)
        renderer.draw(
            layout, seconds: seconds, sunHour: timeOfYear.sunHour(at: hour), timeOfYear: timeOfYear, to: target,
            using: commands)
        let blit = commands.makeBlitCommandEncoder()!
        blit.copy(
            from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: canvas.x, height: canvas.y, depth: 1),
            to: pixels, destinationOffset: 0, destinationBytesPerRow: bytesPerRow,
            destinationBytesPerImage: pixels.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        if let error = commands.error { throw error }

        let data = Data(bytes: pixels.contents(), count: pixels.length)
        return CGImage(
            width: canvas.x, height: canvas.y, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false,
            intent: .defaultIntent)!
    }

    func write(to url: URL) throws {
        let image = try render()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw Failure("Can't write to \(url.path).") }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else { throw Failure("Can't write to \(url.path).") }
    }
}
