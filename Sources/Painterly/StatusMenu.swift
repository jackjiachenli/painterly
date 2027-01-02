import AppKit
import ServiceManagement

@MainActor
final class StatusMenu: NSObject {
    private let wallpaper: Wallpaper
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
    private let sceneMenu = NSMenu()
    private let sizeMenu = NSMenu()
    private let sizeSlider = NSSlider()
    private let seasonItem = NSMenuItem(title: "Season", action: nil, keyEquivalent: "")
    private let seasonMenu = NSMenu()
    private let frameRateMenu = NSMenu()
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleOpenAtLogin), keyEquivalent: "")

    init(wallpaper: Wallpaper) {
        self.wallpaper = wallpaper
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "paintbrush.pointed", accessibilityDescription: "Painterly")

        sceneMenu.delegate = self
        fillSizeMenu()
        fillSeasonMenu()
        for rate in FrameRate.allCases.reversed() {
            let item = NSMenuItem(title: "\(rate.rawValue) fps", action: #selector(chooseFrameRate), keyEquivalent: "")
            item.target = self
            item.tag = rate.rawValue
            frameRateMenu.addItem(item)
        }
        showFrameRate()

        let menu = NSMenu()
        menu.delegate = self
        pauseItem.target = self
        menu.addItem(pauseItem)
        menu.addItem(withTitle: "Scene", action: nil, keyEquivalent: "").submenu = sceneMenu
        menu.addItem(withTitle: "Size", action: nil, keyEquivalent: "").submenu = sizeMenu
        seasonItem.submenu = seasonMenu
        menu.addItem(seasonItem)
        let frameRateItem = menu.addItem(withTitle: "Frame Rate", action: nil, keyEquivalent: "")
        frameRateItem.submenu = frameRateMenu
        menu.addItem(.separator())
        loginItem.target = self
        // Only an app can open at login, and `swift run` starts a bare program.
        loginItem.isHidden = Bundle.main.bundleIdentifier == nil
        menu.addItem(loginItem)
        menu.addItem(withTitle: "Quit Painterly", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        statusItem.menu = menu
    }

    private func fillSceneMenu() {
        sceneMenu.removeAllItems()
        addScenes((try? Scene.bundled()) ?? [])
        addScenes((try? Scene.scenes(in: Scene.userFolder)) ?? [])
        addOptions()
        let item = sceneMenu.addItem(withTitle: "Open Scenes Folder", action: #selector(openFolder), keyEquivalent: "")
        item.target = self
    }

    private func addScenes(_ scenes: [Scene]) {
        guard !scenes.isEmpty else { return }
        for scene in scenes {
            let item = sceneMenu.addItem(withTitle: scene.name, action: #selector(chooseScene), keyEquivalent: "")
            item.target = self
            item.representedObject = scene
            item.state = scene == wallpaper.scene ? .on : .off
        }
        sceneMenu.addItem(.separator())
    }

    private func addOptions() {
        guard !wallpaper.options.isEmpty else { return }
        sceneMenu.addItem(.sectionHeader(title: "\(wallpaper.scene.name) Options"))
        for option in wallpaper.options {
            let item = sceneMenu.addItem(withTitle: option.title, action: #selector(toggleOption), keyEquivalent: "")
            item.target = self
            item.representedObject = option
            item.state = option.isOn ? .on : .off
        }
        sceneMenu.addItem(.separator())
    }

    @objc private func chooseScene(_ item: NSMenuItem) {
        guard let scene = item.representedObject as? Scene else { return }
        do {
            try wallpaper.show(scene, turnedOff: Settings.turnedOff(in: scene))
            Settings.scene = scene.nameOrPath
        } catch {
            report(error)
        }
    }

    @objc private func toggleOption(_ item: NSMenuItem) {
        guard let option = item.representedObject as? CompiledScene.Option else { return }
        do {
            try wallpaper.turn(option, on: !option.isOn)
            Settings.remember(option.name, isOn: !option.isOn, in: wallpaper.scene)
        } catch {
            report(error)
        }
    }

    func report(_ error: any Error) {
        let alert = NSAlert()
        alert.messageText = "Painterly can\u{2019}t show that scene"
        alert.informativeText = error.localizedDescription
        NSApp.activate()
        alert.runModal()
    }

    @objc private func openFolder() {
        do {
            try FileManager.default.createDirectory(at: Scene.userFolder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(Scene.userFolder)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func fillSizeMenu() {
        let sizes: [(String, ArtworkSize)] = [
            ("Small", .small), ("Medium", .medium), ("Large", .large), ("Fill Screen", .fillScreen),
        ]
        // A menu only leaves room for ticks while something is ticked. Without this, the titles
        // would jump sideways each time the slider passes one of these sizes.
        let blankTick = NSImage(size: NSImage(named: NSImage.menuOnStateTemplateName)!.size)
        for (title, size) in sizes {
            let item = sizeMenu.addItem(withTitle: title, action: #selector(chooseSize), keyEquivalent: "")
            item.target = self
            item.representedObject = size
            item.offStateImage = blankTick
        }

        sizeSlider.target = self
        sizeSlider.action = #selector(slideSize)
        sizeSlider.setAccessibilityLabel("Size")
        sizeSlider.frame = CGRect(x: 14, y: 4, width: 172, height: 24)
        sizeSlider.autoresizingMask = .width
        let sliderItem = NSMenuItem()
        sliderItem.view = NSView(frame: CGRect(x: 0, y: 0, width: 200, height: 32))
        sliderItem.view?.autoresizingMask = .width
        sliderItem.view?.addSubview(sizeSlider)
        sizeMenu.addItem(.separator())
        sizeMenu.addItem(sliderItem)
        sizeMenu.delegate = self
    }

    @objc private func chooseSize(_ item: NSMenuItem) {
        guard let size = item.representedObject as? ArtworkSize else { return }
        setSize(size)
    }

    @objc private func slideSize(_ slider: NSSlider) {
        setSize(.squareWithEvenCells(upTo: slider.doubleValue))
    }

    private func setSize(_ size: ArtworkSize) {
        guard size != wallpaper.size else { return }
        wallpaper.size = size
        Settings.size = size
        showSize()
    }

    private func showSize() {
        for item in sizeMenu.items {
            item.state = item.representedObject as? ArtworkSize == wallpaper.size ? .on : .off
        }
    }

    private func fillSeasonMenu() {
        addSeason("By Date", nil)
        seasonMenu.addItem(.separator())
        for season in Season.allCases {
            addSeason(season.rawValue.capitalized, season)
        }
        showSeason()
    }

    private func addSeason(_ title: String, _ season: Season?) {
        let item = seasonMenu.addItem(withTitle: title, action: #selector(chooseSeason), keyEquivalent: "")
        item.target = self
        item.representedObject = season
    }

    @objc private func chooseSeason(_ item: NSMenuItem) {
        wallpaper.season = item.representedObject as? Season
        Settings.season = wallpaper.season
        showSeason()
    }

    private func showSeason() {
        for item in seasonMenu.items where !item.isSeparatorItem {
            item.state = item.representedObject as? Season == wallpaper.season ? .on : .off
        }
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

    @objc private func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            // Once it's been turned off in System Settings, it can only be turned back on there.
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}

extension StatusMenu: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === sceneMenu {
            fillSceneMenu()
        } else if menu === sizeMenu {
            updateSizeMenu()
        } else {
            seasonItem.isHidden = !wallpaper.usesSeasons
            // macOS gives Quit an icon, and puts ticks in a column of their own beside it. Using an
            // image for the tick lines the two up.
            let isOn = SMAppService.mainApp.status == .enabled
            let tick = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "On")!
            loginItem.image = isOn ? tick : NSImage(size: tick.size)
        }
    }

    private func updateSizeMenu() {
        let shortSides = NSScreen.screens.map { min($0.frame.width, $0.frame.height) }
        sizeSlider.minValue = ArtworkSize.smallestSide
        sizeSlider.maxValue = shortSides.max() ?? ArtworkSize.smallestSide
        switch wallpaper.size {
        case .square(let points): sizeSlider.doubleValue = points
        case .fillScreen: sizeSlider.doubleValue = sizeSlider.maxValue
        }
        showSize()
    }
}
