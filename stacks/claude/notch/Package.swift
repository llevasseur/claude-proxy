// swift-tools-version:6.0
import PackageDescription

// The Mac app is built with SwiftPM alone, so the Command Line Tools are enough: there is no
// .xcodeproj here, and `scripts/build-app.sh` assembles the .app bundle by hand.
// iOS is listed for NotchCore only, which the iPhone app in `../ios` shares.
let package = Package(
    name: "ClaudeNotch",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "NotchCore", targets: ["NotchCore"]),
        .executable(name: "ClaudeNotch", targets: ["ClaudeNotch"]),
    ],
    targets: [
        .target(name: "NotchCore", path: "Sources/NotchCore"),
        .executableTarget(name: "ClaudeNotch", dependencies: ["NotchCore"], path: "Sources/ClaudeNotch"),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"], path: "Tests/NotchCoreTests"),
        .testTarget(name: "ClaudeNotchTests", dependencies: ["ClaudeNotch"], path: "Tests/ClaudeNotchTests"),
    ],
    swiftLanguageModes: [.v5]
)
