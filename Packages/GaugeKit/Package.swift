// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GaugeKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GaugeCore", targets: ["GaugeCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-collections", from: "1.7.7")
    ],
    targets: [
        .target(
            name: "GaugeCore",
            dependencies: [.product(name: "DequeModule", package: "swift-collections")]),
        .testTarget(name: "GaugeCoreTests", dependencies: ["GaugeCore"]),
    ],
    swiftLanguageModes: [.v6]
)
