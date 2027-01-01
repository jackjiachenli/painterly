// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "Painterly",
    platforms: [.macOS(.v15)],
    targets: [
        // Copied, not processed, so the shaders stay as source and compile at runtime.
        .executableTarget(name: "Painterly", resources: [.copy("Scenes"), .copy("Shaders")]),
        .testTarget(name: "PainterlyTests", dependencies: ["Painterly"]),
    ],
    swiftLanguageModes: [.v6]
)
