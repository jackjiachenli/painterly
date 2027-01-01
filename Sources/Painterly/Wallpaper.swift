import AppKit
import QuartzCore

/// Shows the scene on every screen, and keeps up as screens come and go.
@MainActor
final class Wallpaper: NSObject, NSApplicationDelegate {
    private struct ScreenShape: Equatable {
        let frame: CGRect
        let scale: CGFloat
    }

    private let device: MTLDevice
    private let scene: Scene
    private let startTime = CACurrentMediaTime()
    private var screenShapes: [ScreenShape] = []
    private var windows: [WallpaperWindow] = []

    init(scene: Scene) throws {
        device = try Renderer.defaultDevice()
        self.scene = scene
    }

    func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = self
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        coverScreens()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        coverScreens()
    }

    private func coverScreens() {
        // macOS also reports changes that don't matter here, such as the Dock moving.
        let shapes = NSScreen.screens.map { ScreenShape(frame: $0.frame, scale: $0.backingScaleFactor) }
        guard shapes != screenShapes else { return }

        for window in windows {
            window.artwork.stop()
            window.close()
        }
        do {
            windows = try NSScreen.screens.map { screen in
                let artwork = try WallpaperView(
                    screen: screen, device: device, scene: scene, size: .square(points: 480), startTime: startTime)
                return WallpaperWindow(screen: screen, artwork: artwork)
            }
        } catch {
            exit(reporting: error)
        }
        for window in windows {
            window.orderFront(nil)
            window.artwork.start()
        }
        screenShapes = shapes
    }
}
