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
    private var clock = AnimationClock(startingAt: CACurrentMediaTime())
    private var screenShapes: [ScreenShape] = []
    private var windows: [WallpaperWindow] = []

    init(scene: Scene) throws {
        device = try Renderer.defaultDevice()
        self.scene = scene
    }

    var isPaused: Bool {
        get { clock.isPaused }
        set {
            if newValue {
                clock.pause(at: CACurrentMediaTime())
            } else {
                clock.resume(at: CACurrentMediaTime())
            }
            for window in windows { window.artwork.isAnimating = !newValue }
        }
    }

    func coverScreens() throws {
        // macOS also reports changes that don't matter here, such as the Dock moving.
        let shapes = NSScreen.screens.map { ScreenShape(frame: $0.frame, scale: $0.backingScaleFactor) }
        guard shapes != screenShapes else { return }

        for window in windows {
            window.artwork.isAnimating = false
            window.close()
        }
        windows = try NSScreen.screens.map { screen in
            let artwork = try WallpaperView(
                screen: screen, device: device, scene: scene, size: .square(points: 480),
                sceneTime: { [unowned self] in clock.seconds(at: $0) })
            return WallpaperWindow(screen: screen, artwork: artwork)
        }
        for window in windows {
            window.orderFront(nil)
            window.artwork.draw(at: CACurrentMediaTime())
            window.artwork.isAnimating = !isPaused
        }
        screenShapes = shapes
    }
}
