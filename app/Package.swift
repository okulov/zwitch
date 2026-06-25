// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LangSwitch",
    platforms: [.macOS(.v13)],
    targets: [
        // Чистое тестируемое ядро: автомат, выбор раскладки, маппинг Globe-ключа,
        // протокол движка перехвата. Без AppKit/CGEventTap.
        .target(name: "LangSwitchCore"),
        // Меню-бар приложение: SwiftUI shell, онбординг прав, EventTapEngine, TIS, Globe.
        .executableTarget(
            name: "LangSwitch",
            dependencies: ["LangSwitchCore"]
        ),
        .testTarget(
            name: "LangSwitchCoreTests",
            dependencies: ["LangSwitchCore"]
        ),
    ]
)
