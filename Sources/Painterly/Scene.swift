import Foundation

struct Scene {
    let url: URL

    var name: String { url.deletingPathExtension().lastPathComponent }

    static func bundled() throws -> [Scene] {
        let folder = Bundle.module.resourceURL!.appending(path: "Scenes")
        return try FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "metal" }
            .map(Scene.init)
            .sorted { $0.name < $1.name }
    }
}
