// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Zwitch",
    platforms: [.macOS(.v14)],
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
            dependencies: ["ZwitchKit"]
        ),
        .testTarget(
            name: "ZwitchCoreTests",
            dependencies: ["ZwitchCore"]
        ),
    ]
)
