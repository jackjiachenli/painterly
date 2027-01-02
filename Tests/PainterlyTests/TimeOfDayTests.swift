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

@Test(arguments: ["Koi Pond", "Lakeside"])
func scenesFollowTheTimeOfDayWithoutJumping(name: String) throws {
    func picture(at hour: Double, without turnedOff: Set<String> = []) throws -> Data {
        try Snapshot(scene: .named(name), turnedOff: turnedOff, size: .square(points: 120), seconds: 1, hour: hour)
            .render().dataProvider!.data! as Data
    }
    func biggestChange(_ a: Data, _ b: Data) -> Int { zip(a, b).map { abs(Int($0) - Int($1)) }.max()! }

    let noon = try picture(at: 12), evening = try picture(at: 17.5), midnight = try picture(at: 0)
    #expect(biggestChange(noon, evening) > 50)
    #expect(biggestChange(noon, midnight) > 50)
    #expect(try picture(at: 24) == midnight)
    #expect(try picture(at: 0, without: ["timeOfDay"]) == picture(at: 12, without: ["timeOfDay"]))

    for hour in [5, 6.5, 6.8, 10, 15, 17.5, 19.5] {
        #expect(try biggestChange(picture(at: hour - 0.01), picture(at: hour + 0.01)) < 10, "\(hour)")
    }
}
