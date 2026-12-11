// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Switch",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "Switch",
            path: "Sources/Switch",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "SwitchTests",
            dependencies: ["Switch"],
            path: "Tests/SwitchTests",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
