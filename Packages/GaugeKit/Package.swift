// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GaugeKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GaugeCore", targets: ["GaugeCore"])
    ],
    targets: [
        .target(name: "GaugeCore"),
        .testTarget(name: "GaugeCoreTests", dependencies: ["GaugeCore"]),
    ],
    swiftLanguageModes: [.v6]
)
