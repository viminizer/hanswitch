// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "hanswitch",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "hanswitch", targets: ["Hanswitch"])],
    targets: [
        .target(name: "HanswitchCore"),
        .executableTarget(name: "Hanswitch", dependencies: ["HanswitchCore"]),
        .testTarget(name: "HanswitchCoreTests", dependencies: ["HanswitchCore"]),
        .testTarget(name: "HanswitchTests", dependencies: ["Hanswitch", "HanswitchCore"]),
    ]
)
