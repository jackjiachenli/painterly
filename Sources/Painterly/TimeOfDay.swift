import Foundation

enum TimeOfDay {
    static let noon = 12.0

    static func hour(at date: Date = .now, in calendar: Calendar = .autoupdatingCurrent) -> Double {
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(time.hour!) + Double(time.minute!) / 60 + Double(time.second!) / 3600
    }
}
