import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Painterly

private func scene(_ source: String) throws -> Scene {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).metal")
    try source.write(to: url, atomically: true, encoding: .utf8)
    return Scene(url: url)
}

private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [UInt8] {
    let data = image.dataProvider!.data! as Data
    let start = y * image.bytesPerRow + x * 4
    return Array(data[start..<start + 3])
}

@Test func bundledScenesRender() throws {
    let scenes = try Scene.bundled()
    #expect(!scenes.isEmpty)
    for scene in scenes {
        let image = try Snapshot(scene: scene, size: .square(points: 120)).render()
        let colours = Set(stride(from: 0, to: image.height, by: 8).map { pixel(image, image.width / 2, $0) })
        #expect(colours.count > 1, "\(scene.name) is a single flat colour")
    }
}

// At 480 points, cells are 8 pixels across, so a cell's middle is 4 pixels in from its corner.
@Test func squareSitsOnBlackTheRightWayUp() throws {
    let scene = try scene(
        "Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(p, 1.0), 1.0, 1.0, 0.0, 1.0}; }")
    let image = try Snapshot(scene: scene, size: .square(points: 480), screen: SIMD2(1470, 956)).render()
    #expect(pixel(image, 989, 956) == [0, 0, 0])
    #expect(pixel(image, 1470, 475) == [0, 0, 0])
    #expect(pixel(image, 994, 480) == [1, 1, 255])
    #expect(pixel(image, 1946, 480) == [255, 1, 255])
    #expect(pixel(image, 994, 1432) == [1, 255, 255])
    #expect(pixel(image, 1950, 1436) == [0, 0, 0])
}

private func drawnCell(_ stroke: String) throws -> [String] {
    let scene = try scene("Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(1.0), \(stroke)}; }")
    let image = try Snapshot(scene: scene, size: .square(points: 480)).render()
    return (400..<408).map { y in
        (400..<408).map { x in pixel(image, x, y)[0] > 230 ? "#" : "." }.joined()
    }
}

@Test func strokesHaveLengthThicknessAngleAndSquareness() throws {
    let flat = try drawnCell("1.0, 0.25, 0.0, 1.0")
    #expect(flat == ["........", "........", "........", "########", "########", "........", "........", "........"])

    let upright = try drawnCell("1.0, 0.25, M_PI_2_F, 1.0")
    #expect(upright == Array(repeating: "...##...", count: 8))
    #expect(try drawnCell("1.0, 0.25, -M_PI_2_F, 1.0") == upright)

    let short = try drawnCell("0.5, 0.25, 0.0, 1.0")
    #expect(short == ["........", "........", "........", "..####..", "..####..", "........", "........", "........"])

    let clockwise = try drawnCell("1.0, 0.25, M_PI_4_F, 0.0")
    #expect(clockwise[2] == "..##....")
    #expect(clockwise[5] == "....##..")

    #expect(try drawnCell("1.0, 1.0, 0.0, 1.0")[0].first == "#")
    #expect(try drawnCell("1.0, 1.0, 0.0, 0.0")[0].first == ".")
}

@Test func gapsAreAsBrightAtTheEdgesAsInTheMiddle() throws {
    let scene = try scene(
        "Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(1.0), 0.1, 0.1, 0.0, 0.0}; }")
    let image = try Snapshot(scene: scene, size: .square(points: 480), screen: SIMD2(1470, 956)).render()
    let middle = pixel(image, 1470, 956)
    #expect(middle[0] > 0 && middle[0] < 200)
    #expect(pixel(image, 990, 476) == middle)
    #expect(pixel(image, 1949, 1435) == middle)
}

@Test func onlyBrightPaintGlows() throws {
    func gap(_ brightness: Double) throws -> Double {
        let scene = try scene(
            "Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(\(brightness)), 0.1, 0.1, 0.0, 0.0}; }")
        return Double(pixel(try Snapshot(scene: scene, size: .square(points: 480)).render(), 400, 400)[0])
    }
    #expect(try gap(1.0) / gap(0.25) > 5)
}

