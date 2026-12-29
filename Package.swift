// swift-tools-version: 6.2
import PackageDescription

let mainActor: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "x56-mac",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "X56App", targets: ["X56App"]), .executable(name: "x56ctl", targets: ["x56ctl"])],
    targets: [
        // Pure logic: no IOKit, no AppKit. Everything here has tests.
        .target(name: "X56Core"),
        // The two doors to the system: reading the device, sending keys.
        .target(name: "X56System", dependencies: ["X56Core"], swiftSettings: mainActor),
        .executableTarget(name: "X56App", dependencies: ["X56Core", "X56System"], swiftSettings: mainActor),
        .executableTarget(name: "x56ctl", dependencies: ["X56Core", "X56System"], swiftSettings: mainActor),
        .testTarget(name: "X56CoreTests", dependencies: ["X56Core"]),
        .testTarget(name: "X56SystemTests", dependencies: ["X56Core", "X56System"], swiftSettings: mainActor),
    ]
)
