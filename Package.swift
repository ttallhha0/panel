// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Panel",
    platforms: [.macOS(.v14)],
    targets: [
        // Ham trackpad verisi ve parlaklık gibi macOS'in Swift'e açmadığı parçalar.
        .target(
            name: "Bridge",
            linkerSettings: [
                .linkedFramework("Foundation"), .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
            ]
        ),
        // Dokunuşları olaylara çeviren saf mantık. Arayüzden ve donanımdan bağımsız test edilir.
        .target(name: "PanelCore"),
        .executableTarget(name: "Panel", dependencies: ["Bridge", "PanelCore"]),
        .testTarget(name: "PanelCoreTests", dependencies: ["PanelCore"]),
    ],
    swiftLanguageModes: [.v5]
)
