import Foundation

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

let usage = """
    Usage: Painterly                      Show the wallpaper, Control-C to stop
           Painterly snapshot [options]   Save one frame as a PNG

      --scene NAME      A built-in scene, or a path to a .metal file (default Dusk)
      --without OPTION  Turn off one of the scene's options, such as sailingBoat
      --size POINTS     Side of the square, or "fill" for the whole screen (default 480)
      --screen WxH      Include the screen around the square, in points
      --seconds N       How far into the animation (default 0). Fish swim for
                        \(Int(Snapshot.longestSwim)) seconds at most, so later ones show them in the same place
      --hour N          The time of day, from 0 to 24, for scenes that follow it (default 12)
      --season NAME     summer, autumn, winter or spring (default summer). It changes how scenes
                        look, and when the sun rises and sets
      --progress N      How far through the season, from 0 to 1 (default 0.5)
      --output FILE     Where to save the PNG (default snapshots/SCENE.png)
    """

struct SnapshotCommand {
    var snapshot: Snapshot
    var output: URL

    init(arguments: [String]) throws {
        var sceneName = "Dusk"
        var turnedOff: Set<String> = []
        var size = ArtworkSize.square(points: 480)
        var screen: SIMD2<Int>?
        var seconds = 0.0
        var hour = TimeOfDay.noon
        var timeOfYear = TimeOfYear()
        var output: String?

        var remaining = arguments[...]
        while let option = remaining.popFirst() {
            guard let value = remaining.popFirst() else { throw Failure("\(option) needs a value.") }
            switch option {
            case "--scene":
                sceneName = value
            case "--without":
                turnedOff.insert(value)
            case "--size" where value == "fill":
                size = .fillScreen
            case "--size":
                size = .square(points: try Self.number(value, in: 20...4096, for: option))
            case "--screen":
                let sides = try value.split(separator: "x", omittingEmptySubsequences: false)
                    .map { Int(try Self.number(String($0), in: 20...8192, for: option)) }
                guard sides.count == 2 else { throw Failure("--screen needs a size such as 1470x956.") }
                screen = SIMD2(sides[0], sides[1])
            case "--seconds":
                seconds = try Self.number(value, in: 0...1e9, for: option)
            case "--hour":
                hour = try Self.number(value, in: 0...24, for: option)
            case "--season":
                guard let named = Season(rawValue: value.lowercased()) else {
                    let names = Season.allCases.map(\.rawValue).joined(separator: ", ")
                    throw Failure("--season needs one of \(names), not \"\(value)\".")
                }
                timeOfYear.season = named
            case "--progress":
                timeOfYear.progress = try Self.number(value, in: 0...1, for: option)
            case "--output":
                output = value
            default:
                throw Failure("Unknown option \(option).\n\n\(usage)")
            }
        }

        let scene = try Scene.find(sceneName)
        snapshot = Snapshot(
            scene: scene, turnedOff: turnedOff, size: size, screen: screen, seconds: seconds, hour: hour,
            timeOfYear: timeOfYear)
        self.output = URL(filePath: output ?? "snapshots/\(scene.name).png")
    }

    private static func number(_ text: String, in range: ClosedRange<Double>, for option: String) throws -> Double {
        guard let value = Double(text), range.contains(value) else {
            throw Failure("\(option) needs a number from \(range.lowerBound) to \(range.upperBound), not \"\(text)\".")
        }
        return value
    }
}
