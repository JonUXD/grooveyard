import SwiftUI

struct PreviewView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Check the folders",
                       subtitle: "This is how your player's Music folder will look. Nothing is copied yet.")
            destinationCard
            treeCard
            HStack {
                Button("Back") { model.step = .select }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Continue to export") { model.step = .export }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canGoToExport)
            }
        }
    }

    private var destinationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Where to copy").font(.system(size: 16, weight: .semibold))
            HStack {
                Text(model.destination.map { $0.path } ?? "No folder chosen yet")
                    .font(Theme.mono)
                    .lineLimit(1).truncationMode(.middle)
                    .foregroundColor(model.destination == nil ? Theme.secondaryText : .primary)
                Spacer()
                Button(model.destination == nil ? "Choose folder…" : "Change…") { model.chooseDestination() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            if let error = model.destinationError {
                Text(error).font(.system(size: 13)).foregroundColor(Theme.danger)
            } else if let pre = model.preflight {
                let free = pre.bytesAvailable.map { Format.bytes($0) } ?? "unknown"
                Text("Needs \(Format.bytes(pre.bytesNeeded)) of new space. \(free) free on the destination.")
                    .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
            } else {
                Text("Your music goes into a Music folder inside the folder you choose.")
                    .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
            }
        }
        .card()
    }

    private var treeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let tree = model.tree {
                HStack {
                    Text("Music/").font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Text("\(Format.number(model.selectedFileCount)) files in \(Format.number(tree.totalFolders)) folders")
                        .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                }
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(tree.lines) { line in
                            HStack(spacing: 6) {
                                Image(systemName: line.isFolder ? "folder" : "music.note")
                                    .font(.system(size: 11))
                                    .foregroundColor(line.isFolder ? Theme.accent : Theme.secondaryText)
                                Text(line.name)
                                    .font(Theme.mono)
                                    .fontWeight(line.isFolder ? .semibold : .regular)
                                    .lineLimit(1)
                                if let note = line.note {
                                    Text(note).font(.system(size: 11)).foregroundColor(Theme.warning).lineLimit(1)
                                }
                            }
                            .padding(.leading, CGFloat(line.depth) * 18)
                        }
                        if tree.hiddenFolders > 0 {
                            Text("…and \(Format.number(tree.hiddenFolders)) more folders")
                                .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                                .padding(.top, 6)
                        }
                    }
                }
                .frame(height: 380)
            } else {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Preparing the folder list…").font(.system(size: 14))
                }
            }
        }
        .card()
    }
}
