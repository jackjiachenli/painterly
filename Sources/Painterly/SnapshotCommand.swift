import Foundation

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

let usage = """
    Usage: Painterly snapshot [options]

      --scene NAME      A built-in scene, or a path to a .metal file (default Dusk)
      --size POINTS     Side of the square, or "fill" for the whole screen (default 480)
      --screen WxH      Include the screen around the square, in points
      --seconds N       How far into the animation (default 0)
      --output FILE     Where to save the PNG (default snapshots/SCENE.png)
    """

struct SnapshotCommand {
    var snapshot: Snapshot
    var output: URL

    init(arguments: [String]) throws {
        let bundled = try Scene.bundled()
        var sceneName = "Dusk"
        var size = ArtworkSize.square(points: 480)
        var screen: SIMD2<Int>?
        var seconds = 0.0
        var output: String?

        var remaining = arguments[...]
        while let option = remaining.popFirst() {
            guard let value = remaining.popFirst() else { throw Failure("\(option) needs a value.") }
            switch option {
            case "--scene":
                sceneName = value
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
            case "--output":
                output = value
            default:
                throw Failure("Unknown option \(option).\n\n\(usage)")
            }
        }

        let scene: Scene
        if sceneName.hasSuffix(".metal") {
            scene = Scene(url: URL(filePath: sceneName))
        } else if let match = bundled.first(where: { $0.name.lowercased() == sceneName.lowercased() }) {
            scene = match
        } else {
            let names = bundled.map(\.name).joined(separator: ", ")
            throw Failure("There is no scene called \(sceneName). Built-in scenes: \(names).")
        }
        snapshot = Snapshot(scene: scene, size: size, screen: screen, seconds: seconds)
        self.output = URL(filePath: output ?? "snapshots/\(scene.name).png")
    }

    private static func number(_ text: String, in range: ClosedRange<Double>, for option: String) throws -> Double {
        guard let value = Double(text), range.contains(value) else {
            throw Failure("\(option) needs a number from \(range.lowerBound) to \(range.upperBound), not \"\(text)\".")
        }
        return value
    }
}
