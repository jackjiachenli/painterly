import CoreGraphics
import Foundation
import ImageIO
import simd
import Testing
@testable import Painterly

func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [UInt8] {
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

@Test func onlyStrokesThatCanLeaveShowOnTheBlack() throws {
    func colours(canLeave: Bool, usesPond: Bool = true) throws -> [[UInt8]] {
        let scene = try scene("""
            Stroke scene(float2 p, constant SceneInput &in) {
                Stroke stroke{float3(1.0, 0.0, 0.0), 1.0, 1.0, 0.0, 1.0};
                stroke.canLeave = \(canLeave);
                \(usesPond ? "if (in.pond.koiCount == 0) stroke.colour = 0.0;" : "")
                return stroke;
            }
            """)
        let image = try Snapshot(scene: scene, size: .square(points: 480), screen: SIMD2(1470, 956)).render()
        return [pixel(image, 400, 400), pixel(image, 1470, 956)]
    }
    let black: [UInt8] = [0, 0, 0], red: [UInt8] = [255, 0, 0]
    #expect(try colours(canLeave: true) == [red, red])
    #expect(try colours(canLeave: false) == [black, red])
    #expect(try colours(canLeave: true, usesPond: false) == [black, red])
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

private func isTrue(
    _ condition: String, at seconds: Double, hour: Double = 12, timeOfYear: TimeOfYear = .init()
) throws -> Bool {
    let scene = try scene("Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(\(condition))}; }")
    let snapshot = Snapshot(scene: scene, size: .square(points: 120), seconds: seconds, hour: hour, timeOfYear: timeOfYear)
    return try pixel(snapshot.render(), 52, 52)[0] == 255
}

@Test func loopsGoRoundInTheTimeAsked() throws {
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

@Test func scenesAreToldTheHourByTheSun() throws {
    #expect(try isTrue("in.hour == 18.0", at: 0, hour: 20.5, timeOfYear: .init(season: .summer)))
    #expect(try isTrue("in.hour > 19.5", at: 0, hour: 20.5, timeOfYear: .init(season: .autumn)))
}

@Test(arguments: Season.allCases) func scenesAreToldTheSeason(season: Season) throws {
    let condition = "in.season == Season::\(season) && in.seasonProgress == 0.25"
    #expect(try isTrue(condition, at: 0, timeOfYear: TimeOfYear(season: season, progress: 0.25)))
}

@Test func lakesideChangesSlowlyThroughTheYear() throws {
    func count(_ season: Season, _ progress: Double, where matches: (Int, Int, Int) -> Bool) throws -> Int {
        let timeOfYear = TimeOfYear(season: season, progress: progress)
        let picture = try Snapshot(scene: .named("Lakeside"), size: .square(points: 120), timeOfYear: timeOfYear)
            .render().dataProvider!.data! as Data
        return stride(from: 0, to: picture.count, by: 4).count { i in
            matches(Int(picture[i]), Int(picture[i + 1]), Int(picture[i + 2]))
        }
    }
    func orange(_ progress: Double) throws -> Int {
        try count(.autumn, progress) { red, green, blue in red > 120 && red > green + 60 && green > blue }
    }
    func snowy(_ progress: Double) throws -> Int {
        try count(.winter, progress) { red, green, blue in red > 150 && green > 150 && blue > 150 }
    }
    func pink(_ progress: Double) throws -> Int {
        try count(.spring, progress) { red, green, blue in red > 120 && red > green + 25 && blue > green }
    }
    for amount in [orange, snowy, pink] {
        let start = try amount(0), growing = try amount(0.2), full = try amount(0.5), end = try amount(1)
        #expect(start < growing && growing < full && end < full / 4)
    }
}

@Test(arguments: Season.allCases) func bundledScenesDoNotJumpWhenTheClockGoesRound(season: Season) throws {
    for scene in try Scene.bundled() {
        func change(from start: Double, to end: Double) throws -> Int {
            let frames = try [start, end].map {
                try Snapshot(scene: scene, size: .square(points: 240), seconds: $0, timeOfYear: TimeOfYear(season: season))
                    .render().dataProvider!.data! as Data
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
    let arguments = [
        "--scene", "dusk", "--size", "fill", "--screen", "1470x956", "--seconds", "2.5", "--hour", "17.5",
        "--season", "Autumn", "--progress", "0.25",
    ]
    let command = try SnapshotCommand(arguments: arguments)
    #expect(command.snapshot.scene.name == "Dusk")
    #expect(command.snapshot.size == .fillScreen)
    #expect(command.snapshot.screen == SIMD2(1470, 956))
    #expect(command.snapshot.seconds == 2.5)
    #expect(command.snapshot.hour == 17.5)
    #expect(command.snapshot.timeOfYear.season == .autumn)
    #expect(command.snapshot.timeOfYear.progress == 0.25)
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
    (["--hour", "25"], "needs a number"),
    (["--progress", "2"], "needs a number"),
    (["--season", "monsoon"], "one of summer, autumn, winter, spring"),
    (["--screen", "x"], "needs a number"),
    (["--scene", "Nowhere"], "no scene called Nowhere"),
    (["--colour", "red"], "Unknown option --colour"),
])
func commandExplainsBadOptions(arguments: [String], message: String) {
    let error = #expect(throws: Failure.self) { try SnapshotCommand(arguments: arguments) }
    #expect(error?.localizedDescription.contains(message) == true)
}

@Test(arguments: [3, 20.0]) func scenesAreToldAboutTheFishAndRipples(seconds: Double) throws {
    var pond = Pond(extent: SIMD2(1, 1), seed: 1)
    pond.advance(to: seconds)
    let koi = pond.koi[3], joint = koi.spine[12]
    let ripples = pond.ripples
    let peak = try #require(ripples.heights.indices.max { abs(ripples.heights[$0]) < abs(ripples.heights[$1]) })
    let place = SIMD2(Float(peak % ripples.width), Float(peak / ripples.width))
    // Two cells from the peak, where the ripples slope.
    let slope = SIMD2(
        ripples.heights[peak + 3] - ripples.heights[peak + 1],
        ripples.heights[peak + 2 + ripples.width] - ripples.heights[peak + 2 - ripples.width])

    for (name, expected) in [
        ("koiCount", Float(pond.koi.count)),
        ("koi[3].spine[12].position.x", joint.position.x), ("koi[3].spine[12].position.y", joint.position.y),
        ("koi[3].spine[12].direction.x", joint.direction.x), ("koi[3].spine[12].direction.y", joint.direction.y),
        ("koi[3].length", koi.length), ("koi[3].depth", koi.depth),
        ("koi[3].effort", koi.effort), ("koi[3].beat", koi.beat),
        ("height(float2(\(place.x), \(place.y)))", ripples.heights[peak]),
        ("slope(float2(\(place.x + 2), \(place.y)) / in.pond.cellsPerUnit).x", slope.x),
        ("slope(float2(\(place.x + 2), \(place.y)) / in.pond.cellsPerUnit).y", slope.y),
    ] {
        #expect(try isTrue("abs(in.pond.\(name) - (\(expected))) < 0.0001", at: seconds), "\(name)")
    }
}

@Test(arguments: [(20.0, 0), (25.5, 1), (29, 3), (33, 2)])
func fishOnTheBlackAreDrawnAndCountAsMoving(seconds: Double, fishOut: Int) throws {
    let screen = SIMD2(1470, 956)
    let layout = Layout(canvasPixels: screen &* 2, size: .medium, pixelsPerPoint: 2)
    var pond = Pond(extent: layout.extent, seed: 1)
    pond.margin = layout.margin
    pond.advance(to: seconds)
    let areas = layout.movingAreas(with: pond)
    #expect(areas.count == 1 + fishOut)

    let image = try Snapshot(scene: .named("Koi Pond"), size: .medium, screen: screen, seconds: seconds).render()
    let bytes = [UInt8](image.dataProvider!.data! as Data)
    var painted: [CGPoint] = []
    // Cells are 8 pixels across, so this reads the middle of each one.
    for y in stride(from: 0, to: image.height, by: 8) {
        for x in stride(from: 2, to: image.width, by: 8) {
            let start = y * image.bytesPerRow + x * 4
            let place = CGPoint(x: x, y: y)
            if bytes[start..<start + 3].max()! > 4 && !areas[0].contains(place) { painted.append(place) }
        }
    }
    #expect(painted.isEmpty == (fishOut == 0))
    #expect(painted.allSatisfy { place in areas.contains { $0.contains(place) } })
}

@Test func theFishStayWhereTheyAreWhenAnOptionChanges() throws {
    let source = """
        constant bool lilies [[function_constant(0)]];
        Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(in.pond.koiCount * lilies)}; }
        """
    let device = try Renderer.defaultDevice()
    let compiled = try CompiledScene(scene(source), turnedOff: [], device: device, canvasFormat: .rgba8Unorm)
    let renderer = Renderer(device: device, scene: compiled)
    let layout = Layout(canvasPixels: SIMD2(960, 960), size: .medium, pixelsPerPoint: 2)
    renderer.movePond(in: layout, to: 10, catchingUp: 60)
    let before = try #require(renderer.pond).koi.map { $0.spine[0].position }
    renderer.scene = try compiled.turning(compiled.options[0], on: false)
    renderer.movePond(in: layout, to: 10.1, catchingUp: 0.25)
    for (koi, before) in zip(try #require(renderer.pond).koi, before) {
        #expect(distance(koi.spine[0].position, before) < 0.03)
    }

    renderer.scene = try CompiledScene(.named("Dusk"), turnedOff: [], device: device, canvasFormat: .rgba8Unorm)
    renderer.movePond(in: layout, to: 11, catchingUp: 60)
    #expect(renderer.pond == nil)
}
