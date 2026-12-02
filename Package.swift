// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Lowgear",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LowgearCore"),
        .executableTarget(name: "Lowgear", dependencies: ["LowgearCore"]),
        .testTarget(name: "LowgearCoreTests", dependencies: ["LowgearCore"]),
    ]
)
