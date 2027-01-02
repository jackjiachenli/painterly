import Foundation

enum TimeOfDay: String, CaseIterable {
    case sunrise, day, sunset, night

    /// When the scenes show this at its strongest. The sun always rises at 6 and sets at 18, as in `TimeOfYear`.
    var sunHour: Double {
        switch self {
        case .sunrise: 6.5
        case .day: 12
        case .sunset: 17.5
        case .night: 0
        }
    }

    static let noon = 12.0

    static func hour(at date: Date = .now, in calendar: Calendar = .autoupdatingCurrent) -> Double {
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(time.hour!) + Double(time.minute!) / 60 + Double(time.second!) / 3600
    }
}
