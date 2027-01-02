import AppKit
import QuartzCore

/// A window that covers one screen, above the desktop picture and below the icons.
final class WallpaperWindow: NSWindow {
    let artwork: WallpaperView

    init(screen: NSScreen, artwork: WallpaperView) {
        self.artwork = artwork
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        // Keep showing when the user picks Hide Others in another app.
        canHide = false
        isReleasedWhenClosed = false
        hasShadow = false
        backgroundColor = .black
        contentView = artwork
    }

    /// Each area with something moving in it, measured from the top left of the main screen like `Coverage`.
    var movingFrames: [CGRect] {
        let mainScreenTop = NSScreen.screens[0].frame.maxY
        return artwork.movingAreas.map { $0.offsetBy(dx: frame.minX, dy: mainScreenTop - frame.maxY) }
    }
}

final class WallpaperView: NSView {
    static let pixelFormat = MTLPixelFormat.bgra8Unorm

    private let metalLayer = CAMetalLayer()
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let renderer: Renderer
    private var layout: Layout
    private let sceneTime: (CFTimeInterval) -> Double
    private let canvas: SIMD2<Int>
    private var displayLink: CADisplayLink?

    init(
        screen: NSScreen, device: MTLDevice, scene: CompiledScene, size: ArtworkSize, season: Season?,
        timeOfDay: TimeOfDay?, sceneTime: @escaping (CFTimeInterval) -> Double
    ) throws {
        guard let commandQueue = device.makeCommandQueue() else {
            throw Failure("Can't start drawing with Metal.")
        }
        self.device = device
        self.commandQueue = commandQueue
        self.scene = scene
        self.sceneTime = sceneTime
        self.size = size
        self.season = season
        self.timeOfDay = timeOfDay
        renderer = Renderer(device: device, scene: scene)

        let scale = screen.backingScaleFactor
        canvas = SIMD2(Int(screen.frame.width * scale), Int(screen.frame.height * scale))
        layout = Layout(canvasPixels: canvas, size: size, pixelsPerPoint: scale)
        super.init(frame: CGRect(origin: .zero, size: screen.frame.size))

        metalLayer.device = device
        metalLayer.pixelFormat = Self.pixelFormat
        // Without this, a wide-gamut display shows the colours far too vivid.
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: canvas.x, height: canvas.y)
        layer = metalLayer
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("WallpaperView is only made in code") }

    /// The artwork and any fish outside it, in points from the view's top left.
    var movingAreas: [CGRect] {
        layout.movingAreas(with: renderer.pond).map { area in
            area.applying(CGAffineTransform(scaleX: 1 / metalLayer.contentsScale, y: 1 / metalLayer.contentsScale))
        }
    }

    var scene: CompiledScene {
        didSet {
            renderer.scene = scene
            drawIfStopped()
        }
    }

    var size: ArtworkSize {
        didSet {
            layout = Layout(canvasPixels: canvas, size: size, pixelsPerPoint: metalLayer.contentsScale)
            drawIfStopped()
        }
    }

    var season: Season? {
        didSet { drawIfStopped() }
    }

    var timeOfDay: TimeOfDay? {
        didSet { drawIfStopped() }
    }

    private func drawIfStopped() {
        if frameRate == nil { draw(at: CACurrentMediaTime()) }
    }

    var frameRate: FrameRate? {
        didSet {
            guard frameRate != oldValue else { return }
            displayLink?.invalidate()
            displayLink = nil
            guard let frameRate else { return }

            let link = displayLink(target: self, selector: #selector(drawFrame))
            let rate = Float(frameRate.rawValue)
            link.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    @objc private func drawFrame(_ link: CADisplayLink) {
        draw(at: link.targetTimestamp)
    }

    func draw(at timestamp: CFTimeInterval) {
        guard let drawable = metalLayer.nextDrawable(), let commands = commandQueue.makeCommandBuffer() else { return }
        let timeOfYear = scene.timeOfYear(in: season)
        let sunHour = timeOfDay?.sunHour ?? timeOfYear.sunHour(at: TimeOfDay.hour())
        renderer.draw(
            layout, seconds: sceneTime(timestamp), sunHour: sunHour, timeOfYear: timeOfYear,
            to: drawable.texture, using: commands)
        commands.present(drawable)
        commands.commit()
    }
}
