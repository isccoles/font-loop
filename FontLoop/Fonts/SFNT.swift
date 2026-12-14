import Foundation

// Minimal reader and writer for OpenType / TrueType files (the "sfnt" container).
// Font Loop only rewrites a few metadata tables (name, OS/2, head, post, hhea);
// every other table, including all glyph data, is copied through untouched.

enum SFNTError: LocalizedError {
    case notAFont
    case collection
    case truncated
    case missingTable(String)
    case nameTableTooLarge

    var errorDescription: String? {
        switch self {
        case .notAFont: return "The file isn't an OpenType or TrueType font."
        case .collection: return "Font collections (.ttc) can't be edited yet."
        case .truncated: return "The font file is damaged or incomplete."
        case .missingTable(let t): return "The font has no \(t) table."
        case .nameTableTooLarge: return "The font's name table is too large to rewrite."
        }
    }
}

extension Data {
    func u16(_ offset: Int) -> UInt16 {
        let i = startIndex + offset
        return UInt16(self[i]) << 8 | UInt16(self[i + 1])
    }

    func u32(_ offset: Int) -> UInt32 {
        let i = startIndex + offset
        return UInt32(self[i]) << 24 | UInt32(self[i + 1]) << 16 | UInt32(self[i + 2]) << 8 | UInt32(self[i + 3])
    }

    mutating func setU16(_ offset: Int, _ value: UInt16) {
        let i = startIndex + offset
        self[i] = UInt8(value >> 8)
        self[i + 1] = UInt8(value & 0xFF)
    }

    mutating func setU32(_ offset: Int, _ value: UInt32) {
        let i = startIndex + offset
        self[i] = UInt8(value >> 24)
        self[i + 1] = UInt8((value >> 16) & 0xFF)
        self[i + 2] = UInt8((value >> 8) & 0xFF)
        self[i + 3] = UInt8(value & 0xFF)
    }

    mutating func appendU16(_ value: UInt16) {
        append(UInt8(value >> 8))
        append(UInt8(value & 0xFF))
    }

    mutating func appendU32(_ value: UInt32) {
        append(UInt8(value >> 24))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8(value & 0xFF))
    }
}

struct SFNTFont {
    var sfntVersion: UInt32
    var tables: [String: Data]

    init(data input: Data) throws {
        let d = Data(input)
        guard d.count >= 12 else { throw SFNTError.truncated }
        let version = d.u32(0)
        if version == 0x7474_6366 { throw SFNTError.collection } // 'ttcf'
        guard version == 0x0001_0000 || version == 0x4F54_544F || version == 0x7472_7565 else {
            throw SFNTError.notAFont // not TrueType, 'OTTO' or 'true'
        }
        let count = Int(d.u16(4))
        guard d.count >= 12 + count * 16 else { throw SFNTError.truncated }

        var tables: [String: Data] = [:]
        for i in 0..<count {
            let record = 12 + i * 16
            let tag = String(bytes: d.subdata(in: record..<(record + 4)), encoding: .ascii) ?? "????"
            let offset = Int(d.u32(record + 8))
            let length = Int(d.u32(record + 12))
            guard offset + length <= d.count else { throw SFNTError.truncated }
            tables[tag] = d.subdata(in: offset..<(offset + length))
        }
        self.sfntVersion = version
        self.tables = tables
    }

    static func checksum(_ data: Data) -> UInt32 {
        var padded = Data(data)
        while padded.count % 4 != 0 { padded.append(0) }
        var sum: UInt32 = 0
        var i = 0
        while i < padded.count {
            sum = sum &+ padded.u32(i)
            i += 4
        }
        return sum
    }

