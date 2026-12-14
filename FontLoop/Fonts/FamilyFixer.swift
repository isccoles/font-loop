import Foundation

/// One file inside a family that needs merging, with the names it will get.
struct FixMember: Identifiable, Hashable {
    let url: URL
    let originalFamily: String
    let label: String          // "Bold", "ExtraLight", "Two"
    let style: String          // "Bold Italic", "Two Slant"
    let isItalic: Bool
    let weight: Int
    var id: String { url.path }
}

/// A group of files that installed as separate families but belong together.
struct FixPlan: Identifiable, Hashable {
    let base: String
    let members: [FixMember]
    let issues: [String]
    let usesWeights: Bool
    var id: String { base }

    struct FamilyCount: Hashable {
        let name: String
        let count: Int
    }

    var originalFamilies: [FamilyCount] {
        let grouped = Dictionary(grouping: members, by: { $0.originalFamily })
        return grouped.map { FamilyCount(name: $0.key, count: $0.value.count) }.sorted { $0.name < $1.name }
    }

    var summary: String {
        let files = members.count == 1 ? "1 file" : "\(members.count) files"
        let fams = originalFamilies.count
        return "\(files) installed as \(fams) separate famil\(fams == 1 ? "y" : "ies")"
    }
}

/// A fix that was applied this session, kept so it can be undone.
struct FixRecord: Identifiable, Hashable {
    let id = UUID()
    let plan: FixPlan
    let backupDir: URL
    let date: Date
}

enum FamilyFixer {

    private static let styleWords: Set<String> = ["italic", "oblique", "slant", "slanted"]

    private static let weightMap: [String: Int] = [
        "thin": 100, "hairline": 100,
        "extralight": 200, "xlight": 200, "ultralight": 200,
        "light": 300,
        "book": 400, "regular": 400, "normal": 400, "roman": 400,
        "medium": 500,
        "semibold": 600, "demibold": 600, "demi": 600,
        "bold": 700,
        "extrabold": 800, "xbold": 800, "ultrabold": 800, "heavy": 800,
        "black": 900, "ultra": 900, "fat": 900
    ]

    private static let labelMap: [String: String] = [
        "xlight": "ExtraLight", "ultralight": "ExtraLight", "extralight": "ExtraLight",
        "semibold": "SemiBold", "demibold": "DemiBold",
        "extrabold": "ExtraBold", "xbold": "ExtraBold", "ultrabold": "UltraBold"
    ]

    private static let numberWords = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    private struct Info {
        let url: URL
        let family: String
        let subfamily: String
        let words: [String]
        let italic: Bool
        let italicWord: String
        let weight: Int
        let fsItalic: Bool
    }

    // MARK: Detection

    static func detect(urls: [URL]) -> [FixPlan] {
        var infos: [Info] = []
        for url in urls {
            let ext = url.pathExtension.lowercased()
            guard ext == "ttf" || ext == "otf",
                  let data = try? Data(contentsOf: url),
                  let font = try? SFNTFont(data: data),
                  let nameData = font.tables["name"],
                  let names = try? NameTable(data: nameData),
                  let family = names.string(1)
            else { continue }

            // Fonts that already declare a separate typographic family are left alone.
            if let typo = names.string(16), typo != family { continue }

            let subfamily = names.string(2) ?? "Regular"
            var weight = 400
            var fsItalic = false
            if let os2 = font.tables["OS/2"], os2.count >= 64 {
                weight = Int(os2.u16(4))
                fsItalic = os2.u16(62) & 0x01 != 0
            }

            var words = family.split(separator: " ").map(String.init)
            var italicWord = ""
            while words.count > 1, let last = words.last, styleWords.contains(last.lowercased()) {
                italicWord = last
                words.removeLast()
            }
            let subLower = subfamily.lowercased()
            if italicWord.isEmpty {
                if subLower.contains("oblique") { italicWord = "Oblique" }
                else if subLower.contains("slant") { italicWord = "Slant" }
                else if subLower.contains("italic") || fsItalic { italicWord = "Italic" }
            }
            infos.append(Info(
                url: url, family: family, subfamily: subfamily, words: words,
                italic: !italicWord.isEmpty, italicWord: italicWord.isEmpty ? "Italic" : italicWord,
                weight: weight, fsItalic: fsItalic
            ))
        }

        // Possible shared family names: every name with its last word removed.
        let bases = Set(infos.filter { $0.words.count >= 2 }.map { $0.words.dropLast().joined(separator: " ") })

        var groups: [String: [(info: Info, remainder: String)]] = [:]
        for info in infos {
            let full = info.words.joined(separator: " ")
            if bases.contains(full) {
                // The plain family ("Gotham") joins the group with its subfamily as the style.
                let sub = info.subfamily.split(separator: " ")
                    .map(String.init)
                    .filter { !styleWords.contains($0.lowercased()) }
                    .joined(separator: " ")
                groups[full, default: []].append((info, sub.isEmpty ? "Regular" : sub))
            } else if info.words.count >= 2 {
                let base = info.words.dropLast().joined(separator: " ")
                groups[base, default: []].append((info, info.words.last ?? "Regular"))
            }
        }

        var plans: [FixPlan] = []
        for (base, entries) in groups {
            let remainders = Set(entries.map { $0.remainder.lowercased() })
            let originalFamilies = Set(entries.map { $0.info.family })
            guard entries.count >= 2, remainders.count >= 2, originalFamilies.count >= 2 else { continue }
            plans.append(makePlan(base: base, entries: entries))
        }
        return plans.sorted { $0.base.localizedCaseInsensitiveCompare($1.base) == .orderedAscending }
    }

