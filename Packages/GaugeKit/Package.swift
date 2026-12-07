// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GaugeKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GaugeCore", targets: ["GaugeCore"]),
        .library(name: "SystemKit", targets: ["SystemKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-collections", from: "1.7.7")
    ],
    targets: [
        .target(
            name: "GaugeCore",
            dependencies: [.product(name: "DequeModule", package: "swift-collections")]),
        .testTarget(name: "GaugeCoreTests", dependencies: ["GaugeCore"]),
        .target(name: "SystemKit"),
        .testTarget(name: "SystemKitTests", dependencies: ["SystemKit"]),
    ],
    swiftLanguageModes: [.v6]
)
