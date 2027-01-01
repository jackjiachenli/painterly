import Foundation

enum Settings {
    static var frameRate: FrameRate {
        get { FrameRate(rawValue: UserDefaults.standard.integer(forKey: "frameRate")) ?? .high }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "frameRate") }
    }
}
