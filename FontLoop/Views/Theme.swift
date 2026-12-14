import SwiftUI
import AppKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

/// Font Loop's palette. Black and orange in dark mode, warm white and orange in light mode.
struct Theme {
    let isDark: Bool

    init(_ scheme: ColorScheme) { isDark = scheme == .dark }

    var accent: Color { Color(hex: 0xFF7A45) }
    var onAccent: Color { Color(hex: 0x0B0C10) }
    var accentSoft: Color { Color(hex: 0xFF7A45, alpha: isDark ? 0.13 : 0.14) }
    var accentGlow: Color { Color(hex: 0xFF7A45, alpha: isDark ? 0.45 : 0.30) }
    var accentText: Color { isDark ? Color(hex: 0xFF9B73) : Color(hex: 0xC2410C) }

    var windowTint: Color { isDark ? Color(hex: 0x121318) : Color(hex: 0xF3F3F6) }
    var panel: Color { isDark ? Color.white.opacity(0.04) : Color.white.opacity(0.78) }
    var panelStrong: Color { isDark ? Color.white.opacity(0.07) : Color.white }
    var border: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.08) }
    var chip: Color { isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.05) }
    var chipSelected: Color { isDark ? Color(hex: 0xF4F4F6) : Color(hex: 0x141418) }
    var chipSelectedText: Color { isDark ? Color(hex: 0x0B0C10) : .white }

    var text: Color { isDark ? Color(hex: 0xF4F4F6) : Color(hex: 0x141418) }
    var secondary: Color { isDark ? Color(hex: 0xA1A1AA) : Color(hex: 0x55555E) }
    var tertiary: Color { isDark ? Color(hex: 0x8E8E99) : Color(hex: 0x6B6B75) }

    var green: Color { isDark ? Color(hex: 0x3DDC84) : Color(hex: 0x1E9E5A) }
    var greenText: Color { isDark ? Color(hex: 0x5BE39A) : Color(hex: 0x11603A) }
    var greenSoft: Color { Color(hex: 0x3DDC84, alpha: isDark ? 0.14 : 0.18) }
    var violet: Color { isDark ? Color(hex: 0xA99BFF) : Color(hex: 0x6A55E0) }
    var violetText: Color { isDark ? Color(hex: 0xC9C0FF) : Color(hex: 0x4B36C4) }
    var violetSoft: Color { Color(hex: 0xA99BFF, alpha: isDark ? 0.14 : 0.18) }
    var danger: Color { isDark ? Color(hex: 0xFF5C66) : Color(hex: 0xD1343A) }
    var dangerSoft: Color { Color(hex: 0xFF5C66, alpha: 0.10) }
    var onDanger: Color { isDark ? Color(hex: 0x0B0C10) : .white }

    func color(for badge: SyncBadge) -> Color {
        switch badge {
        case .allMacs: return green
        case .syncing: return accent
        case .thisMacOnly: return violet
        case .paused: return tertiary
        }
    }
}

/// Lets any view read the theme for the current light or dark appearance.
struct ThemeReader<Content: View>: View {
    @Environment(\.colorScheme) var scheme
    let content: (Theme) -> Content

    init(@ViewBuilder content: @escaping (Theme) -> Content) {
        self.content = content
    }

    var body: some View { content(Theme(scheme)) }
}
