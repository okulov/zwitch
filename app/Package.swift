// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LangSwitch",
    platforms: [.macOS(.v14)],
    targets: [
        // Чистое тестируемое ядро: автомат, выбор раскладки, маппинг Globe-ключа,
        // протокол движка перехвата. Без AppKit/CGEventTap.
        .target(name: "LangSwitchCore"),
        // Системный glue (CGEventTap, TIS, CFPreferences). Не тестируется юнитами —
        // production-ядро поверх LangSwitchCore.
        .target(
            name: "LangSwitchKit",
            dependencies: ["LangSwitchCore"]
        ),
        // Исполняемый headless-kernel (позже — меню-бар SwiftUI shell).
        .executableTarget(
            name: "LangSwitch",
            dependencies: ["LangSwitchKit"]
        ),
        .testTarget(
            name: "LangSwitchCoreTests",
            dependencies: ["LangSwitchCore"]
        ),
    ]
)
