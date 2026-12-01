// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LoudibleDownloadQueue",
    platforms: [.macOS(.v14)],
    products: [.library(name: "LoudibleDownloadQueue", targets: ["LoudibleDownloadQueue"])],
    dependencies: [.package(url: "https://github.com/x-sheep/swift-property-based.git", from: "2.0.0")],
    targets: [
        .target(name: "LoudibleScheduling"),
        .target(name: "LoudibleDownloadQueue", dependencies: ["LoudibleScheduling"]),
        .testTarget(name: "SchedulingTests", dependencies: [
            "LoudibleScheduling", .product(name: "PropertyBased", package: "swift-property-based")
        ]),
        .testTarget(name: "DownloadQueueTests", dependencies: [
            "LoudibleDownloadQueue", .product(name: "PropertyBased", package: "swift-property-based")
        ]),
    ]
)
