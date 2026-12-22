// swift-tools-version: 6.0
import PackageDescription

// Runs the app's logic on a Mac, with no simulator. Sources/KalingoCore is a link to the app's Core folder.
let package = Package(
    name: "CoreTests",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "KalingoCore", swiftSettings: [.unsafeFlags(["-enable-testing"])]),
        .executableTarget(name: "Benchmark", dependencies: ["KalingoCore"]),
        .testTarget(name: "CoreTests", dependencies: ["KalingoCore"]),
    ]
)
