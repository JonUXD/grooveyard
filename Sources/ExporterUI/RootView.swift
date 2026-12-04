import SwiftUI
import AppKit

/// The whole window: step list on the left, current screen on the right.
public struct RootView: View {
    @ObservedObject var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model)
                .frame(width: 250)
            Divider()
            ScrollView {
                content
                    .padding(28)
                    .frame(maxWidth: 920, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(minWidth: 1000, minHeight: 680)
    }

    @ViewBuilder
    private var content: some View {
        switch model.step {
        case .scan: ScanView(model: model)
        case .select: SelectView(model: model)
        case .preview: PreviewView(model: model)
        case .export: ExportView(model: model)
        }
    }
}

private struct Sidebar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                // The app's own icon (a generic icon when run from Terminal with `swift run`).
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 36, height: 36)
                Text("Music Exporter").font(.system(size: 17, weight: .bold))
            }
            .padding(.bottom, 18)

            ForEach(Step.allCases) { step in
                Button {
                    if model.canGo(to: step) { model.step = step }
                } label: {
                    StepRow(step: step, current: model.step == step, done: model.isDone(step))
                }
                .buttonStyle(.plain)
                .disabled(!model.canGo(to: step))
            }

            Spacer()

            Text("Apple Music is only read. Nothing in your library is changed, moved or deleted.")
                .font(.system(size: 12))
                .foregroundColor(Theme.secondaryText)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct StepRow: View {
    let step: Step
    let current: Bool
    let done: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(done || current ? Theme.accent : Color.primary.opacity(0.10))
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                } else {
                    Text("\(step.rawValue + 1)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(current ? .white : .secondary)
                }
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(step.title).font(.system(size: 14, weight: .semibold))
                Text(step.subtitle).font(.system(size: 12)).foregroundColor(Theme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(current ? Theme.accent.opacity(0.12) : Color.clear))
        .opacity(isEnabled ? 1 : 0.5)
        .contentShape(Rectangle())
    }
}
