import AppKit

@MainActor
final class StatusMenu: NSObject {
    private let wallpaper: Wallpaper
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")

    init(wallpaper: Wallpaper) {
        self.wallpaper = wallpaper
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "paintbrush.pointed", accessibilityDescription: "Painterly")

        let menu = NSMenu()
        pauseItem.target = self
        menu.addItem(pauseItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Painterly", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func togglePause() {
        wallpaper.isPaused.toggle()
        pauseItem.title = wallpaper.isPaused ? "Resume" : "Pause"
    }
}
