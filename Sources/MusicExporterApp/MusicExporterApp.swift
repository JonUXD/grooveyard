import SwiftUI
import ExporterUI

/// Development entry point: `swift run MusicExporterApp`.
/// The real app (Xcode target) uses the same RootView from ExporterUI.
@main
struct ExporterApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Music Exporter") {
            RootView(model: model)
                .onAppear { activateAsRegularApp() }
        }
        .windowResizability(.contentMinSize)
    }
}
