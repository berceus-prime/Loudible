// swift-tools-version:6.0
import Foundation
import PackageDescription

// Generated galleries live beside their views; they are developer output, not package resources.
let appSources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Sources/LoudibleApp")
let previewGalleries = ((try? FileManager.default.contentsOfDirectory(atPath: appSources.path)) ?? [])
    .filter { $0.hasSuffix("-Previews") }

let package = Package(
    name: "Loudible",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Loudible", targets: ["Loudible"]),
        // Consumed by the app target of App/Loudible.xcodeproj.
        .library(name: "LoudibleApp", targets: ["LoudibleApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/Alamofire/Alamofire.git", from: "5.12.0"),
        .package(url: "https://github.com/theblixguy/swift-bylaws.git", from: "0.7.0"),
        .package(url: "https://github.com/x-sheep/swift-property-based.git", from: "2.0.0"),
        .package(path: "Packages/LoudibleFFmpeg"),
        .package(path: "Packages/LoudibleDownloadQueue"),
    ],
    targets: [
        // Business rules only: Foundation, no UI frameworks, no network/crypto/Keychain code.
        .target(name: "LoudibleCore", dependencies: [
            .product(name: "LoudibleDownloadQueue", package: "LoudibleDownloadQueue"),
        ]),
        // Audible HTTP API, Keychain, and file downloads.
        .target(
            name: "LoudibleAdapters",
            dependencies: [
                "LoudibleCore",
                .product(name: "LoudibleFFmpeg", package: "LoudibleFFmpeg"),
                .product(name: "Alamofire", package: "Alamofire"),
            ]
        ),
        // Testable view models. Foundation + Observation only.
        .target(
            name: "LoudiblePresentation",
            dependencies: ["LoudibleCore"]
        ),
        // Views, the composition root, and the launcher. A library so that the `swift run` shell
        // below, the Xcode project's app target, and the snapshot tests can all use it.
        .target(
            name: "LoudibleApp",
            dependencies: [
                "LoudibleCore",
                "LoudibleAdapters",
                "LoudiblePresentation",
            ],
            exclude: previewGalleries
        ),
        // `swift run Loudible`. The Xcode project has its own shell around the same launcher.
        .executableTarget(
            name: "Loudible",
            dependencies: ["LoudibleApp"],
            // SwiftPM's default build system (swiftbuild) stamps the executable with the
            // deployment target as its SDK version (LC_BUILD_VERSION sdk 14.0). macOS then runs
            // the app in compatibility mode with the pre-macOS 26 design: an opaque title bar and
            // a flat sidebar instead of Liquid Glass. Record SDK 26 so the app gets the current
            // system design. Xcode builds against the real SDK and does not need this.
            linkerSettings: [.unsafeFlags([
                "-Xlinker",
                "-platform_version",
                "-Xlinker",
                "macos",
                "-Xlinker",
                "14.0",
                "-Xlinker",
                "26.0"
            ])]),

        .target(
            name: "TestSupport",
            dependencies: ["LoudibleCore", "LoudiblePresentation", "LoudibleApp"],
            path: "Tests/TestSupport"
        ),
        .testTarget(
            name: "ArchitectureTests",
            dependencies: [.product(name: "Bylaws", package: "swift-bylaws")]
        ),
        .testTarget(
            name: "CoreTests",
            dependencies: [
                "LoudibleCore", "TestSupport",
                .product(name: "PropertyBased", package: "swift-property-based"),
            ]
        ),
        .testTarget(
            name: "AdaptersTests",
            dependencies: [
                "LoudibleAdapters", "LoudibleCore", "TestSupport",
                .product(name: "LoudibleFFmpeg", package: "LoudibleFFmpeg"),
                .product(name: "PropertyBased", package: "swift-property-based"),
            ],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "PresentationTests",
            dependencies: [
                "LoudiblePresentation", "LoudibleCore", "TestSupport",
                .product(name: "PropertyBased", package: "swift-property-based"),
            ]
        ),
    ]
)
