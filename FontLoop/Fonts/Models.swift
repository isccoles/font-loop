import Foundation
import CoreText

/// Broad style buckets used by the library filter chips.
enum FontCategory: String, CaseIterable, Identifiable {
    case all = "All"
    case sans = "Sans"
    case serif = "Serif"
    case script = "Script"
    case display = "Display"
    case mono = "Mono"
    case other = "Other"

    var id: String { rawValue }

    /// The chips shown in the library. "Other" is only reachable through All.
    static var filters: [FontCategory] { [.all, .sans, .serif, .script, .display, .mono] }
}

/// One face (one style) inside a font file.
struct FontFace: Identifiable, Hashable {
    let id: String
    let url: URL
    let fileName: String
    let postScriptName: String
    let family: String
    let style: String
    let weight: Int
    let isItalic: Bool
    let category: FontCategory
    let descriptor: CTFontDescriptor
    let created: Date

    static func == (lhs: FontFace, rhs: FontFace) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Builds a CTFont straight from the file, so previews work even before macOS registers the font.
    func ctFont(size: CGFloat) -> CTFont {
        CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }
}

/// A family as the user thinks of it: every installed style that shares a family name.
struct FontFamily: Identifiable, Hashable {
    let name: String
    let faces: [FontFace]
    let category: FontCategory
    let added: Date

    var id: String { name }

    var fileNames: Set<String> { Set(faces.map { $0.fileName }) }

    var fileURLs: [URL] {
        var seen = Set<String>()
        return faces.compactMap { face in
            seen.insert(face.url.path).inserted ? face.url : nil
        }
    }

    /// The face closest to Regular, used for cards and as the default preview.
    var primaryFace: FontFace {
        let upright = faces.filter { !$0.isItalic }
        let pool = upright.isEmpty ? faces : upright
        return pool.min { abs($0.weight - 400) < abs($1.weight - 400) } ?? faces[0]
    }

    var styleCountLabel: String { faces.count == 1 ? "1 style" : "\(faces.count) styles" }
}

/// Where a family stands across the user's Macs.
enum SyncBadge {
    case allMacs
    case syncing
    case thisMacOnly
    case paused

    var label: String {
        switch self {
        case .allMacs: return "On all Macs"
        case .syncing: return "Syncing"
        case .thisMacOnly: return "This Mac only"
        case .paused: return "Sync paused"
        }
    }
}

/// A Mac that has checked in to the shared library.
struct DeviceInfo: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var isLaptop: Bool
    var lastSync: Date
    var fontCount: Int
}

enum ActivityKind: String, Codable {
    case added, installed, updated, removed, restored, fixed, error
}

struct ActivityItem: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    let kind: ActivityKind
    let title: String
    let detail: String

    init(_ kind: ActivityKind, _ title: String, _ detail: String, date: Date = Date()) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.date = date
    }
}

enum FontFiles {
    static let extensions: Set<String> = ["ttf", "otf", "ttc", "otc"]

    static func isFont(_ name: String) -> Bool {
        extensions.contains((name as NSString).pathExtension.lowercased())
    }
}
