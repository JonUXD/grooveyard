import SwiftUI

/// Colours and small reusable styles, taken from the approved mockup (teal accent, warm cards).
enum Theme {
    static let accent = Color(red: 0x0F / 255, green: 0x76 / 255, blue: 0x6E / 255)
    static let cardFill = Color(nsColor: .controlBackgroundColor)
    static let cardStroke = Color.primary.opacity(0.12)
    static let secondaryText = Color.secondary
    static let warning = Color(red: 0.72, green: 0.38, blue: 0.0)
    static let danger = Color(red: 0.75, green: 0.18, blue: 0.15)
    static let mono = Font.system(size: 12.5, design: .monospaced)
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cardFill))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke, lineWidth: 1))
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View { modifier(CardStyle(padding: padding)) }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 18)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(configuration.isPressed ? 0.10 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cardStroke, lineWidth: 1))
    }
}

/// Page title + one-line explanation, as at the top of every screen in the mockup.
struct PageHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 26, weight: .bold))
            Text(subtitle).font(.system(size: 14)).foregroundColor(Theme.secondaryText)
        }
    }
}

struct StatCard: View {
    let value: String
    let label: String
    var tint: Color = Theme.accent
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(size: 30, weight: .bold)).foregroundColor(tint)
            Text(label).font(.system(size: 13)).foregroundColor(Theme.secondaryText)
        }
        .card()
    }
}

enum Format {
    static func bytes(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
    static func duration(_ seconds: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        f.allowedUnits = seconds >= 3600 ? [.hour, .minute] : (seconds >= 60 ? [.minute, .second] : [.second])
        return f.string(from: max(1, seconds.rounded())) ?? "\(Int(seconds)) s"
    }
    static func number(_ n: Int) -> String {
        n.formatted(.number)
    }
}
