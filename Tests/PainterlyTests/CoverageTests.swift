import CoreGraphics
import Testing
@testable import Painterly

private let artwork = CGRect(x: 495, y: 238, width: 480, height: 480)

@Test func artworkIsCoveredOnlyWhenHardlyAnyIsShowing() {
    let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
    let leftHalf = CGRect(x: 8, y: 40, width: 723, height: 907)
    let rightHalf = CGRect(x: 739, y: 40, width: 723, height: 907)
    let parkedOffScreen = CGRect(x: 1469, y: 924, width: 1454, height: 907)

    #expect(!Coverage.isCovered(artwork, by: []))
    #expect(!Coverage.isCovered(artwork, by: [parkedOffScreen]))
    #expect(!Coverage.isCovered(artwork, by: [leftHalf]))
    #expect(Coverage.isCovered(artwork, by: [screen]))
    #expect(Coverage.isCovered(artwork, by: [leftHalf, rightHalf]))
}

@Test func everyAreaHasToBeCovered() {
    let fish = CGRect(x: 1100, y: 300, width: 60, height: 40)
    #expect(!Coverage.areCovered([artwork, fish], by: [artwork]))
    #expect(!Coverage.areCovered([artwork, fish], by: [fish]))
    #expect(Coverage.areCovered([artwork, fish], by: [artwork, fish]))
}

@Test func overlappingWindowsAreCountedOnce() {
    let most = artwork.insetBy(dx: 0, dy: 40)
    #expect(!Coverage.isCovered(artwork, by: [most, most, most, most]))
}

@Test func aWindowInTheMiddleLeavesTheEdgesShowing() {
    #expect(!Coverage.isCovered(artwork, by: [artwork.insetBy(dx: 20, dy: 20)]))
    #expect(Coverage.isCovered(artwork, by: [artwork.insetBy(dx: 2, dy: 2)]))
}

@Test func theSmallestVisibleShareStillCountsAsCovered() {
    #expect(Coverage.isCovered(artwork, by: [artwork.offsetBy(dx: 24, dy: 0)]))
    #expect(!Coverage.isCovered(artwork, by: [artwork.offsetBy(dx: 25, dy: 0)]))
}

@Test func onlyOrdinaryWindowsCount() {
    func window(level: CGWindowLevel, alpha: Double = 1) -> [CFString: Any] {
        [kCGWindowLayer: level, kCGWindowAlpha: alpha, kCGWindowBounds: artwork.dictionaryRepresentation]
    }
    let dockOverlayWhileShowingTheDesktop = window(level: 18)
    let normal = window(level: 0)
    let floating = window(level: 3)
    let dialog = window(level: 8)

    #expect(Coverage.ordinaryWindows(in: [dockOverlayWhileShowingTheDesktop]).isEmpty)
    #expect(Coverage.ordinaryWindows(in: [window(level: 0, alpha: 0.5)]).isEmpty)
    #expect(Coverage.ordinaryWindows(in: [normal, floating, dialog]) == [artwork, artwork, artwork])
}
