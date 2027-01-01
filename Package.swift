// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "Painterly",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Painterly"),
        .testTarget(name: "PainterlyTests", dependencies: ["Painterly"]),
    ],
    swiftLanguageModes: [.v6]
)
