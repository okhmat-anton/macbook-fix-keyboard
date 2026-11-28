// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GlobeSwitch",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "globe-switch", targets: ["GlobeSwitch"]),
        .executable(name: "globe-measure-watch", targets: ["MeasureWatch"]),
    ],
    targets: [
        // Распознавание короткого нажатия 🌐 — чистая логика, проверяется тестами без клавиатуры.
        .target(name: "GlobeSwitchCore"),
        // Сам переключатель: слушает 🌐 и включает следующую раскладку напрямую.
        .executableTarget(name: "GlobeSwitch", dependencies: ["GlobeSwitchCore"]),
        // Слушатель смены раскладки для замера (scripts/measure.sh).
        .executableTarget(name: "MeasureWatch"),
        .testTarget(name: "GlobeSwitchCoreTests", dependencies: ["GlobeSwitchCore"]),
    ]
)