@Test func loopsGoRoundInTheTimeAsked() throws {
    func isTrue(_ condition: String, at seconds: Double) throws -> Bool {
        let scene = try scene("Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(\(condition))}; }")
        return try pixel(Snapshot(scene: scene, size: .square(points: 120), seconds: seconds).render(), 52, 52)[0] == 255
    }
    #expect(try isTrue("abs(in.loop(10.0) - 0.2) < 0.0001", at: 2))
    #expect(try isTrue("abs(in.loop(-10.0) - 0.8) < 0.0001", at: 2))
    #expect(try isTrue("abs(in.loop(10.0) - 0.2) < 0.0001", at: 12))

    // Twice a day is the nearest whole number of times for 50,000 seconds.
    #expect(try isTrue("abs(in.loop(50000.0) - 0.5) < 0.0001", at: 21600))

    let lateOnDay30 = 30.0 * 86400 + 80000
    for seconds in stride(from: lateOnDay30, to: lateOnDay30 + 500, by: 50) {
        #expect(try isTrue("abs(in.loop(1.0) - 0.2) < 0.0001", at: seconds + 0.2))
    }
}

@Test func bundledScenesDoNotJumpWhenTheClockGoesRound() throws {
    for scene in try Scene.bundled() {
        func change(from start: Double, to end: Double) throws -> Int {
            let frames = try [start, end].map {
                try Snapshot(scene: scene, size: .square(points: 240), seconds: $0).render().dataProvider!.data! as Data
            }
            return zip(frames[0], frames[1]).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        }
        let day = 86400.0
        let usual = try change(from: 1000, to: 1000 + 1.0 / 60)
        #expect(usual > 0)
        #expect(try change(from: day - 1.0 / 120, to: day + 1.0 / 120) < 2 * usual, "\(scene.name) jumps")
        #expect(try change(from: 1000, to: 1000 + day) < usual / 10, "\(scene.name) doesn't repeat")
    }
}

@Test func compileErrorsPointAtTheSceneFile() throws {
    let broken = try scene("Stroke scene(float2 p, constant SceneInput &in) {\n    return colour;\n}")
    let error = #expect(throws: (any Error).self) { try Snapshot(scene: broken).render() }
    #expect(error?.localizedDescription.contains("\(broken.url.lastPathComponent):2:") == true)
}

@Test func snapshotIsSavedAsAPNG() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "new folder/scene.png")
    let scene = try scene("Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(1.0, 0.0, 0.0)}; }")
    try Snapshot(scene: scene, size: .square(points: 120)).write(to: file)

    let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
    #expect(CGImageSourceGetType(source) as String? == "public.png")
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(image.width == 240 && image.height == 240)
    #expect(pixel(image, 100, 100) == [255, 0, 0])
}

@Test func fillScreenNeedsAScreenSize() throws {
    let snapshot = Snapshot(scene: try .named("Dusk"), size: .fillScreen)
    let error = #expect(throws: Failure.self) { try snapshot.render() }
    #expect(error?.localizedDescription.contains("--screen") == true)
}

@Test func commandReadsItsOptions() throws {
    let arguments = ["--scene", "dusk", "--size", "fill", "--screen", "1470x956", "--seconds", "2.5"]
    let command = try SnapshotCommand(arguments: arguments)
    #expect(command.snapshot.scene.name == "Dusk")
    #expect(command.snapshot.size == .fillScreen)
    #expect(command.snapshot.screen == SIMD2(1470, 956))
    #expect(command.snapshot.seconds == 2.5)
    #expect(command.output.path.hasSuffix("snapshots/Dusk.png"))
}

@Test func commandReadsASquareSizeASceneFileAndAnOutput() throws {
    let command = try SnapshotCommand(arguments: ["--size", "240", "--scene", "mine/Waves.metal", "--output", "out/a.png"])
    #expect(command.snapshot.size == .square(points: 240))
    #expect(command.snapshot.scene.name == "Waves")
    #expect(command.snapshot.scene.url.path.hasSuffix("mine/Waves.metal"))
    #expect(command.output.path.hasSuffix("out/a.png"))
}

@Test(arguments: [
    (["--size"], "needs a value"),
    (["--size", "big"], "needs a number"),
    (["--size", "nan"], "needs a number"),
    (["--size", "5"], "needs a number"),
    (["--screen", "1470"], "1470x956"),
    (["--screen", "x"], "needs a number"),
    (["--scene", "Nowhere"], "no scene called Nowhere"),
    (["--colour", "red"], "Unknown option --colour"),
])
func commandExplainsBadOptions(arguments: [String], message: String) {
    let error = #expect(throws: Failure.self) { try SnapshotCommand(arguments: arguments) }
    #expect(error?.localizedDescription.contains(message) == true)
}
