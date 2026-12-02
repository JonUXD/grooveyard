import SwiftUI
import ExporterCore

struct SelectView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Choose music and options",
                       subtitle: "Pick the artists to copy and how the folders on your player should look.")
            HStack(alignment: .top, spacing: 14) {
                artistsCard
                optionsCard
            }
            HStack {
                Text(model.planning ? "Updating…" : "\(Format.number(model.selectedFileCount)) files selected")
                    .font(.system(size: 14)).foregroundColor(Theme.secondaryText)
                Spacer()
                Button("Back") { model.step = .scan }.buttonStyle(SecondaryButtonStyle())
                Button("Preview folders") { model.step = .preview }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.plan == nil || model.selectedFileCount == 0)
            }
        }
    }

    // MARK: Artists

    private var artistsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Artists").font(.system(size: 16, weight: .semibold))
            HStack {
                TextField("Search artists", text: $model.artistSearch)
                    .textFieldStyle(.roundedBorder)
                Button("All") { model.selectAllArtists() }.buttonStyle(SecondaryButtonStyle())
                Button("None") { model.selectNoArtists() }.buttonStyle(SecondaryButtonStyle())
            }
            Text("\(Format.number(model.artists.count - model.deselectedArtists.count)) of \(Format.number(model.artists.count)) artists selected")
                .font(.system(size: 12)).foregroundColor(Theme.secondaryText)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.filteredArtists) { artist in
                        Toggle(isOn: Binding(
                            get: { model.isArtistSelected(artist.key) },
                            set: { model.setArtist(artist.key, selected: $0) })
                        ) {
                            HStack {
                                Text(artist.name).lineLimit(1)
                                Spacer(minLength: 8)
                                Text("\(artist.trackCount) tracks")
                                    .font(.system(size: 12)).foregroundColor(Theme.secondaryText)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.vertical, 5)
                    }
                }
            }
            .frame(height: 420)
        }
        .card()
    }

    // MARK: Folder options

    private var presetBinding: Binding<String> {
        Binding(
            get: { model.scheme.matchingPreset?.id ?? "custom" },
            set: { id in
                guard let preset = NamingScheme.presets.first(where: { $0.id == id }) else { return }
                var next = preset.scheme
                next.discFolders = model.scheme.discFolders
                model.scheme = next
            })
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Folder options").font(.system(size: 16, weight: .semibold))

            optionRow("Style") {
                Picker("", selection: presetBinding) {
                    ForEach(NamingScheme.presets, id: \.id) { Text($0.title).tag($0.id) }
                    if model.scheme.matchingPreset == nil { Text("Custom").tag("custom") }
                }
                .labelsHidden()
            }

            Divider()

            optionRow("Folder levels") {
                Picker("", selection: $model.scheme.structure) {
                    ForEach(NamingScheme.Structure.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
            }

            if model.scheme.hasAlbumFolder {
                optionRow("Album folder") {
                    Picker("", selection: $model.scheme.albumFormat) {
                        ForEach(NamingScheme.AlbumFormat.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                }
            }

            optionRow("Track number") {
                Picker("", selection: $model.scheme.numberFormat) {
                    ForEach(NamingScheme.NumberFormat.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
            }

            optionRow("File name") {
                Picker("", selection: $model.scheme.songContent) {
                    ForEach(NamingScheme.SongContent.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
            }

            if model.scheme.hasAlbumFolder {
                Toggle("Put multi-disc albums in Disc 1, Disc 2 folders", isOn: $model.scheme.discFolders)
                    .toggleStyle(.checkbox)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(model.scheme.exampleLine).font(Theme.mono).textSelection(.enabled)
                Text(model.scheme.pattern).font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.secondaryText)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))

            Text("Files are copied exactly as they are and never overwritten.")
                .font(.system(size: 12)).foregroundColor(Theme.secondaryText)
        }
        .card()
        .frame(width: 400)
    }

    private func optionRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundColor(Theme.secondaryText)
            content()
        }
    }
}
