// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RetroSpace",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "RetroSpace",
            path: "Sources/RetroSpace",
            swiftSettings: [.unsafeFlags(["-Osize"], .when(configuration: .release))],
            linkerSettings: [.linkedFramework("AppKit")]
        )
    ]
)
