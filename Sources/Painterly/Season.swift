import Foundation

/// These must be in the same order as Season in Shaders/Scene.metal.
enum Season: String, CaseIterable {
    case summer, autumn, winter, spring

    /// Typical clock times in the middle of the United States, to the nearest half hour.
    fileprivate var midSeasonSun: (rises: Double, sets: Double) {
        switch self {
        case .summer: (5.5, 20.5)
        case .autumn: (7, 18.5)
        case .winter: (7, 17)
        case .spring: (6.5, 19.5)
        }
    }

    fileprivate func neighbour(_ step: Int) -> Season {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + step + all.count) % all.count]
    }
}

struct TimeOfYear: Equatable {
    var season = Season.summer
    var progress = 0.5

    /// Stretches the day and the night so that the sun always rises at 6 and sets at 18. Scenes can then
    /// follow the sun without knowing how long the days are.
    func sunHour(at hour: Double) -> Double {
        let (rises, sets) = sun
        let dayLength = sets - rises
        if hour >= rises && hour <= sets {
            return 6 + 12 * (hour - rises) / dayLength
        }
        let sinceSunset = hour > sets ? hour - sets : hour + 24 - sets
        return (18 + 12 * sinceSunset / (24 - dayLength)).truncatingRemainder(dividingBy: 24)
    }

    private var sun: (rises: Double, sets: Double) {
        let here = season.midSeasonSun, next = season.neighbour(progress < 0.5 ? -1 : 1).midSeasonSun
        let share = abs(progress - 0.5)
        return (here.rises + share * (next.rises - here.rises), here.sets + share * (next.sets - here.sets))
    }
}

extension TimeOfYear {
    init(at date: Date, in timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let month = calendar.dateInterval(of: .month, for: date)!
        let monthsSinceDecember = calendar.component(.month, from: date) % 12
        let southernSeason = Season.allCases[monthsSinceDecember / 3]
        season = timeZone.isSouthern ? southernSeason : southernSeason.neighbour(2)
        progress = (Double(monthsSinceDecember % 3) + date.timeIntervalSince(month.start) / month.duration) / 3
    }
}

extension TimeZone {
    var isSouthern: Bool {
        // Older names, such as Australia/Canberra, aren't in the list.
        Self.southernNames.contains(identifier)
            || ["Australia/", "Antarctica/", "NZ"].contains { identifier.hasPrefix($0) }
    }

    /// Each line of the list has tabs between its parts, and a latitude that starts with a minus south of the
    /// equator: NZ -3652+17446 Pacific/Auckland
    private static let southernNames: Set<String> = {
        let list = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        let lines = list.split(separator: "\n").map { $0.split(separator: "\t") }
        return Set(lines.filter { $0.count > 2 && $0[1].hasPrefix("-") }.map { String($0[2]) })
    }()
}
