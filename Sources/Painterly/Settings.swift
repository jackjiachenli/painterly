import Foundation

enum Settings {
    static var frameRate: FrameRate {
        get { FrameRate(rawValue: UserDefaults.standard.integer(forKey: "frameRate")) ?? .high }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "frameRate") }
    }

    static var scene: String {
        get { UserDefaults.standard.string(forKey: "scene") ?? "Dusk" }
        set { UserDefaults.standard.set(newValue, forKey: "scene") }
    }

    static var size: ArtworkSize {
        get {
            switch UserDefaults.standard.object(forKey: "size") {
            case "fill" as String: .fillScreen
            case let points as Double where points >= ArtworkSize.smallestSide: .square(points: points)
            default: .medium
            }
        }
        set {
            switch newValue {
            case .square(let points): UserDefaults.standard.set(points, forKey: "size")
            case .fillScreen: UserDefaults.standard.set("fill", forKey: "size")
            }
        }
    }
}
