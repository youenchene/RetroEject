// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RetroEject",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "Core"),
        .executableTarget(name: "RetroEject", dependencies: ["Core"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"])
    ]
)
