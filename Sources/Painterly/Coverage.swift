import AppKit

enum Coverage {
    /// Tiled windows often leave a thin gap over the artwork. It isn't worth animating for that.
    static let smallestVisibleShare = 0.05

    static func areCovered(_ areas: [CGRect], by windows: [CGRect]) -> Bool {
        areas.allSatisfy { isCovered($0, by: windows) }
    }

    static func isCovered(_ area: CGRect, by windows: [CGRect]) -> Bool {
        let visible = windows.reduce([area]) { pieces, window in
            pieces.flatMap { $0.subtracting(window) }
        }
        let visibleSize = visible.reduce(0) { $0 + $1.width * $1.height }
        return visibleSize <= area.width * area.height * smallestVisibleShare
    }

    /// The frames of other apps' windows, measured from the top left of the main screen.
    ///
    /// macOS can tell a window when it's covered, but always says so for windows at desktop level.
    /// This list doesn't say which parts of a window are see-through, so they count as solid. While
    /// showing the desktop, the Dock adds a see-through window over the whole screen. It sits
    /// above the level of dialogs, so nothing above that counts.
    static func ordinaryWindows(in list: [[CFString: Any]] = windowsOnScreen()) -> [CGRect] {
        let levels = CGWindowLevelForKey(.normalWindow)...CGWindowLevelForKey(.modalPanelWindow)
        return list.compactMap { window in
            guard let level = window[kCGWindowLayer] as? CGWindowLevel, levels.contains(level),
                let alpha = window[kCGWindowAlpha] as? Double, alpha > 0.9,
                let bounds = window[kCGWindowBounds] as? NSDictionary
            else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
    }

    private static func windowsOnScreen() -> [[CFString: Any]] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        return CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]] ?? []
    }
}

extension CGRect {
    fileprivate func subtracting(_ other: CGRect) -> [CGRect] {
        let hole = intersection(other)
        guard !hole.isEmpty else { return [self] }
        return [
            CGRect(x: minX, y: minY, width: width, height: hole.minY - minY),
            CGRect(x: minX, y: hole.maxY, width: width, height: maxY - hole.maxY),
            CGRect(x: minX, y: hole.minY, width: hole.minX - minX, height: hole.height),
            CGRect(x: hole.maxX, y: hole.minY, width: maxX - hole.maxX, height: hole.height),
        ].filter { !$0.isEmpty }
    }
}
