import AppKit
import QuartzCore

/// Shows the scene on every screen, and keeps up as screens come and go.
@MainActor
final class Wallpaper {
    private struct ScreenShape: Equatable {
        let frame: CGRect
        let scale: CGFloat
    }

    private let device: MTLDevice
    private var compiledScene: CompiledScene
    private var lastSeenContents: Data
    var sceneWasEdited: ((Data) -> Void)?
    private var playback = Playback(startingAt: CACurrentMediaTime())
    private var screenShapes: [ScreenShape] = []
    private var windows: [WallpaperWindow] = []
    private var checkTimer: Timer?

    init(scene: Scene, turnedOff: Set<String>) throws {
        device = try Renderer.defaultDevice()
        compiledScene = try CompiledScene(
            scene, turnedOff: turnedOff, device: device, canvasFormat: WallpaperView.pixelFormat)
        lastSeenContents = compiledScene.contents
    }

    var scene: Scene { compiledScene.scene }

    var options: [CompiledScene.Option] { compiledScene.options }

    var usesSeasons: Bool { compiledScene.usesSeasons }

    var usesTimeOfDay: Bool { compiledScene.usesTimeOfDay }

    func show(_ scene: Scene, contents: Data? = nil, turnedOff: Set<String>) throws {
        try show(CompiledScene(
            scene, contents: contents, turnedOff: turnedOff, device: device, canvasFormat: WallpaperView.pixelFormat))
        lastSeenContents = compiledScene.contents
    }

    func checkForEdits() {
        // The file can be missing for a moment while an editor saves it.
        guard !scene.isBuiltIn,
              let file = try? Data(contentsOf: scene.url), file != lastSeenContents else { return }
        lastSeenContents = file
        sceneWasEdited?(file)
    }

    func turn(_ option: CompiledScene.Option, on isOn: Bool) throws {
        try show(compiledScene.turning(option, on: isOn))
    }

    private func show(_ compiled: CompiledScene) throws {
        try rehearse(compiled)
        compiledScene = compiled
        updateChecks()
        for window in windows {
            window.artwork.scene = compiledScene
        }
    }

    /// Draws one frame out of sight, filling the biggest screen. macOS stops a shader that runs for
    /// too long, which would leave the wallpaper blank, so it's better to find out beforehand.
    private func rehearse(_ compiled: CompiledScene) throws {
        let sizes = NSScreen.screens.map { ($0.frame.size, $0.backingScaleFactor) }
        guard let (size, scale) = sizes.max(by: { $0.0.width * $0.0.height < $1.0.width * $1.0.height }) else { return }
        let canvas = SIMD2(Int(size.width * scale), Int(size.height * scale))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: WallpaperView.pixelFormat, width: canvas.x, height: canvas.y, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .private
        guard let target = device.makeTexture(descriptor: descriptor), let queue = device.makeCommandQueue()
        else { throw Failure("Not enough graphics memory to try out the scene.") }

        let layout = Layout(canvasPixels: canvas, size: .fillScreen, pixelsPerPoint: scale)
        let renderer = Renderer(device: device, scene: compiled)
        let slowestFrame = 1 / Double(FrameRate.low.rawValue)
        // Something else using the GPU can make a good scene slow, or even fail, so try a few times.
        for _ in 1...3 {
            guard let commands = queue.makeCommandBuffer() else { continue }
            renderer.draw(
                layout, seconds: 0, sunHour: TimeOfDay.day.sunHour, timeOfYear: compiled.timeOfYear(in: season),
                to: target, using: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if commands.error == nil, commands.gpuEndTime - commands.gpuStartTime < slowestFrame { return }
        }
        throw Failure("\(compiled.scene.url.lastPathComponent) takes too long to draw. Look for loops that run too many times.")
    }

    var playbackStatus: String { playback.status }
    var playbackStatusChanged: ((String) -> Void)?

    var isPaused: Bool {
        get { playback.isPaused }
        set { update { $0.isPaused = newValue } }
    }

    var frameRate: FrameRate {
        get { playback.frameRate }
        set { update { $0.frameRate = newValue } }
    }

    var size = ArtworkSize.medium {
        didSet {
            for window in windows {
                window.artwork.size = size
            }
            checkCoverage()
        }
    }

    var season: Season? {
        didSet {
            for window in windows {
                window.artwork.season = season
            }
        }
    }

    var timeOfDay: TimeOfDay? {
        didSet {
            for window in windows {
                window.artwork.timeOfDay = timeOfDay
            }
        }
    }

    func coverScreens() throws {
        // macOS also reports changes that don't matter here, such as the Dock moving.
        let shapes = NSScreen.screens.map { ScreenShape(frame: $0.frame, scale: $0.backingScaleFactor) }
        guard shapes != screenShapes else { return }

        for window in windows {
            window.artwork.frameRate = nil
            window.close()
        }
        windows = try NSScreen.screens.map { screen in
            let artwork = try WallpaperView(
                screen: screen, device: device, scene: compiledScene, size: size, season: season,
                timeOfDay: timeOfDay, sceneTime: { [unowned self] in playback.seconds(at: $0) })
            return WallpaperWindow(screen: screen, artwork: artwork)
        }
        for window in windows {
            window.orderFront(nil)
            window.artwork.draw(at: CACurrentMediaTime())
        }
        screenShapes = shapes
        update { $0.coveredScreens = windows.map { _ in false } }
        checkCoverage()
    }

    func followReduceMotion() {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard playback.reduceMotion != reduceMotion else { return }
        update { $0.reduceMotion = reduceMotion }
        checkCoverage()
    }

    func followLowPowerMode() {
        update { $0.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }

    func checkCoverage() {
        guard playback.canPlay else { return }
        let otherWindows = Coverage.ordinaryWindows()
        let covered = windows.map { Coverage.areCovered($0.movingFrames, by: otherWindows) }
        if covered != playback.coveredScreens {
            update { $0.coveredScreens = covered }
        }
    }

    func update(_ change: (inout Playback) -> Void) {
        let previousStatus = playback.status
        playback.update(at: CACurrentMediaTime(), change)
        for (index, window) in windows.enumerated() {
            window.artwork.frameRate = playback.frameRate(onScreen: index)
        }
        updateChecks()
        if playback.status != previousStatus { playbackStatusChanged?(playback.status) }
    }

    /// Apps need Accessibility permission to be told when other apps' windows move, so this
    /// looks regularly instead of asking for it.
    private func updateChecks() {
        let isChecking = playback.canPlay || (playback.canCheckForEdits && !scene.isBuiltIn)
        guard isChecking != (checkTimer != nil) else { return }
        checkTimer?.invalidate()
        checkTimer = nil
        if isChecking {
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.checkCoverage()
                    self?.checkForEdits()
                }
            }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            checkTimer = timer
        }
    }
}
