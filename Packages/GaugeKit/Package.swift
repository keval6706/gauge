// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GaugeKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GaugeCore", targets: ["GaugeCore"]),
        .library(name: "SystemKit", targets: ["SystemKit"]),
        .executable(name: "sensor-probe", targets: ["sensor-probe"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-collections", from: "1.7.7"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
    ],
    targets: [
        .target(
            name: "GaugeCore",
            dependencies: [.product(name: "DequeModule", package: "swift-collections")]),
        .testTarget(name: "GaugeCoreTests", dependencies: ["GaugeCore"]),
        .target(
            name: "CPrivateHID",
            linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "SystemKit", dependencies: ["CPrivateHID"]),
        .testTarget(name: "SystemKitTests", dependencies: ["SystemKit"]),
        .executableTarget(
            name: "sensor-probe",
            dependencies: [
                "SystemKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]),
    ],
    swiftLanguageModes: [.v6]
)
