// swift-tools-version:5.7
import PackageDescription

// PROVISIONAL: the macOS deployment target must be confirmed with `sw_vers` /
// `xcodebuild -version` on the real Mac (spec section 2). Adjust here if needed.
let package = Package(
    name: "MusicExporter",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "ExporterCore", targets: ["ExporterCore"])
    ],
    targets: [
        // Pure logic: no AppKit/SwiftUI/AppleScript. Keep it that way.
        .target(name: "ExporterCore"),
        .testTarget(name: "ExporterCoreTests", dependencies: ["ExporterCore"])
    ]
)
