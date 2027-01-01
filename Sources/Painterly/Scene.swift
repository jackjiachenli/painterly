import Foundation

struct Scene: Equatable {
    let url: URL
    var isBuiltIn = false

    var name: String { url.deletingPathExtension().lastPathComponent }

    static let userFolder = URL.applicationSupportDirectory.appending(path: "Painterly/Scenes")

    var nameOrPath: String { isBuiltIn ? name : url.path }

    static func bundled() throws -> [Scene] {
        try scenes(in: Bundle.resources.resourceURL!.appending(path: "Scenes"))
            .map { Scene(url: $0.url, isBuiltIn: true) }
    }

    static func scenes(in folder: URL) throws -> [Scene] {
        try FileManager.default
            .contentsOfDirectory(at: folder.resolvingSymlinksInPath(), includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            .filter { isSceneFile($0) && isFile($0) }
            .map { Scene(url: $0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func find(_ nameOrPath: String) throws -> Scene {
        let url = URL(filePath: nameOrPath)
        return isSceneFile(url) ? Scene(url: url) : try named(nameOrPath)
    }

    private static func isFile(_ url: URL) -> Bool {
        let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey])
        return values?.isRegularFile == true
    }

    private static func isSceneFile(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "metal"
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