    private static func makePlan(base: String, entries: [(info: Info, remainder: String)]) -> FixPlan {
        let lowerRemainders = Set(entries.map { $0.remainder.lowercased() })
        let usesWeights = lowerRemainders.allSatisfy { weightMap[$0] != nil }

        // Words that aren't weights ("One", "Two") get closely spaced weights so they sort in order.
        let unknown = lowerRemainders.filter { weightMap[$0] == nil }.sorted { a, b in
            let ia = numberWords.firstIndex(of: a) ?? 100
            let ib = numberWords.firstIndex(of: b) ?? 100
            return ia == ib ? a < b : ia < ib
        }
        let hasUltraOrHeavy = lowerRemainders.contains("ultra") || lowerRemainders.contains("heavy") || lowerRemainders.contains("fat")

        func weight(for remainder: String) -> Int {
            let key = remainder.lowercased()
            if key == "black" { return hasUltraOrHeavy ? 800 : 900 }
            if key == "heavy" && lowerRemainders.contains("black") { return 800 }
            if let w = weightMap[key] { return w }
            return 400 + 10 * (unknown.firstIndex(of: key) ?? 0)
        }

        let members: [FixMember] = entries.map { entry in
            let key = entry.remainder.lowercased()
            let label = labelMap[key] ?? (key == "regular" ? "Regular" : entry.remainder)
            let style: String
            if entry.info.italic {
                style = label == "Regular" ? entry.info.italicWord : "\(label) \(entry.info.italicWord)"
            } else {
                style = label
            }
            return FixMember(
                url: entry.info.url,
                originalFamily: entry.info.family,
                label: label,
                style: style,
                isItalic: entry.info.italic,
                weight: weight(for: entry.remainder)
            )
        }.sorted { ($0.weight, $0.isItalic ? 1 : 0) < ($1.weight, $1.isItalic ? 1 : 0) }

        var issues: [String] = []
        issues.append(usesWeights ? "Each weight is named as its own family" : "Each style is named as its own family")
        issues.append("No shared family name")

        let upright = entries.filter { !$0.info.italic }
        let byWeight = Dictionary(grouping: upright, by: { $0.info.weight })
        if let clash = byWeight.first(where: { $0.value.count > 1 }) {
            let names = clash.value.map { $0.remainder }.sorted()
            issues.append("\(names.joined(separator: " and ")) both claim weight \(clash.key)")
        }
        if entries.contains(where: { $0.info.italic && !$0.info.fsItalic }) {
            issues.append("\(entries.first(where: { $0.info.italic })?.info.italicWord ?? "Italic") styles aren't marked italic")
        }

        return FixPlan(base: base, members: members, issues: issues, usesWeights: usesWeights)
    }

    // MARK: Rewriting

    /// Returns the fixed font data for one member. Glyphs are untouched and the
    /// PostScript name is kept, so documents that use the font still find it.
    static func rewrite(_ member: FixMember, base: String) throws -> Data {
        var font = try SFNTFont(data: Data(contentsOf: member.url))
        guard let nameData = font.tables["name"] else { throw SFNTError.missingTable("name") }
        var names = try NameTable(data: nameData)

        let postScript = names.string(6) ?? (base + "-" + member.style).replacingOccurrences(of: " ", with: "")
        let uniqueID = names.string(3) ?? postScript
        let encoding = names.records.first(where: { $0.platformID == 3 })?.encodingID ?? 1

        // Old Mac platform names would contradict the new ones, so they are dropped.
        names.records.removeAll { $0.platformID == 1 }

        let legacyFamily = member.label == "Regular" ? base : "\(base) \(member.label)"
        let fullName = member.style == "Regular" ? base : "\(base) \(member.style)"
        names.set(1, legacyFamily, encodingID: encoding)
        names.set(2, member.isItalic ? "Italic" : "Regular", encodingID: encoding)
        names.set(3, uniqueID, encodingID: encoding)
        names.set(4, fullName, encodingID: encoding)
        names.set(6, postScript, encodingID: encoding)
        names.set(16, base, encodingID: encoding)
        names.set(17, member.style, encodingID: encoding)
        font.tables["name"] = try names.serialized()

        if var os2 = font.tables["OS/2"], os2.count >= 64 {
            os2.setU16(4, UInt16(member.weight))
            var fs = os2.u16(62)
            fs &= ~UInt16(0x61)                    // clear italic, bold and regular bits
            fs |= member.isItalic ? 0x01 : 0x40
            os2.setU16(62, fs)
            font.tables["OS/2"] = os2
        }
        if var head = font.tables["head"], head.count >= 46 {
            head.setU16(44, member.isItalic ? 0x02 : 0)
            font.tables["head"] = head
        }
        if member.isItalic, var post = font.tables["post"], post.count >= 8, post.u32(4) == 0 {
            post.setU32(4, UInt32(bitPattern: Int32(-10 * 65536))) // italic angle -10°
            font.tables["post"] = post
            if var hhea = font.tables["hhea"], hhea.count >= 22 {
                hhea.setU16(18, 1000)                   // caret slope rise
                hhea.setU16(20, 176)                    // caret slope run, tan(10°) × 1000
                font.tables["hhea"] = hhea
            }
        }
        return font.serialized()
    }
}
