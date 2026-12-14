import Foundation
import CoreText
import CryptoKit

struct DuplicateCopy: Identifiable, Hashable {
    let url: URL
    let version: String
    let versionNumber: Double
    let glyphs: Int
    let modified: Date
    let format: String
    let sha: String
    var id: String { url.path }

    var isSystemWide: Bool { url.path.hasPrefix("/Library/") }
}

struct DuplicateGroup: Identifiable, Hashable {
    let postScriptName: String
    let displayName: String
    let face: FontFace?
    let copies: [DuplicateCopy]
    let recommended: URL
    let kind: String
    var id: String { postScriptName }

    static func == (lhs: DuplicateGroup, rhs: DuplicateGroup) -> Bool {
        lhs.id == rhs.id && lhs.copies == rhs.copies
    }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var bytesToRecover: Int64 {
        copies.filter { $0.url != recommended }.reduce(Int64(0)) { sum, copy in
            sum + Int64((try? copy.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
    }
}

enum DuplicateFinder {

    /// Groups single face font files that share a PostScript name. Collections are skipped.
    static func find(in dirs: [URL]) -> [DuplicateGroup] {
        var byName: [String: [(DuplicateCopy, FontFace?)]] = [:]
        for dir in dirs {
            for url in FontScanner.fontFiles(in: dir) {
                let ext = url.pathExtension.lowercased()
                guard ext == "ttf" || ext == "otf" else { continue }
                guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
                      descriptors.count == 1,
                      let data = try? Data(contentsOf: url)
                else { continue }
                let font = CTFontCreateWithFontDescriptor(descriptors[0], 12, nil)
                let ps = CTFontCopyPostScriptName(font) as String
                let version = (CTFontCopyName(font, kCTFontVersionNameKey) as String?) ?? "Unknown version"
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                let isCFF = data.count >= 4 && data.u32(0) == 0x4F54_544F
                let copy = DuplicateCopy(
                    url: url,
                    version: version,
                    versionNumber: versionNumber(version),
                    glyphs: CTFontGetGlyphCount(font),
                    modified: modified,
                    format: isCFF ? "OpenType CFF" : "TrueType",
                    sha: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                )
                byName[ps, default: []].append((copy, FontScanner.faces(at: url).first))
            }
        }

        var groups: [DuplicateGroup] = []
        for (ps, entries) in byName where entries.count > 1 {
            let copies = entries.map { $0.0 }
            let best = copies.max { a, b in
                (a.versionNumber, a.glyphs, a.modified) < (b.versionNumber, b.glyphs, b.modified)
            } ?? copies[0]
            let kind: String
            if Set(copies.map { $0.sha }).count == 1 {
                kind = "Same font, \(copies.count) copies"
            } else if Set(copies.map { $0.format }).count > 1 {
                kind = "OTF and TTF"
            } else {
                kind = "Version conflict"
            }
            let face = entries.first?.1
            let display = face.map { $0.style == "Regular" ? $0.family : "\($0.family) \($0.style)" } ?? ps
            groups.append(DuplicateGroup(
                postScriptName: ps,
                displayName: display,
                face: face,
                copies: copies.sorted { $0.url == best.url && $1.url != best.url },
                recommended: best.url,
                kind: kind
            ))
        }
        return groups.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    /// Pulls the first number out of a version string such as "Version 8.000;FontCreator".
    static func versionNumber(_ s: String) -> Double {
        guard let range = s.range(of: #"\d+(\.\d+)?"#, options: .regularExpression) else { return 0 }
        return Double(s[range]) ?? 0
    }
}
