import SwiftUI
import ExporterEngine

struct ExportView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            switch model.exportPhase {
            case .idle: idle
            case .running: running
            case .done: done
            case .failed(let message): failed(message)
            }
        }
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Ready to copy",
                       subtitle: "Each file is copied, checked against the original, then moved into place.")
            VStack(alignment: .leading, spacing: 8) {
                Text("\(Format.number(model.selectedFileCount)) files").font(.system(size: 22, weight: .bold))
                if let destination = model.destination {
                    Text("to \(destination.appendingPathComponent("Music").path)").font(Theme.mono)
                }
                if let pre = model.preflight {
                    Text("About \(Format.bytes(pre.bytesNeeded)) of new data. Files already on the player are skipped.")
                        .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                }
                Text("Existing files are never overwritten or deleted.")
                    .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                Divider().padding(.vertical, 4)
                Toggle("Skip files already on the drive with the same size and date (fast)", isOn: $model.quickCheck)
                    .toggleStyle(.checkbox)
                Toggle("Check every new copy after writing it (safer, slower)", isOn: $model.verifyCopies)
                    .toggleStyle(.checkbox)
            }
            .card(padding: 22)
            HStack {
                Button("Back") { model.step = .preview }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Start export") { model.startExport() }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var running: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Copying…", subtitle: "Keep the player connected until this finishes.")
            VStack(alignment: .leading, spacing: 12) {
                if let p = model.progress {
                    ProgressView(value: Double(p.completed), total: Double(max(p.total, 1)))
                    Text("\(Format.number(p.completed)) of \(Format.number(p.total)) files, \(Format.bytes(p.bytesCopied)) written")
                        .font(.system(size: 14))
                    Text(p.currentPath).font(Theme.mono).lineLimit(1).truncationMode(.middle)
                        .foregroundColor(Theme.secondaryText)
                } else {
                    ProgressView()
                    Text("Starting…").font(.system(size: 14))
                }
            }
            .card(padding: 22)
            HStack {
                Spacer()
                Button("Cancel") { model.cancelExport() }.buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func failed(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Export did not start", subtitle: "Nothing was copied.")
            Text(message).font(.system(size: 14)).foregroundColor(Theme.danger).card(padding: 22)
            HStack {
                Button("Back") { model.resetExport(); model.step = .preview }.buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let s = model.summary {
                PageHeader(title: s.cancelled > 0 ? "Export cancelled" : "Export finished",
                           subtitle: s.cancelled > 0
                               ? "Files already copied are complete and verified. Run it again to continue."
                               : "Your files are on the player.")
                HStack(spacing: 14) {
                    StatCard(value: Format.number(s.copied), label: "Copied")
                    StatCard(value: Format.number(s.alreadyPresent), label: "Already there")
                    StatCard(value: Format.number(s.conflicts + s.failed), label: "Not copied",
                             tint: (s.conflicts + s.failed) == 0 ? Theme.accent : Theme.danger)
                    StatCard(value: Format.bytes(s.bytesCopied), label: "Written")
                }
                problemsCard(s)
                Text("Took \(Format.duration(s.duration)). \(Format.bytes(s.bytesCopied)) written.")
                    .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                if s.appleDoubleFilesRemoved > 0 {
                    Text("Removed \(s.appleDoubleFilesRemoved) hidden helper files macOS created on the drive.")
                        .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                }
                if s.staleFilesRemoved > 0 {
                    Text("Removed \(s.staleFilesRemoved) unfinished temporary files from an earlier run.")
                        .font(.system(size: 13)).foregroundColor(Theme.secondaryText)
                }
            }
            HStack {
                Button("Export again") { model.resetExport(); model.step = .select }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Show in Finder") { model.showInFinder() }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func problemsCard(_ s: ExportSummary) -> some View {
        let problems: [(String, String)] = s.results.compactMap { r -> (String, String)? in
            switch r.outcome {
            case .conflict(let m): return (r.relativePath, "Different file already there. \(m)")
            case .failed(let m): return (r.relativePath, m)
            default: return nil
            }
        }
        if !problems.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Files that were not copied").font(.system(size: 16, weight: .semibold))
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(problems.prefix(200).enumerated()), id: \.offset) { _, p in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.0).font(Theme.mono).lineLimit(1).truncationMode(.middle)
                                Text(p.1).font(.system(size: 12)).foregroundColor(Theme.danger)
                            }
                        }
                        if problems.count > 200 {
                            Text("…and \(problems.count - 200) more").font(.system(size: 12)).foregroundColor(Theme.secondaryText)
                        }
                    }
                }
                .frame(maxHeight: 240)
            }
            .card()
        }
    }
}
