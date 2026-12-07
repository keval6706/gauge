// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GaugeKit",
    // User-facing strings live in each module's Localizable.xcstrings and are looked
    // up with `bundle: .module`.
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        // The app links only these three. Feature modules are reached through
        // GaugeFeatures, so adding a feature never touches the Xcode project.
        .library(name: "GaugeCore", targets: ["GaugeCore"]),
        .library(name: "GaugeUI", targets: ["GaugeUI"]),
        .library(name: "GaugeFeatures", targets: ["GaugeFeatures"]),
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
            name: "GaugeUI", dependencies: ["GaugeCore"],
            resources: [.process("Resources/Localizable.xcstrings")]),
        .testTarget(name: "GaugeUITests", dependencies: ["GaugeUI"]),
        .target(
            name: "CPrivateHID",
            linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "SystemKit", dependencies: ["CPrivateHID"]),
        .testTarget(name: "SystemKitTests", dependencies: ["SystemKit"]),
        .target(
            name: "CPUFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"],
            resources: [.process("Resources/Localizable.xcstrings")]),
        .testTarget(
            name: "CPUFeatureTests", dependencies: ["CPUFeature", "GaugeCore", "GaugeUI", "SystemKit"]),
        // The feature registry: depends on every feature module (one entry per feature).
        .target(name: "GaugeFeatures", dependencies: ["GaugeUI", "CPUFeature"]),
        .testTarget(name: "GaugeFeaturesTests", dependencies: ["GaugeFeatures", "GaugeUI"]),
        .executableTarget(
            name: "sensor-probe",
            dependencies: [
                "SystemKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]),
    ],
    swiftLanguageModes: [.v6]
)
