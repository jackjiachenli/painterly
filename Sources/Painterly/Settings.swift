import Foundation

enum Settings {
    static var frameRate: FrameRate {
        get { FrameRate(rawValue: UserDefaults.standard.integer(forKey: "frameRate")) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "frameRate") }
    }

    static var scene: String {
        get { UserDefaults.standard.string(forKey: "scene") ?? "Dusk" }
        set { UserDefaults.standard.set(newValue, forKey: "scene") }
    }

    /// Nothing means the season follows the date.
    static var season: Season? {
        get { UserDefaults.standard.string(forKey: "season").flatMap(Season.init) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: "season") }
    }

    /// Nothing means the time of day follows the clock.
    static var timeOfDay: TimeOfDay? {
        get { UserDefaults.standard.string(forKey: "timeOfDay").flatMap(TimeOfDay.init) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: "timeOfDay") }
    }

    static func turnedOff(in scene: Scene) -> Set<String> {
        Set(turnedOff[scene.nameOrPath] ?? [])
    }

    static func remember(_ option: String, isOn: Bool, in scene: Scene) {
        let others = turnedOff(in: scene).subtracting([option])
        turnedOff[scene.nameOrPath] = isOn ? Array(others) : others + [option]
    }

    private static var turnedOff: [String: [String]] {
        get { UserDefaults.standard.dictionary(forKey: "turnedOff") as? [String: [String]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "turnedOff") }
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
