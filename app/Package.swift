// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Zwitch",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Automatic updates. Linked into the Zwitch UI target only.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        // Pure, testable core: state machine, layout selection, Globe key mapping,
        // interception engine protocol. No AppKit/CGEventTap.
        .target(name: "ZwitchCore"),
        // System glue (CGEventTap, TIS, CFPreferences). Not unit-tested;
        // the production engine on top of ZwitchCore.
        .target(
            name: "ZwitchKit",
            dependencies: ["ZwitchCore"]
        ),
        // The menu-bar app (SwiftUI MenuBarExtra) and its Sparkle updater.
        .executableTarget(
            name: "Zwitch",
            dependencies: [
                "ZwitchKit",
                .product(name: "Sparkle", package: "Sparkle"),
            ]
        ),
        .testTarget(
            name: "ZwitchCoreTests",
            dependencies: ["ZwitchCore"]
        ),
    ]
)
