import SwiftUI
import AppKit

/// The Font Loop mark: an fl ligature whose top bar loops into the l.
/// Drawn from the same geometry as the logo SVG (viewBox 1 -2 96 96).
enum FLMarkGeometry {
    static func path(in rect: CGRect) -> CGMutablePath {
        let scale = min(rect.width, rect.height) / 96
        let originX = rect.minX + (rect.width - 96 * scale) / 2
        let originY = rect.minY + (rect.height - 96 * scale) / 2
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: originX + (x - 1) * scale, y: originY + (y + 2) * scale)
        }
        let path = CGMutablePath()
        path.move(to: p(28, 90))
        path.addLine(to: p(28, 40))
        path.addCurve(to: p(45, 22), control1: p(28, 28), control2: p(35, 22))
        path.addLine(to: p(60, 22))
        path.addCurve(to: p(80, 11), control1: p(72, 22), control2: p(80, 18))
        path.addCurve(to: p(68, 4), control1: p(80, 5), control2: p(74, 2))
        path.addCurve(to: p(60, 22), control1: p(62, 6), control2: p(60, 12))
        path.addLine(to: p(60, 80))
        path.addCurve(to: p(72, 88), control1: p(60, 86), control2: p(64, 89))
        path.move(to: p(18, 46))
        path.addLine(to: p(40, 46))
        return path
    }
}

struct FLMark: Shape {
    func path(in rect: CGRect) -> Path {
        Path(FLMarkGeometry.path(in: rect))
    }
}

/// The mark as a stroked view. `weight` is the stroke width in logo units (out of 96).
struct FLMarkView: View {
    var color: Color
    var size: CGFloat
    var weight: CGFloat = 9

    var body: some View {
        FLMark()
            .stroke(color, style: StrokeStyle(lineWidth: size / 96 * weight, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

/// The app icon tile used in the sidebar and menu bar panel.
struct FLAppTile: View {
    var size: CGFloat = 34
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(t.accent)
            .shadow(color: t.accentGlow, radius: size * 0.35)
            .overlay(FLMarkView(color: t.onAccent, size: size * 0.66, weight: 10))
            .frame(width: size, height: size)
    }
}

enum FLMarkImage {
    /// Template image for the menu bar. macOS tints it for light and dark menu bars.
    static let menuBarIcon: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(FLMarkGeometry.path(in: rect))
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(rect.width / 96 * 11)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Font Loop"
        return image
    }()
}
