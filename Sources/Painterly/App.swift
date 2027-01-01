import AppKit

@MainActor
final class App: NSObject, NSApplicationDelegate {
    private let wallpaper: Wallpaper
    private var statusMenu: StatusMenu?

    init(wallpaper: Wallpaper) {
        self.wallpaper = wallpaper
    }

    func run() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        application.delegate = self
        application.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusMenu = StatusMenu(wallpaper: wallpaper)
        coverScreens()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        coverScreens()
    }

    private func coverScreens() {
        do {
            try wallpaper.coverScreens()
        } catch {
            exit(reporting: error)
        }
    }
}
