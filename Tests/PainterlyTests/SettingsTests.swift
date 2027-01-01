import Foundation
import Testing
@testable import Painterly

@Test func sizeIsRememberedAndBadValuesAreIgnored() {
    defer { UserDefaults.standard.removeObject(forKey: "size") }
    #expect(Settings.size == .medium)

    for size in [ArtworkSize.small, .square(points: 612), .fillScreen] {
        Settings.size = size
        #expect(Settings.size == size)
    }
    for bad in [0, -50, "huge"] as [Any] {
        UserDefaults.standard.set(bad, forKey: "size")
        #expect(Settings.size == .medium)
    }
}
