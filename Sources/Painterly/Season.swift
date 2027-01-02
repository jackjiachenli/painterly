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

struct TimeOfYear {
    var season = Season.summer
    var progress = 0.5

    static func now(in season: Season) -> TimeOfYear {
        TimeOfYear(season: season, progress: progress())
    }

    /// Seasons last three months and change at the start of March, June, September and December, so this is the
    /// same in both hemispheres.
    static func progress(at date: Date = .now, in timeZone: TimeZone = .autoupdatingCurrent) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let month = calendar.dateInterval(of: .month, for: date)!
        let monthsBefore = calendar.component(.month, from: date) % 3
        return (Double(monthsBefore) + date.timeIntervalSince(month.start) / month.duration) / 3
    }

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
