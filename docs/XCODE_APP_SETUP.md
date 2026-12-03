# Xcode app setup (Milestone 5, local build)

How the Xcode app project in `App/` was created, so it can be redone later. The app itself is not in the Xcode project: all screens and logic live in the Swift package (`Sources/ExporterUI`). The Xcode project only holds a tiny `@main` file, the app settings (Info, signing) and the app icon later on.

Written 2026-12-02. Tested with Xcode 27.2 on macOS 26.7. Menu names may differ slightly in other Xcode versions.

## Before you start
- The package builds and the tests pass: `swift build` and `swift test`.
- `swift run MusicExporterApp` opens the window (this is the development version of the same app).

## 1. Create the project
1. Xcode > File > New > Project.
2. macOS > App > Next.
3. Product Name `Music Exporter`, Interface **SwiftUI**, Language **Swift**. Next.
4. Save it inside the repo, in a new folder `App/` (`~/Documents/GitHub/apple-music-exporter/App`).
5. Untick "Create Git repository" (the repo already exists).

## 2. Add the package
1. File > Add Package Dependencies... > **Add Local...**
2. Choose the repo folder (the one containing `Package.swift`) > Add Package.
3. In the list of products, add **ExporterUI** to the `Music Exporter` app target. (Only ExporterUI is needed; it brings in the rest.)

## 3. Replace the app file
1. Open the generated file named like `Music_ExporterApp.swift` and replace its contents with:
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
2. Delete `ContentView.swift` (Move to Trash).

## 4. App settings
1. Click the project (blue icon) > target `Music Exporter` > **General**: set Minimum Deployments to macOS **13.0**.
2. **Signing & Capabilities**: delete the **App Sandbox** capability (the trash/minus icon). Reason: the app reads Music through a script and copies files anywhere the user chooses; the sandbox would block that. Revisit when distributing (Milestone 7).
3. **Info** tab > add a row `Privacy - AppleEvents Sending Usage Description` (key `NSAppleEventsUsageDescription`) with the value: `Music Exporter reads your library from Music. Nothing is changed.`
4. Signing: "Sign to Run Locally" or your personal team is fine for local use.

## 5. Run and check
1. Press Run (Cmd+R).
2. Click **Scan Music Library**. macOS asks whether "Music Exporter" may control Music. Click Allow.
3. Note what name the prompt shows. The scan should take about 10 seconds for ~2,900 tracks.
4. Walk through Select, Preview and Export using an existing, empty test folder (for example `mkdir /tmp/app-test`).

## If the prompt names the wrong app, or never appears
The reader currently runs `/usr/bin/osascript` as a child process, so macOS may attribute the permission to something other than the app. If so, tell the AI assistant: the planned fix is to run the same script in-process (`NSAppleScript`) so the prompt names Music Exporter.

Check or reset permission: System Settings > Privacy & Security > Automation. To reset and see the prompt again: `tccutil reset AppleEvents`.

## Notes
- Do not add the package's source files to the Xcode project by hand; they come from the package dependency.
- Keep the Xcode project under `App/`; commit it (`App/Music Exporter.xcodeproj` and the `App/Music Exporter` folder). Do not commit `xcuserdata` (Xcode ignores it normally; add it to `.gitignore` if it shows up in `git status`).
- Changes to the screens or logic are made in `Sources/ExporterUI` and show up in both `swift run MusicExporterApp` and the Xcode app.
