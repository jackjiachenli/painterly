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
    private let scene: Scene
    private var playback = Playback(startingAt: CACurrentMediaTime())
    private var screenShapes: [ScreenShape] = []
    private var windows: [WallpaperWindow] = []
    private var coverageTimer: Timer?

    init(scene: Scene) throws {
        device = try Renderer.defaultDevice()
        self.scene = scene
    }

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
                screen: screen, device: device, scene: scene, size: size,
                sceneTime: { [unowned self] in playback.seconds(at: $0) })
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

    func followLowPowerMode() {
        update { $0.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }

    func checkCoverage() {
        guard playback.canPlay else { return }
        let otherWindows = Coverage.ordinaryWindows()
        let covered = windows.map { Coverage.isCovered($0.artworkFrame, by: otherWindows) }
        if covered != playback.coveredScreens {
            update { $0.coveredScreens = covered }
        }
    }

    func update(_ change: (inout Playback) -> Void) {
        playback.update(at: CACurrentMediaTime(), change)
        for (index, window) in windows.enumerated() {
            window.artwork.frameRate = playback.frameRate(onScreen: index)
        }
        watchCoverage(playback.canPlay)
    }

    /// Apps need Accessibility permission to be told when other apps' windows move, so this
    /// looks regularly instead of asking for it.
    private func watchCoverage(_ isWatching: Bool) {
        guard isWatching != (coverageTimer != nil) else { return }
        coverageTimer?.invalidate()
        coverageTimer = nil
        if isWatching {
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkCoverage() }
            }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            coverageTimer = timer
        }
    }
}
