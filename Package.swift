// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Pin",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Pin"),
        .testTarget(name: "PinTests", dependencies: ["Pin"])
    ]
)
