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
    #expect(try message(from: source).hasPrefix("Mine.metal can't use function_constant for speed, because it isn't a bool."))
}

private let striped = """
    constant bool blue [[function_constant(4)]];
    constant bool redStripes_onTop [[function_constant(2)]];
    Stroke scene(float2 p, constant SceneInput &in) {
        return Stroke{float3(redStripes_onTop ? 1.0 : 0.0, 0.0, blue ? 1.0 : 0.0)};
    }
    """

@MainActor
@Test func optionsAreTurnedOffWithoutReadingTheFileAgain() throws {
    let scene = try scene(striped)
    let wallpaper = try Wallpaper(scene: scene, turnedOff: ["blue", "gone"])
    #expect(wallpaper.options.map(\.title) == ["Red Stripes On Top", "Blue"])
    #expect(wallpaper.options.map(\.isOn) == [true, false])

    try "half edit".write(to: scene.url, atomically: true, encoding: .utf8)
    try wallpaper.turn(wallpaper.options[0], on: false)
    try wallpaper.turn(wallpaper.options[1], on: true)
    #expect(wallpaper.options.map(\.isOn) == [false, true])
}

@Test func turnedOffOptionsAreNotDrawn() throws {
    func middle(without turnedOff: Set<String>) throws -> [UInt8] {
        let image = try Snapshot(scene: scene(striped), turnedOff: turnedOff, size: .square(points: 120)).render()
        return pixel(image, 116, 116)
    }
    let red = try middle(without: ["blue"])
    let blue = try middle(without: ["redStripes_onTop"])
    #expect(red[0] > 200 && red[2] < 50)
    #expect(blue[0] < 50 && blue[2] > 200)
    #expect(throws: Failure.self) { try middle(without: ["green"]) }
}

@Test func everyOptionChangesThePicture() throws {
    let device = try Renderer.defaultDevice()
    let template = Scene(url: URL(filePath: #filePath).appending(path: "../../../docs/Template.metal").standardized)
    for scene in try Scene.bundled() + [template] {
        func picture(without turnedOff: Set<String>) throws -> Data {
            try Snapshot(scene: scene, turnedOff: turnedOff, size: .square(points: 240), seconds: 5, hour: 20.5)
                .render().dataProvider!.data! as Data
        }
        let everything = try picture(without: [])
        let options = try CompiledScene(scene, turnedOff: [], device: device, canvasFormat: .rgba8Unorm).options
        #expect(!options.isEmpty)
        for option in options {
            #expect(try picture(without: [option.name]) != everything, "\(option.title) in \(scene.name)")
        }
    }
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
    let wallpaper = try Wallpaper(scene: .named("Dusk"), turnedOff: [])
    try wallpaper.show(working, turnedOff: [])
    #expect(throws: Failure.self) { try wallpaper.show(scene("oops"), turnedOff: []) }
    #expect(throws: (any Error).self) { try wallpaper.show(Scene(url: URL(filePath: "/nowhere/Gone.metal")), turnedOff: []) }
    #expect(wallpaper.scene == working)
}

@MainActor
@Test func savingASceneIsNoticedOnce() throws {
    let scene = try scene(striped)
    defer { try? FileManager.default.removeItem(at: scene.url) }
    let link = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).metal")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: scene.url)
    defer { try? FileManager.default.removeItem(at: link) }
    let wallpaper = try Wallpaper(scene: Scene(url: link), turnedOff: [])
    var edits = 0
    wallpaper.sceneWasEdited = { _ in edits += 1 }
    wallpaper.checkForEdits()
    #expect(edits == 0)

    try FileManager.default.removeItem(at: scene.url)
    wallpaper.checkForEdits()
    #expect(edits == 0)

    try "half edit".write(to: scene.url, atomically: true, encoding: .utf8)
    wallpaper.checkForEdits()
    wallpaper.checkForEdits()
    #expect(edits == 1)

    try striped.write(to: scene.url, atomically: false, encoding: .utf8)
    wallpaper.checkForEdits()
    #expect(edits == 2)
}

@MainActor
@Test func anotherSaveWhileReloadingIsPickedUpNextTime() throws {
    let scene = try scene(striped)
    defer { try? FileManager.default.removeItem(at: scene.url) }
    let wallpaper = try Wallpaper(scene: scene, turnedOff: ["blue"])
    var saved: Data?
    wallpaper.sceneWasEdited = { saved = $0 }

    let edited = striped.replacing("redStripes_onTop", with: "green")
    try edited.write(to: scene.url, atomically: true, encoding: .utf8)
    wallpaper.checkForEdits()
    let first = try #require(saved)
    try striped.write(to: scene.url, atomically: true, encoding: .utf8)
    try wallpaper.show(scene, contents: first, turnedOff: ["blue"])
    #expect(wallpaper.options.map(\.name) == ["green", "blue"])
    #expect(wallpaper.options.last?.isOn == false)

    wallpaper.checkForEdits()
    #expect(saved == Data(striped.utf8))
}

@MainActor
@Test func aSceneThatGoesMissingForAMomentIsNotAnEdit() throws {
    let scene = try scene(striped)
    defer { try? FileManager.default.removeItem(at: scene.url) }
    let wallpaper = try Wallpaper(scene: scene, turnedOff: [])
    var edits = 0
    wallpaper.sceneWasEdited = { _ in edits += 1 }

    try FileManager.default.removeItem(at: scene.url)
    wallpaper.checkForEdits()
    try striped.write(to: scene.url, atomically: true, encoding: .utf8)
    wallpaper.checkForEdits()
    #expect(edits == 0)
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
