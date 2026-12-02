# Checkpoint 006 — 2026-12-01

**Phase:** Local MVP. **Objective:** Milestone 5, the SwiftUI app. **Spec:** §3 (screens), §5 (folder styles), §7 (source folders). Previous: checkpoint 005 (safe copier, verified).

## Status
Written in a Linux sandbox without a Swift toolchain, then **verified on the Mac 2026-12-02**: `swift build` clean on the first try, all tests pass, and the developer tried the app window and screens (`swift run` stays running while the window is open).

## Written this session
- `Sources/ExporterCore/LibrarySelection.swift`: artists list and the selection rule (folders + artists).
- `Sources/ExporterCore/PlanTree.swift`: folder tree lines for Preview (max 300 lines).
- `Tests/ExporterCoreTests/SelectionAndTreeTests.swift`: 10 tests.
- `Sources/ExporterUI/`: `Theme`, `Labels`, `AppModel`, `RootView`, `ScanView`, `SelectView`, `PreviewView`, `ExportView`.
- `Sources/MusicExporterApp/MusicExporterApp.swift`: development entry point.
- `Package.swift`: macOS 13, new targets `ExporterUI`, `MusicExporterApp`.

## Commands to run on the Mac
```
swift build
swift test 2>&1 | grep -E "Executed|error|failed"
swift run MusicExporterApp
```
First run: macOS asks whether Terminal may control Music (already allowed from earlier runs). In the app: Scan, Select (try unticking an artist and changing the style), Preview, choose an **existing, empty test folder** (not your iPod Music folder), Export, then check with `find <folder>/Music | head`.

## Xcode app target (after the package builds)
1. Xcode > File > New > Project > macOS > App. Name `Music Exporter`, Interface SwiftUI, Language Swift. Save it **inside the repo** in a folder `App/`.
2. File > Add Package Dependencies > Add Local... > choose the repo folder (the one with `Package.swift`). Add the product `ExporterUI` to the app target.
3. Replace the generated `...App.swift` with:
   ```swift
   import SwiftUI
   import ExporterUI

   @main
   struct MusicExporterAppMain: App {
       @StateObject private var model = AppModel()
       var body: some Scene {
           WindowGroup { RootView(model: model) }
       }
   }
   ```
   Delete the generated `ContentView.swift`.
4. Target > Signing & Capabilities: remove **App Sandbox** (local build only; the signed release is decided in M7). Target > Info: add `Privacy - AppleEvents Sales Usage Description`, i.e. key `NSAppleEventsUsageDescription`, value "Music Exporter reads your library from Music. Nothing is changed."
5. Set Minimum Deployment to macOS 13.0. Run. Click Scan and check which name the Automation prompt shows (this is the open risk).

## Decisions
See `DEVELOPMENT_LOG.md`, entry 2026-12-01 (Checkpoint 006).
