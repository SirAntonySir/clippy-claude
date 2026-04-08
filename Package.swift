// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClippyClaude",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ClippyClaude",
            path: "Sources/ClippyClaude",
            resources: [
                .copy("Resources/agent.json"),
                .copy("Resources/map.png"),
            ]
        ),
    ]
)
