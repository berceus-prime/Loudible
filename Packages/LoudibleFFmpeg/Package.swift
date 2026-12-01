// swift-tools-version:6.0
import Foundation
import PackageDescription

/// The pinned build is found relative to this package, including when Xcode builds Loudible.
let ffmpeg = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vendor/ffmpeg").path

let package = Package(
    name: "LoudibleFFmpeg",
    platforms: [.macOS(.v14)],
    products: [.library(name: "LoudibleFFmpeg", targets: ["LoudibleFFmpeg"])],
    targets: [
        .systemLibrary(name: "CFFmpegHeaders"),
        .target(
            name: "FFmpegBridge",
            dependencies: ["CFFmpegHeaders"],
            cSettings: [.unsafeFlags(["-Wall", "-Wextra", "-Werror", "-I\(ffmpeg)/include"])],
            linkerSettings: [
                .unsafeFlags(["-L\(ffmpeg)/lib"]),
                .linkedLibrary("avformat"), .linkedLibrary("avcodec"), .linkedLibrary("avutil"),
            ]
        ),
        .target(name: "LoudibleFFmpeg", dependencies: ["FFmpegBridge"]),
        .testTarget(name: "LoudibleFFmpegTests", dependencies: ["LoudibleFFmpeg"]),
    ]
)
