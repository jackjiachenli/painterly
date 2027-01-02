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

@Test func frameRateIsRememberedAndStartsAtThirty() {
    defer { UserDefaults.standard.removeObject(forKey: "frameRate") }
    #expect(Settings.frameRate == .medium)

    for rate in FrameRate.allCases {
        Settings.frameRate = rate
        #expect(Settings.frameRate == rate)
    }
}

@Test func seasonIsRememberedAndFollowsTheDateAtFirst() {
    defer { UserDefaults.standard.removeObject(forKey: "season") }
    #expect(Settings.season == nil)

    for season in Season.allCases + [nil] {
        Settings.season = season
        #expect(Settings.season == season)
    }
    UserDefaults.standard.set("monsoon", forKey: "season")
    #expect(Settings.season == nil)
}

@Test func timeOfDayIsRememberedAndFollowsTheClockAtFirst() {
    defer { UserDefaults.standard.removeObject(forKey: "timeOfDay") }
    #expect(Settings.timeOfDay == nil)

    for time in TimeOfDay.allCases + [nil] {
        Settings.timeOfDay = time
        #expect(Settings.timeOfDay == time)
    }
}

@Test func turnedOffOptionsAreRememberedForEachScene() throws {
    defer { UserDefaults.standard.removeObject(forKey: "turnedOff") }
    let dusk = try Scene.named("Dusk")
    let mine = Scene(url: URL(filePath: "/Scenes/Dusk.metal"))

    #expect(dusk.nameOrPath == "Dusk")
    #expect(mine.nameOrPath == "/Scenes/Dusk.metal")
    Settings.remember("sailingBoat", isOn: false, in: dusk)
    Settings.remember("birds", isOn: false, in: dusk)
    #expect(Settings.turnedOff(in: dusk) == ["sailingBoat", "birds"])
    #expect(Settings.turnedOff(in: mine).isEmpty)

    Settings.remember("sailingBoat", isOn: true, in: dusk)
    #expect(Settings.turnedOff(in: dusk) == ["birds"])
}
