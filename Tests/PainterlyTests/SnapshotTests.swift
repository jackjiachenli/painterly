import CoreGraphics
import Foundation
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
    for scene in scenes { _ = try Snapshot(scene: scene, size: .square(points: 120)).render() }
}

@Test func squareSitsOnBlackTheRightWayUp() throws {
    let scene = try scene("float3 scene(float2 p, constant SceneInput &in) { return float3(p, 1.0); }")
    let image = try Snapshot(scene: scene, size: .square(points: 480), screen: SIMD2(1470, 956)).render()
    #expect(pixel(image, 989, 956) == [0, 0, 0])
    #expect(pixel(image, 1470, 475) == [0, 0, 0])
    #expect(pixel(image, 990, 476) == [1, 1, 255])
    #expect(pixel(image, 1949, 476) == [254, 1, 255])
    #expect(pixel(image, 990, 1435) == [1, 254, 255])
    #expect(pixel(image, 1950, 1436) == [0, 0, 0])
}

@Test func scenesSeeTheTime() throws {
    let scene = try scene("float3 scene(float2 p, constant SceneInput &in) { return float3(in.time / 10.0); }")
    let image = try Snapshot(scene: scene, size: .square(points: 120), seconds: 10).render()
    #expect(pixel(image, 50, 50) == [255, 255, 255])
}

@Test func compileErrorsPointAtTheSceneFile() throws {
    let broken = try scene("float3 scene(float2 p, constant SceneInput &in) {\n    return colour;\n}")
    let error = #expect(throws: (any Error).self) { try Snapshot(scene: broken).render() }
    #expect(error?.localizedDescription.contains("\(broken.url.lastPathComponent):2:") == true)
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

@Test(arguments: [
    ["--size"], ["--size", "big"], ["--size", "nan"], ["--screen", "1470"], ["--screen", "x"],
    ["--scene", "Nowhere"], ["--colour", "red"],
])
func commandRejectsBadOptions(arguments: [String]) {
    #expect(throws: Failure.self) { try SnapshotCommand(arguments: arguments) }
}
