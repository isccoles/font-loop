import SwiftUI
import AppKit

/// Blurs whatever is behind the window, the base of the glass look.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger, inverted }
    var kind: Kind = .primary
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(configuration: configuration, kind: kind, compact: compact)
    }

    private struct PillButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        let compact: Bool
        @Environment(\.colorScheme) var scheme
        @Environment(\.isEnabled) var isEnabled

        var body: some View {
            let t = Theme(scheme)
            configuration.label
                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                .padding(.horizontal, compact ? 12 : 16)
                .frame(minHeight: compact ? 30 : 36)
                .foregroundStyle(foreground(t))
                .background(Capsule().fill(background(t)))
                .overlay(Capsule().strokeBorder(kind == .secondary ? t.border : .clear, lineWidth: 1))
                .shadow(color: kind == .primary && isEnabled ? t.accentGlow : .clear, radius: 12)
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
                .contentShape(Capsule())
        }

        private func foreground(_ t: Theme) -> Color {
            switch kind {
            case .primary: return t.onAccent
            case .secondary: return t.text
            case .danger: return t.onDanger
            case .inverted: return t.chipSelectedText
            }
        }

        private func background(_ t: Theme) -> Color {
            switch kind {
            case .primary: return t.accent
            case .secondary: return t.panelStrong
            case .danger: return t.danger
            case .inverted: return t.chipSelected
            }
        }
    }
}

struct ChipButtonStyle: ButtonStyle {
    var selected: Bool
    var accentWhenSelected = false

    func makeBody(configuration: Configuration) -> some View {
        ChipBody(configuration: configuration, selected: selected, accentWhenSelected: accentWhenSelected)
    }

    private struct ChipBody: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        let accentWhenSelected: Bool
        @Environment(\.colorScheme) var scheme

        var body: some View {
            let t = Theme(scheme)
            let fill = selected ? (accentWhenSelected ? t.accent : t.chipSelected) : t.chip
            let text = selected ? (accentWhenSelected ? t.onAccent : t.chipSelectedText) : t.text
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .foregroundStyle(text)
                .background(Capsule().fill(fill))
                .overlay(Capsule().strokeBorder(selected ? .clear : t.border, lineWidth: 1))
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Capsule())
        }
    }
}

struct PanelModifier: ViewModifier {
    var radius: CGFloat
    var padding: CGFloat
    @Environment(\.colorScheme) var scheme

    func body(content: Content) -> some View {
        let t = Theme(scheme)
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(t.panel))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(t.border, lineWidth: 1))
    }
}

extension View {
    func panel(radius: CGFloat = 22, padding: CGFloat = 18) -> some View {
        modifier(PanelModifier(radius: radius, padding: padding))
    }
}

struct StatusDot: View {
    var color: Color
    var glow = false
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .shadow(color: glow ? color.opacity(0.6) : .clear, radius: 5)
            .accessibilityHidden(true)
    }
}

struct PillTag: View {
    var text: String
    var foreground: Color
    var background: Color
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
    }
}

/// The big title row at the top of each tool screen.
struct ScreenHeader<Trailing: View>: View {
    var symbol: String
    var title: String
    var subtitle: String
    var accentIcon = true
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        HStack(alignment: .center, spacing: 16) {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(accentIcon ? t.accent : t.chip)
                .shadow(color: accentIcon ? t.accentGlow : .clear, radius: 12)
                .overlay(
                    Image(systemName: symbol)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(accentIcon ? t.onAccent : t.text)
                )
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 28, weight: .bold)).foregroundStyle(t.text)
                Text(subtitle).font(.system(size: 13)).foregroundStyle(t.secondary)
            }
            Spacer(minLength: 12)
            trailing()
        }
    }
}

struct EmptyState: View {
    var symbol: String
    var title: String
    var message: String
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(t.green)
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(t.text)
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(t.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .panel(radius: 24, padding: 20)
    }
}

/// Toggle drawn as a switch in the accent color.
struct AccentSwitch: View {
    var title: String
    @Binding var isOn: Bool
    var body: some View {
        Toggle(title, isOn: $isOn)
            .toggleStyle(.switch)
            .tint(Color(hex: 0xFF7A45))
    }
}

extension ActivityKind {
    var symbol: String {
        switch self {
        case .added: return "plus"
        case .installed: return "arrow.down"
        case .updated: return "arrow.triangle.2.circlepath"
        case .removed: return "trash"
        case .restored: return "arrow.uturn.backward"
        case .fixed: return "wand.and.stars"
        case .error: return "exclamationmark.triangle"
        }
    }

    func colors(_ t: Theme) -> (Color, Color) {
        switch self {
        case .added, .installed, .updated: return (t.accentSoft, t.accent)
        case .fixed: return (t.violetSoft, t.violetText)
        case .removed, .error: return (t.dangerSoft, t.danger)
        case .restored: return (t.greenSoft, t.greenText)
        }
    }
}

struct ActivityRow: View {
    var item: ActivityItem
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        let colors = item.kind.colors(t)
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colors.0)
                .overlay(Image(systemName: item.kind.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(colors.1))
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(t.text).lineLimit(1)
                Text(item.detail).font(.system(size: 12)).foregroundStyle(t.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(item.date, style: .time).font(.system(size: 12)).foregroundStyle(t.tertiary)
        }
        .frame(minHeight: 40)
    }
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

func relativeTime(_ date: Date) -> String {
    RelativeDateTimeFormatter().localizedString(for: date, relativeTo: Date())
}
