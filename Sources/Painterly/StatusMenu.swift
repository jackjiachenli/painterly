import AppKit

@MainActor
final class StatusMenu: NSObject {
    private let wallpaper: Wallpaper
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
    private let frameRateMenu = NSMenu()

    init(wallpaper: Wallpaper) {
        self.wallpaper = wallpaper
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "paintbrush.pointed", accessibilityDescription: "Painterly")

        for rate in FrameRate.allCases.reversed() {
            let item = NSMenuItem(title: "\(rate.rawValue) fps", action: #selector(chooseFrameRate), keyEquivalent: "")
            item.target = self
            item.tag = rate.rawValue
            frameRateMenu.addItem(item)
        }
        showFrameRate()

        let menu = NSMenu()
        pauseItem.target = self
        menu.addItem(pauseItem)
        let frameRateItem = menu.addItem(withTitle: "Frame Rate", action: nil, keyEquivalent: "")
        frameRateItem.submenu = frameRateMenu
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Painterly", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func chooseFrameRate(_ item: NSMenuItem) {
        guard let rate = FrameRate(rawValue: item.tag) else { return }
        wallpaper.frameRate = rate
        Settings.frameRate = rate
        showFrameRate()
    }

    private func showFrameRate() {
        for item in frameRateMenu.items {
            item.state = item.tag == wallpaper.frameRate.rawValue ? .on : .off
        }
    }

    @objc private func togglePause() {
        wallpaper.isPaused.toggle()
        pauseItem.title = wallpaper.isPaused ? "Resume" : "Pause"
    }
}
