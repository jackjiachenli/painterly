import Foundation
import Metal

struct CompiledScene {
    struct Option {
        let name: String
        let isOn: Bool

        var title: String {
            name.replacing(/([a-z0-9])([A-Z])/) { "\($0.1) \($0.2)" }
                .split(whereSeparator: { $0 == "_" || $0 == " " })
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: " ")
        }
    }

    static let cellFormat = MTLPixelFormat.rgba8Unorm

    let scene: Scene
    let contents: Data
    private(set) var options: [Option]
    private(set) var scenePipeline: MTLRenderPipelineState
    let canvasPipeline: MTLRenderPipelineState
    let usesPond: Bool
    let usesSeasons: Bool
    let usesTimeOfDay: Bool
    private let library: MTLLibrary

    init(
        _ scene: Scene, contents: Data? = nil, turnedOff: Set<String>, device: MTLDevice, canvasFormat: MTLPixelFormat
    ) throws {
        self.scene = scene

        let shaders = Bundle.resources.resourceURL!.appending(path: "Shaders")
        let prelude = try String(contentsOf: shaders.appending(path: "Scene.metal"), encoding: .utf8)
        let file = scene.url.lastPathComponent
        self.contents = try contents ?? Data(contentsOf: scene.url)
        guard let text = String(data: self.contents, encoding: .utf8) else {
            throw Failure("\(file) isn't a plain text file. Save it as UTF-8.")
        }
        // Some editors start files with this invisible character, which Metal doesn't understand.
        let source = text.trimmingPrefix("\u{FEFF}")
        usesPond = source.contains(".pond")
        usesSeasons = source.contains(".season")
        usesTimeOfDay = source.contains(".hour")

        do {
            library = try device.makeLibrary(source: "\(prelude)\n#line 1 \"scene\"\n\(source)", options: nil)
        } catch {
            throw Failure(Self.explain(error.localizedDescription, in: file))
        }
        let constants = library.makeFunction(name: "sceneFragment")?.functionConstantsDictionary.values
            .sorted { $0.index < $1.index } ?? []
        if let other = constants.first(where: { $0.type != .bool }) {
            throw Failure("\(file) can't use function_constant for \(other.name), because it isn't a bool.")
        }
        options = constants.map { Option(name: $0.name, isOn: !turnedOff.contains($0.name)) }
        scenePipeline = try Self.scenePipeline(library, options, file)

        let canvasLibrary = try device.makeLibrary(
            source: String(contentsOf: shaders.appending(path: "Canvas.metal"), encoding: .utf8), options: nil)
        canvasPipeline = try Self.pipeline(
            canvasLibrary, canvasLibrary.makeFunction(name: "canvasFragment"), [canvasFormat])
    }

    func turning(_ option: Option, on isOn: Bool) throws -> CompiledScene {
        var changed = self
        changed.options = options.map { $0.name == option.name ? Option(name: $0.name, isOn: isOn) : $0 }
        changed.scenePipeline = try Self.scenePipeline(library, changed.options, scene.url.lastPathComponent)
        return changed
    }

    /// Scenes without seasons always follow the date, because how long the days are still depends on it.
    func timeOfYear(in season: Season?) -> TimeOfYear {
        guard usesSeasons, let season else { return TimeOfYear(at: .now) }
        return TimeOfYear(season: season)
    }

    private static func scenePipeline(
        _ library: MTLLibrary, _ options: [Option], _ file: String
    ) throws -> MTLRenderPipelineState {
        let values = MTLFunctionConstantValues()
        for option in options {
            var isOn = option.isOn
            values.setConstantValue(&isOn, type: .bool, withName: option.name)
        }
        do {
            let fragment = try library.makeFunction(name: "sceneFragment", constantValues: values)
            return try pipeline(library, fragment, [cellFormat, cellFormat])
        } catch {
            throw Failure(explain(error.localizedDescription, in: file))
        }
    }

    private static func explain(_ message: String, in file: String) -> String {
        // The linker writes a missing function called scene as '_Z5scene', then its parameters.
        // One called help, inside sky, is '_ZN3sky4help'.
        if let missing = message.firstMatch(of: /'_ZN?(\d\w+)', referenced from/) {
            var rest = missing.1
            var names: [Substring] = []
            while let digits = rest.prefixMatch(of: /\d+/), let length = Int(digits.0) {
                rest = rest.dropFirst(digits.0.count)
                names.append(rest.prefix(length))
                rest = rest.dropFirst(length)
            }
            return names == ["scene"]
                ? "\(file) needs this function: Stroke scene(float2 p, constant SceneInput &in)"
                : "\(file) uses a function called \(names.joined(separator: "::")), but doesn't say what it does."
        }
        let errors = message.matches(of: /(?m)^scene:(\d+):\d+: (?:fatal )?error: (.*)$/).prefix(3)
        guard !errors.isEmpty else { return "\(file): \(message)" }
        return errors.map { "\(file), line \($0.1): \($0.2)" }.joined(separator: "\n")
    }

    private static func pipeline(
        _ library: MTLLibrary, _ fragment: MTLFunction?, _ formats: [MTLPixelFormat]
    ) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullScreenTriangle")
        descriptor.fragmentFunction = fragment
        for (index, format) in formats.enumerated() {
            descriptor.colorAttachments[index].pixelFormat = format
        }
        return try library.device.makeRenderPipelineState(descriptor: descriptor)
    }
}
