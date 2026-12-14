import Foundation

struct RemovedItem: Codable, Identifiable, Hashable {
    let id: UUID
    let fileName: String
    let familyName: String
    let originalPath: String
    let storedFileName: String
    let removedAt: Date
    let allMacs: Bool
}

/// Holds removed fonts for 30 days so they can be restored.
/// Lives in ~/Library/Application Support/Font Loop/Recently Removed.
final class RemovedStore {
    let dir: URL
    private let lock = NSLock()
    private let fm = FileManager.default
    private var indexURL: URL { dir.appendingPathComponent("index.json") }

    init(dir: URL) {
        self.dir = dir
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func items() -> [RemovedItem] {
        lock.lock()
        defer { lock.unlock() }
        return load()
    }

    /// Moves the file into the store. Throws if the file can't be moved,
    /// for example a font in /Library/Fonts without admin rights.
    func stash(_ url: URL, family: String, allMacs: Bool) throws -> RemovedItem {
        lock.lock()
        defer { lock.unlock() }
        let id = UUID()
        let stored = "\(id.uuidString)-\(url.lastPathComponent)"
        try fm.moveItem(at: url, to: dir.appendingPathComponent(stored))
        let item = RemovedItem(
            id: id,
            fileName: url.lastPathComponent,
            familyName: family,
            originalPath: url.path,
            storedFileName: stored,
            removedAt: Date(),
            allMacs: allMacs
        )
        var all = load()
        all.insert(item, at: 0)
        save(all)
        return item
    }

    /// Puts the file back where it was and returns its location.
    func restore(_ item: RemovedItem) throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        let source = dir.appendingPathComponent(item.storedFileName)
        let destination = URL(fileURLWithPath: item.originalPath)
        if fm.fileExists(atPath: destination.path) {
            // A copy is already back in place (synced from another Mac); drop the stored one.
            try? fm.removeItem(at: source)
        } else {
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: source, to: destination)
        }
        save(load().filter { $0.id != item.id })
        return destination
    }

    func purge(olderThan days: Int = 30) {
        lock.lock()
        defer { lock.unlock() }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        var keep: [RemovedItem] = []
        for item in load() {
            if item.removedAt < cutoff {
                try? fm.removeItem(at: dir.appendingPathComponent(item.storedFileName))
            } else {
                keep.append(item)
            }
        }
        save(keep)
    }

    private func load() -> [RemovedItem] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([RemovedItem].self, from: data)) ?? []
    }

    private func save(_ items: [RemovedItem]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(items) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}
