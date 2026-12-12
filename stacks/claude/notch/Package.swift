// swift-tools-version:6.0
import PackageDescription

// Built with SwiftPM alone: this machine class has the Command Line Tools and no Xcode,
// so there is no .xcodeproj and `scripts/build-app.sh` assembles the .app bundle by hand.
let package = Package(
    name: "ClaudeNotch",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NotchCore", targets: ["NotchCore"]),
        .executable(name: "ClaudeNotch", targets: ["ClaudeNotch"]),
    ],
    targets: [
        .target(name: "NotchCore", path: "Sources/NotchCore"),
        .executableTarget(name: "ClaudeNotch", dependencies: ["NotchCore"], path: "Sources/ClaudeNotch"),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"], path: "Tests/NotchCoreTests"),
    ],
    swiftLanguageModes: [.v5]
)
