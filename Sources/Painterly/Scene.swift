import Foundation

struct Scene {
    let url: URL

    var name: String { url.deletingPathExtension().lastPathComponent }

    static func bundled() throws -> [Scene] {
        let folder = Bundle.resources.resourceURL!.appending(path: "Scenes")
        return try FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "metal" }
            .map(Scene.init)
            .sorted { $0.name < $1.name }
    }

    static func named(_ name: String) throws -> Scene {
        let scenes = try bundled()
        guard let scene = scenes.first(where: { $0.name.lowercased() == name.lowercased() }) else {
            let names = scenes.map(\.name).joined(separator: ", ")
            throw Failure("There is no scene called \(name). Built-in scenes: \(names).")
        }
        return scene
    }
}
