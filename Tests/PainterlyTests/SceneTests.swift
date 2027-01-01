import Foundation
import Testing
@testable import Painterly

func scene(_ source: String) throws -> Scene {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).metal")
    try source.write(to: url, atomically: true, encoding: .utf8)
    return Scene(url: url)
}

private func message(from source: String) throws -> String {
    let broken = try scene(source)
    let error = try #require(throws: Failure.self) { try Snapshot(scene: broken, size: .square(points: 120)).render() }
    return error.localizedDescription.replacing(broken.url.lastPathComponent, with: "Mine.metal")
}

@Test func mistakesAreExplainedByLine() throws {
    let source = "Stroke scene(float2 p, constant SceneInput &in) {\n    float spare;\n    return Stroke{colour};\n}"
    #expect(try message(from: source) == "Mine.metal, line 3: use of undeclared identifier 'colour'")
}

@Test func onlyTheFirstFewMistakesAreListed() throws {
    let lines = (1...5).map { "float a\($0) = missing\($0);" }.joined(separator: "\n")
    let message = try message(from: "Stroke scene(float2 p, constant SceneInput &in) {\n\(lines)\nreturn Stroke{}; }")
    #expect(message.split(separator: "\n").count == 3)
}

@Test(arguments: ["", "static float helper() { return 1.0; }", "Stroke scene(float2 p) { return Stroke{float3(1.0)}; }"])
func aMissingSceneFunctionIsExplained(source: String) throws {
    #expect(try message(from: source) == "Mine.metal needs this function: Stroke scene(float2 p, constant SceneInput &in)")
}

@Test func aFunctionThatWasNeverWrittenIsNamed() throws {
    let source = """
        float help(float x);
        Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(help(p.x))}; }
        """
    #expect(try message(from: source) == "Mine.metal uses a function called help, but doesn't say what it does.")

    let insideNamespace = """
        namespace sky { float help(float x); }
        Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(sky::help(p.x))}; }
        """
    #expect(try message(from: insideNamespace).contains("a function called sky::help,"))
}

@Test func aFunctionConstantIsTurnedDownInsteadOfCrashing() throws {
    let source = """
        constant float speed [[function_constant(0)]];
        Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(speed)}; }
        """
    #expect(try message(from: source).hasPrefix("Mine.metal can't use function_constant for speed."))
}

@Test func onlyPlainTextFilesAreRead() throws {
    let file = try scene("")
    func render() throws { _ = try Snapshot(scene: file, size: .square(points: 120)).render() }

    try Data([0xff, 0xfe, 0x00, 0x62]).write(to: file.url)
    let error = #expect(throws: Failure.self) { try render() }
    #expect(error?.localizedDescription.contains("\(file.url.lastPathComponent) isn't a plain text file") == true)

    try "\u{FEFF}Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(1.0)}; }"
        .write(to: file.url, atomically: true, encoding: .utf8)
    try render()
}

@MainActor
@Test func aBrokenSceneLeavesTheCurrentOneShowing() throws {
    let working = try scene("Stroke scene(float2 p, constant SceneInput &in) { return Stroke{float3(1.0)}; }")
    let wallpaper = try Wallpaper(scene: .named("Dusk"))
    try wallpaper.show(working)
    #expect(throws: Failure.self) { try wallpaper.show(scene("oops")) }
    #expect(throws: (any Error).self) { try wallpaper.show(Scene(url: URL(filePath: "/nowhere/Gone.metal"))) }
    #expect(wallpaper.scene == working)
}

@Test func aFolderListsItsSceneFilesInOrder() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/My Scenes")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
    for name in ["Wave 10.metal", "wave 2.metal", "Été.METAL", "notes.txt", ".hidden.metal"] {
        try Data().write(to: folder.appending(path: name))
    }
    try FileManager.default.createDirectory(at: folder.appending(path: "Folder.metal"), withIntermediateDirectories: true)
    let link = folder.deletingLastPathComponent().appending(path: "Link")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
    #expect(try Scene.scenes(in: link).count == 3)

    let scenes = try Scene.scenes(in: folder)
    #expect(scenes.map(\.name) == ["Été", "wave 2", "Wave 10"])
    for scene in scenes {
        #expect(try Scene.find(scene.url.path) == scene)
    }
}
