import Foundation
import Testing
@testable import Painterly

@Test func hourFollowsTheLocalClock() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
    let evening = try Date("2027-01-02T17:30:36+13:00", strategy: .iso8601)
    #expect(abs(TimeOfDay.hour(at: evening, in: calendar) - 17.51) < 0.0001)

    // The night the clocks go forward, 3:30 comes only two and a half hours after midnight.
    let early = try Date("2026-09-27T03:30:00+13:00", strategy: .iso8601)
    #expect(TimeOfDay.hour(at: early, in: calendar) == 3.5)
}

@Test func daysAreLongestInSummerAndShortestInWinter() {
    func hoursOfDaylight(in season: Season) -> Double {
        let middle = TimeOfYear(season: season)
        return stride(from: 0, to: 24, by: 0.1).reduce(0) { $0 + ((6...18).contains(middle.sunHour(at: $1)) ? 0.1 : 0) }
    }
    #expect(abs(hoursOfDaylight(in: .summer) - 15) < 0.2)
    #expect(abs(hoursOfDaylight(in: .autumn) - 11.5) < 0.2)
    #expect(abs(hoursOfDaylight(in: .winter) - 10) < 0.2)
    #expect(abs(hoursOfDaylight(in: .spring) - 13) < 0.2)
}

@Test func seasonsLastThreeMonths() throws {
    let auckland = try #require(TimeZone(identifier: "Pacific/Auckland"))
    func progress(_ date: String) throws -> Double {
        TimeOfYear(at: try Date(date, strategy: .iso8601), in: auckland).progress
    }
    #expect(try progress("2026-09-01T00:00:00+12:00") == 0)
    #expect(try progress("2026-10-16T12:00:00+13:00") == 0.5)
    #expect(try progress("2026-11-30T23:59:59+13:00") > 0.99)
    #expect(try progress("2026-12-01T00:00:00+13:00") == 0)
    #expect(try progress("2027-01-01T00:00:00+13:00") == 1.0 / 3)
}

@Test(arguments: [
    (1, Season.summer, Season.winter), (2, .summer, .winter), (3, .autumn, .spring), (5, .autumn, .spring),
    (6, .winter, .summer), (8, .winter, .summer), (9, .spring, .autumn), (11, .spring, .autumn), (12, .summer, .winter),
]) func seasonsAreOppositeInTheTwoHemispheres(month: Int, southern: Season, northern: Season) throws {
    func timeOfYear(in name: String) throws -> TimeOfYear {
        let timeZone = try #require(TimeZone(identifier: name))
        let date = DateComponents(
            calendar: Calendar(identifier: .gregorian), timeZone: timeZone, year: 2027, month: month, day: 15).date
        return TimeOfYear(at: try #require(date), in: timeZone)
    }
    for name in ["Pacific/Auckland", "Australia/Brisbane", "Australia/Canberra", "America/Sao_Paulo"] {
        #expect(try timeOfYear(in: name).season == southern, "\(name)")
    }
    for name in ["America/New_York", "Europe/London", "Asia/Calcutta", "GMT"] {
        #expect(try timeOfYear(in: name).season == northern, "\(name)")
    }
}

@Test func onlyScenesWithSeasonsCanStayInOne() throws {
    let device = try Renderer.defaultDevice()
    func timeOfYear(in name: String) throws -> TimeOfYear {
        try CompiledScene(.named(name), turnedOff: [], device: device, canvasFormat: .bgra8Unorm).timeOfYear(in: .winter)
    }
    #expect(try timeOfYear(in: "Lakeside") == TimeOfYear(season: .winter, progress: 0.5))
    #expect(try timeOfYear(in: "Koi Pond") != TimeOfYear(season: .winter, progress: 0.5))
}

@Test(arguments: [("Dusk", false, false), ("Koi Pond", false, true), ("Lakeside", true, true)])
@MainActor func menusOnlyOfferWhatTheSceneUses(name: String, seasons: Bool, timeOfDay: Bool) throws {
    let wallpaper = try Wallpaper(scene: .named(name), turnedOff: [])
    #expect(wallpaper.usesSeasons == seasons)
    #expect(wallpaper.usesTimeOfDay == timeOfDay)
}

@Test(arguments: [(Season.summer, Season.autumn), (.autumn, .winter), (.winter, .spring), (.spring, .summer)])
func eachSeasonEndsLikeTheNextOneStarts(season: Season, next: Season) throws {
    for hour in [4.0, 7, 12, 19] {
        let pictures = try [TimeOfYear(season: season, progress: 1), TimeOfYear(season: next, progress: 0)].map {
            try Snapshot(scene: .named("Lakeside"), size: .square(points: 120), hour: hour, timeOfYear: $0)
                .render().dataProvider!.data! as Data
        }
        #expect(zip(pictures[0], pictures[1]).allSatisfy { abs(Int($0) - Int($1)) <= 2 }, "\(hour)")
    }
}

@Test(arguments: Season.allCases) func theSunNeverJumps(season: Season) {
    let middle = TimeOfYear(season: season)
    for hour in stride(from: 0, to: 24, by: 0.01) {
        let change = middle.sunHour(at: hour + 0.01) - middle.sunHour(at: hour)
        #expect((change + 24).truncatingRemainder(dividingBy: 24) < 0.02, "\(hour)")
    }
}

@Test(arguments: ["Koi Pond", "Lakeside"])
func scenesFollowTheTimeOfDayWithoutJumping(name: String) throws {
    func picture(at hour: Double) throws -> Data {
        try Snapshot(scene: .named(name), size: .square(points: 120), seconds: 1, hour: hour)
            .render().dataProvider!.data! as Data
    }
    func clockHour(_ sunHour: Double) -> Double {
        let summer = TimeOfYear(season: .summer)
        return stride(from: 0, to: 24, by: 0.001)
            .min { abs(summer.sunHour(at: $0) - sunHour) < abs(summer.sunHour(at: $1) - sunHour) }!
    }
    func biggestChange(_ a: Data, _ b: Data) -> Int { zip(a, b).map { abs(Int($0) - Int($1)) }.max()! }

    let noon = try picture(at: 12), evening = try picture(at: clockHour(17.5)), midnight = try picture(at: 0)
    #expect(biggestChange(noon, evening) > 50)
    #expect(biggestChange(noon, midnight) > 50)
    #expect(try picture(at: 24) == midnight)

    for hour in [5, 6, 6.5, 6.8, 10, 15, 17.5, 18, 19.5].map(clockHour) {
        #expect(try biggestChange(picture(at: hour - 0.01), picture(at: hour + 0.01)) < 10, "\(hour)")
    }
}
