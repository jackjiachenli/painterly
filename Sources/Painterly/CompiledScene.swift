import Foundation
import Metal

struct CompiledScene {
    static let cellFormat = MTLPixelFormat.rgba8Unorm

    let scene: Scene
    let scenePipeline: MTLRenderPipelineState
    let canvasPipeline: MTLRenderPipelineState

    init(_ scene: Scene, device: MTLDevice, canvasFormat: MTLPixelFormat) throws {
        self.scene = scene

        let shaders = Bundle.resources.resourceURL!.appending(path: "Shaders")
        let prelude = try String(contentsOf: shaders.appending(path: "Scene.metal"), encoding: .utf8)
        let file = scene.url.lastPathComponent
        guard let text = String(data: try Data(contentsOf: scene.url), encoding: .utf8) else {
            throw Failure("\(file) isn't a plain text file. Save it as UTF-8.")
        }
        // Some editors start files with this invisible character, which Metal doesn't understand.
        let source = text.trimmingPrefix("\u{FEFF}")

        do {
            let library = try device.makeLibrary(source: "\(prelude)\n#line 1 \"scene\"\n\(source)", options: nil)
            // Metal quits the whole app if a pipeline uses one of these without a value.
            if let constant = library.makeFunction(name: "sceneFragment")?.functionConstantsDictionary.keys.first {
                throw Failure("\(file) can't use function_constant for \(constant). Give it a value instead.")
            }
            scenePipeline = try Self.pipeline(device, library, "sceneFragment", [Self.cellFormat, Self.cellFormat])
        } catch where !(error is Failure) {
            throw Failure(Self.explain(error.localizedDescription, in: file))
        }

        let canvasLibrary = try device.makeLibrary(
            source: String(contentsOf: shaders.appending(path: "Canvas.metal"), encoding: .utf8), options: nil)
        canvasPipeline = try Self.pipeline(device, canvasLibrary, "canvasFragment", [canvasFormat])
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
        _ device: MTLDevice, _ library: MTLLibrary, _ fragment: String, _ formats: [MTLPixelFormat]
    ) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullScreenTriangle")
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        for (index, format) in formats.enumerated() {
            descriptor.colorAttachments[index].pixelFormat = format
        }
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }
}
