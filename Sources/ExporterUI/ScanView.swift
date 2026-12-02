import SwiftUI
import ExporterCore

struct ScanView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            switch model.scanPhase {
            case .idle:
                idle
            case .scanning:
                scanning
            case .done:
                done
            case .failed(let message, let needsPermission):
                failed(message: message, needsPermission: needsPermission)
            }
        }
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Read your Music library",
                       subtitle: "Start by scanning. This only reads track details and file locations.")
            VStack(alignment: .leading, spacing: 12) {
                Text("Allow access to Music").font(.system(size: 16, weight: .semibold))
                Text("macOS will ask whether Music Exporter may control Music. Click Allow. You can change this later in System Settings, under Privacy & Security, then Automation.")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.secondaryText)
                Button("Scan Music Library") { model.scan() }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)
            }
            .card(padding: 22)
        }
    }

    private var scanning: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Reading your library…",
                       subtitle: "This takes a few seconds for a large library. Music is only read, never changed.")
            HStack(spacing: 14) {
                ProgressView().controlSize(.small)
                Text("Asking Music for your tracks").font(.system(size: 14))
            }
            .card(padding: 22)
        }
    }

    private func failed(message: String, needsPermission: Bool) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Could not read your library", subtitle: "Nothing was changed.")
            VStack(alignment: .leading, spacing: 12) {
                Text(message).font(.system(size: 14)).foregroundColor(Theme.danger)
                HStack {
                    if needsPermission {
                        Button("Open Automation settings") { model.openAutomationSettings() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Button("Try again") { model.scan() }.buttonStyle(PrimaryButtonStyle())
                }
            }
            .card(padding: 22)
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Library scanned", subtitle: "Here is what Music told us about your library.")

            HStack(spacing: 14) {
                StatCard(value: Format.number(model.totalTracks), label: "Tracks found")
                StatCard(value: Format.number(model.readyCount), label: "Ready to export")
                StatCard(value: Format.number(model.unavailableCount), label: "Unavailable, will be skipped",
                         tint: model.unavailableCount == 0 ? Theme.accent : Theme.warning)
            }

            HStack(alignment: .top, spacing: 14) {
                foldersCard
                unavailableCard
            }

            HStack {
                Button("Scan again") { model.scan() }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Choose what to export") { model.step = .select }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var foldersCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Where your files are").font(.system(size: 16, weight: .semibold))
            Text("Untick a folder to leave its tracks out of the export.")
                .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.folders, id: \.path) { folder in
                        Divider()
                        Toggle(isOn: Binding(
                            get: { model.isFolderIncluded(folder.path) },
                            set: { model.setFolder(folder.path, included: $0) })
                        ) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(SourceFolders.displayPath(folder.path, home: NSHomeDirectory()))
                                        .font(Theme.mono)
                                        .lineLimit(2)
                                    Text(folder.isMain ? "Main folder, holds most of your tracks" : "Other location")
                                        .font(.system(size: 12)).foregroundColor(Theme.secondaryText)
                                }
                                Spacer(minLength: 8)
                                Text("\(Format.number(folder.trackCount))").font(.system(size: 13, weight: .semibold))
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.vertical, 10)
                    }
                }
            }
            .frame(maxHeight: 300)
        }
        .card()
    }

    private var unavailableCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.unavailableCount == 0 ? "Every track has a file" : "Why \(model.unavailableCount) tracks are unavailable")
                .font(.system(size: 16, weight: .semibold))
            if model.unavailableGroups.isEmpty {
                Text("Nothing will be skipped because of missing files.")
                    .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
            } else {
                ForEach(model.unavailableGroups) { group in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(group.count) × \(group.reason)").font(.system(size: 13))
                    }
                }
            }
        }
        .card()
    }
}
