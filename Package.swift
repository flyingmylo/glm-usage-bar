// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GLMUsageBar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "GLMUsageBar",
            path: "Sources"
        )
    ]
)
