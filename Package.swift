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
        .library(name: "ExporterEngine", targets: ["ExporterEngine"]),
        .executable(name: "music-scan", targets: ["music-scan"])
    ],
    targets: [
        // Pure logic: no AppKit/SwiftUI/AppleScript. Keep it that way.
        .target(name: "ExporterCore"),
        // Reads Music through osascript (macOS only). No UI.
        .target(name: "MusicReader", dependencies: ["ExporterCore"]),
        // Safe copier: temp file, SHA-256 check, atomic rename, no overwrite. Foundation + CryptoKit only.
        .target(name: "ExporterEngine", dependencies: ["ExporterCore"]),
        // Command line check of the real library; copies only with an explicit --copy.
        .executableTarget(name: "music-scan", dependencies: ["ExporterCore", "MusicReader", "ExporterEngine"]),
        .testTarget(name: "ExporterCoreTests", dependencies: ["ExporterCore"]),
        .testTarget(name: "ExporterEngineTests", dependencies: ["ExporterEngine", "ExporterCore"])
    ]
)
