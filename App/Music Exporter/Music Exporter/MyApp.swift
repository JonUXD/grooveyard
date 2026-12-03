import SwiftUI
import ExporterUI

@main
struct MusicExporterAppMain: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup { RootView(model: model) }
    }
}
