import Foundation
import CoreText

/// Reads font files from disk and turns them into faces and families.
enum FontScanner {

    /// Font files directly inside a folder (not subfolders), skipping hidden files.
    static func fontFiles(in dir: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls.filter { FontFiles.isFont($0.lastPathComponent) }
    }

    /// Font files in a folder and its subfolders. Used for picking a folder in Add Fonts.
    static func fontFilesRecursive(in dir: URL) -> [URL] {
        guard let e = FileManager.default.enumerator(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var out: [URL] = []
        for case let url as URL in e where FontFiles.isFont(url.lastPathComponent) {
            out.append(url)
        }
        return out
    }

    static func faces(at url: URL) -> [FontFace] {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else {
            return []
        }
        let created = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
        return descriptors.map { d in
            let font = CTFontCreateWithFontDescriptor(d, 12, nil)
            let ps = CTFontCopyPostScriptName(font) as String
            let family = CTFontCopyFamilyName(font) as String
            let style = (CTFontCopyName(font, kCTFontStyleNameKey) as String?) ?? "Regular"
            let traits = CTFontGetSymbolicTraits(font)
            let italic = traits.contains(.traitItalic)
            let weight = os2Weight(font) ?? (traits.contains(.traitBold) ? 700 : 400)
            return FontFace(
                id: url.path + "#" + ps,
                url: url,
                fileName: url.lastPathComponent,
                postScriptName: ps,
                family: family,
                style: style,
                weight: weight,
                isItalic: italic,
                category: category(for: traits),
                descriptor: d,
                created: created
            )
        }
    }

    static func families(from faces: [FontFace]) -> [FontFamily] {
        // A PostScript name installed twice would show as two identical styles; keep the first.
        var seenPS = Set<String>()
        let unique = faces.filter { seenPS.insert($0.postScriptName).inserted }

        let grouped = Dictionary(grouping: unique, by: { $0.family })
        let families: [FontFamily] = grouped.map { name, members in
            let sorted = members.sorted {
                ($0.weight, $0.isItalic ? 1 : 0, $0.style) < ($1.weight, $1.isItalic ? 1 : 0, $1.style)
            }
            let probe = FontFamily(name: name, faces: sorted, category: .other, added: .distantPast)
            let added = members.map { $0.created }.max() ?? .distantPast
            return FontFamily(name: name, faces: sorted, category: probe.primaryFace.category, added: added)
        }
        return families.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// usWeightClass from the OS/2 table, which is more precise than Core Text's weight trait.
    static func os2Weight(_ font: CTFont) -> Int? {
        guard let cf = CTFontCopyTable(font, CTFontTableTag(kCTFontTableOS2), CTFontTableOptions(rawValue: 0)) else {
            return nil
        }
        let data = cf as Data
        guard data.count >= 6 else { return nil }
        let value = Int(data[data.startIndex + 4]) << 8 | Int(data[data.startIndex + 5])
        return value > 0 ? value : nil
    }

    static func category(for traits: CTFontSymbolicTraits) -> FontCategory {
        if traits.contains(.traitMonoSpace) { return .mono }
        // The top four bits of the symbolic traits hold the font's stylistic class.
        switch (traits.rawValue >> 28) & 0xF {
        case 1, 2, 3, 4, 5, 7: return .serif
        case 8: return .sans
        case 9: return .display
        case 10: return .script
        default: return .other
        }
    }
}
