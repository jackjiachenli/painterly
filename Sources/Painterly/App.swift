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
        wallpaper.frameRate = Settings.frameRate
        wallpaper.size = Settings.size
        wallpaper.season = Settings.season
        wallpaper.timeOfDay = Settings.timeOfDay
        let menu = StatusMenu(wallpaper: wallpaper)
        statusMenu = menu
        wallpaper.followLowPowerMode()
        // Before covering the screens, so that the default scene doesn't flash up first.
        let problem = Result {
            let scene = try Scene.find(Settings.scene)
            try wallpaper.show(scene, turnedOff: Settings.turnedOff(in: scene))
        }
        watchForChanges()
        coverScreens()
        if case .failure(let error) = problem { menu.report(error) }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        coverScreens()
    }

    private func watchForChanges() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) { $0.followReduceMotion() }
        wallpaper.followReduceMotion()

        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.update { $0.isScreenAsleep = true } }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.update { $0.isScreenAsleep = false } }

        // Apple doesn't document these two, but there's no public way to know about the lock screen.
        let system = DistributedNotificationCenter.default()
        observe(system, Notification.Name("com.apple.screenIsLocked")) { $0.update { $0.isScreenLocked = true } }
        observe(system, Notification.Name("com.apple.screenIsUnlocked")) { $0.update { $0.isScreenLocked = false } }

        observe(.default, .NSProcessInfoPowerStateDidChange) { $0.followLowPowerMode() }

        observe(workspace, NSWorkspace.didActivateApplicationNotification) { $0.checkCoverage() }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.checkCoverage() }
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ respond: @escaping @MainActor (Wallpaper) -> Void
    ) {
        center.addObserver(forName: name, object: nil, queue: .main) { [wallpaper] _ in
            MainActor.assumeIsolated { respond(wallpaper) }
        }
    }

    private func coverScreens() {
        do {
            try wallpaper.coverScreens()
        } catch {
            exit(reporting: error)
        }
    }
}
