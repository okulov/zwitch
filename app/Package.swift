// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Zwitch",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Автообновление. Линкуется только в UI-таргет Zwitch.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        // Чистое тестируемое ядро: автомат, выбор раскладки, маппинг Globe-ключа,
        // протокол движка перехвата. Без AppKit/CGEventTap.
        .target(name: "ZwitchCore"),
        // Системный glue (CGEventTap, TIS, CFPreferences). Не тестируется юнитами —
        // production-ядро поверх ZwitchCore.
        .target(
            name: "ZwitchKit",
            dependencies: ["ZwitchCore"]
        ),
        // Исполняемый headless-kernel (позже — меню-бар SwiftUI shell).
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
