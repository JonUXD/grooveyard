// swift-tools-version:5.7
import PackageDescription

// PROVISIONAL: the macOS deployment target must be confirmed (spec section 2). Verified so far:
// macOS 26.7.3, Xcode 27.2, Swift 6.3.3. Adjust here if needed.
let package = Package(
    name: "MusicExporter",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "ExporterCore", targets: ["ExporterCore"]),
        .library(name: "MusicReader", targets: ["MusicReader"]),
        .executable(name: "music-scan", targets: ["music-scan"])
    ],
    targets: [
        // Pure logic: no AppKit/SwiftUI/AppleScript. Keep it that way.
        .target(name: "ExporterCore"),
        // Reads Music through osascript (macOS only). No UI.
        .target(name: "MusicReader", dependencies: ["ExporterCore"]),
        // Read-only command line check of the real library.
        .executableTarget(name: "music-scan", dependencies: ["ExporterCore", "MusicReader"]),
        .testTarget(name: "ExporterCoreTests", dependencies: ["ExporterCore"])
    ]
)