    /// Writes a valid sfnt file: sorted table directory, 4 byte aligned tables,
    /// fresh table checksums and a recalculated head.checkSumAdjustment.
    func serialized() -> Data {
        let tags = tables.keys.sorted()
        let n = tags.count
        var pow2 = 1
        var entrySelector = 0
        while pow2 * 2 <= n {
            pow2 *= 2
            entrySelector += 1
        }
        let searchRange = pow2 * 16

        var header = Data()
        header.appendU32(sfntVersion)
        header.appendU16(UInt16(n))
        header.appendU16(UInt16(searchRange))
        header.appendU16(UInt16(entrySelector))
        header.appendU16(UInt16(n * 16 - searchRange))

        let directorySize = 12 + n * 16
        var records = Data()
        var body = Data()
        var headTableOffset: Int?

        for tag in tags {
            var table = tables[tag] ?? Data()
            if tag == "head", table.count >= 12 {
                table.setU32(8, 0)
                headTableOffset = directorySize + body.count
            }
            records.append(contentsOf: Array(tag.utf8.prefix(4)))
            records.appendU32(SFNTFont.checksum(table))
            records.appendU32(UInt32(directorySize + body.count))
            records.appendU32(UInt32(table.count))
            body.append(table)
            while body.count % 4 != 0 { body.append(0) }
        }

        var out = header
        out.append(records)
        out.append(body)
        if let headOffset = headTableOffset {
            let total = SFNTFont.checksum(out)
            out.setU32(headOffset + 8, 0xB1B0_AFBA &- total)
        }
        return out
    }
}

struct NameRecord {
    var platformID: UInt16
    var encodingID: UInt16
    var languageID: UInt16
    var nameID: UInt16
    var bytes: Data

    var string: String? {
        switch platformID {
        case 0, 3: return String(data: bytes, encoding: .utf16BigEndian)
        case 1: return String(data: bytes, encoding: .macOSRoman)
        default: return nil
        }
    }
}

struct NameTable {
    var records: [NameRecord]

    init(data input: Data) throws {
        let d = Data(input)
        guard d.count >= 6 else { throw SFNTError.truncated }
        let count = Int(d.u16(2))
        let storage = Int(d.u16(4))
        var records: [NameRecord] = []
        for i in 0..<count {
            let r = 6 + i * 12
            guard r + 12 <= d.count else { break }
            let length = Int(d.u16(r + 8))
            let start = storage + Int(d.u16(r + 10))
            guard start + length <= d.count else { continue }
            let languageID = d.u16(r + 4)
            // Language tag records (format 1 tables) are dropped; the rewrite is format 0.
            guard languageID < 0x8000 else { continue }
            records.append(NameRecord(
                platformID: d.u16(r),
                encodingID: d.u16(r + 2),
                languageID: languageID,
                nameID: d.u16(r + 6),
                bytes: d.subdata(in: start..<(start + length))
            ))
        }
        self.records = records
    }

    /// Best available string for a name ID: Windows English first, then any Windows, Mac, Unicode.
    func string(_ nameID: UInt16) -> String? {
        let matches = records.filter { $0.nameID == nameID }
        let ordered = matches.filter { $0.platformID == 3 && $0.languageID == 0x409 }
            + matches.filter { $0.platformID == 3 && $0.languageID != 0x409 }
            + matches.filter { $0.platformID == 1 }
            + matches.filter { $0.platformID == 0 }
        for record in ordered {
            if let s = record.string, !s.isEmpty { return s }
        }
        return nil
    }

    mutating func set(_ nameID: UInt16, _ value: String, encodingID: UInt16) {
        records.removeAll { $0.nameID == nameID && ($0.platformID == 3 || $0.platformID == 0) }
        records.append(NameRecord(
            platformID: 3,
            encodingID: encodingID,
            languageID: 0x409,
            nameID: nameID,
            bytes: value.data(using: .utf16BigEndian) ?? Data()
        ))
    }

    func serialized() throws -> Data {
        let sorted = records.sorted {
            ($0.platformID, $0.encodingID, $0.languageID, $0.nameID) < ($1.platformID, $1.encodingID, $1.languageID, $1.nameID)
        }
        var out = Data()
        var storage = Data()
        out.appendU16(0)
        out.appendU16(UInt16(sorted.count))
        out.appendU16(UInt16(6 + sorted.count * 12))
        for record in sorted {
            guard storage.count + record.bytes.count <= 0xFFFF else { throw SFNTError.nameTableTooLarge }
            out.appendU16(record.platformID)
            out.appendU16(record.encodingID)
            out.appendU16(record.languageID)
            out.appendU16(record.nameID)
            out.appendU16(UInt16(record.bytes.count))
            out.appendU16(UInt16(storage.count))
            storage.append(record.bytes)
        }
        out.append(storage)
        return out
    }
}
