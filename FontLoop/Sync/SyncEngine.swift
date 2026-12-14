import Foundation
import CryptoKit

/// What the interface needs to know after each sync pass.
struct SyncSnapshot {
    var enabled = false
    var libraryNames: Set<String> = []
    var pending: Set<String> = []
    var excluded: Set<String> = []
    var devices: [DeviceInfo] = []
    var libraryBytes: Int64 = 0
    var lastSync: Date?
    var error: String?
    var localSignature = 0
}

/// Keeps ~/Library/Fonts on this Mac in step with a shared library folder,
/// by default "iCloud Drive/Font Loop".
///
/// Library layout:
///   Font Loop/Fonts/<font files>       the shared library
///   Font Loop/Removed/<file>.json      fonts removed from all Macs
///   Font Loop/Devices/<id>.json        one check in file per Mac
///
/// Each Mac remembers which installed fonts it manages (state.json in Application
/// Support), so it can tell a font that was removed from one that was never synced.
/// All file work happens on one serial queue.
final class SyncEngine {

    struct Config: Equatable {
        var enabled: Bool
        var root: URL
        var autoAdd: Bool
    }

    private struct LocalState: Codable {
        var managed: [String: String] = [:]   // file name → hash of the last synced version
        var excluded: Set<String> = []        // removed on this Mac only; never reinstalled here
    }

    private struct LibraryItem {
        let url: URL
        let downloaded: Bool
    }

    private struct Tombstone: Codable {
        let removedAt: Date
        let by: String
    }

    let userFonts: URL
    let removedStore: RemovedStore
    var onUpdate: ((SyncSnapshot, [ActivityItem]) -> Void)?

    private let queue = DispatchQueue(label: "app.fontloop.sync", qos: .utility)
    private let fm = FileManager.default
    private var config: Config
    private var state = LocalState()
    private let stateURL: URL
    private var hashCache: [String: (size: Int, modified: Date, hash: String)] = [:]
    private var watchers: [DirectoryWatcher] = []
    private var timer: DispatchSourceTimer?
    private var scheduled: DispatchWorkItem?
    private let deviceID: String
    private let deviceName: String
    private let deviceIsLaptop: Bool

    private var fontsDir: URL { config.root.appendingPathComponent("Fonts", isDirectory: true) }
    private var removedDir: URL { config.root.appendingPathComponent("Removed", isDirectory: true) }
    private var devicesDir: URL { config.root.appendingPathComponent("Devices", isDirectory: true) }

    init(userFonts: URL, supportDir: URL, removedStore: RemovedStore, config: Config) {
        self.userFonts = userFonts
        self.removedStore = removedStore
        self.config = config
        self.stateURL = supportDir.appendingPathComponent("state.json")

        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: "deviceID") {
            deviceID = id
        } else {
            deviceID = UUID().uuidString
            defaults.set(deviceID, forKey: "deviceID")
        }
        let name = Host.current().localizedName ?? "This Mac"
        deviceName = name
        deviceIsLaptop = SyncEngine.hardwareModel().contains("MacBook") || name.contains("MacBook")

        try? fm.createDirectory(at: supportDir, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: stateURL),
           let saved = try? JSONDecoder().decode(LocalState.self, from: data) {
            state = saved
        }
    }

    // MARK: Public API (safe to call from the main thread)

    func start() {
        queue.async {
            self.rebuildWatchers()
            self.startTimer()
            self.reconcile()
        }
    }

    func update(config newConfig: Config) {
        queue.async {
            guard newConfig != self.config else { return }
            let rootChanged = newConfig.root != self.config.root
            self.config = newConfig
            if rootChanged { self.rebuildWatchers() }
            self.reconcile()
        }
    }

    func syncNow() {
        queue.async { self.reconcile() }
    }

    /// Copies font files into ~/Library/Fonts. Returns the installed copies.
    func install(_ urls: [URL], completion: @escaping ([URL], [String]) -> Void) {
        queue.async {
            var installed: [URL] = []
            var errors: [String] = []
            try? self.fm.createDirectory(at: self.userFonts, withIntermediateDirectories: true)
            for url in urls {
                let name = url.lastPathComponent
                let destination = self.userFonts.appendingPathComponent(name)
                if self.fm.fileExists(atPath: destination.path) {
                    errors.append("\(name) is already installed")
                    continue
                }
                do {
                    try self.fm.copyItem(at: url, to: destination)
                    self.state.excluded.remove(name)
                    installed.append(destination)
                } catch {
                    errors.append("\(name): \(error.localizedDescription)")
                }
            }
            self.saveState()
            self.reconcile()
            DispatchQueue.main.async { completion(installed, errors) }
        }
    }

    /// Removes font files, keeping copies in Recently Removed for 30 days.
    /// With allMacs, the font also leaves the shared library and every other Mac.
    func remove(_ files: [(url: URL, family: String)], allMacs: Bool,
                completion: @escaping ([RemovedItem], [String]) -> Void) {
        queue.async {
            var items: [RemovedItem] = []
            var errors: [String] = []
            for file in files {
                let name = file.url.lastPathComponent
                let isUserFont = file.url.deletingLastPathComponent().standardizedFileURL.path
                    == self.userFonts.standardizedFileURL.path
                do {
                    let item = try self.removedStore.stash(file.url, family: file.family, allMacs: allMacs)
                    items.append(item)
                    guard isUserFont else { continue }
                    if allMacs {
                        self.writeTombstone(name)
                        try? self.fm.removeItem(at: self.fontsDir.appendingPathComponent(name))
                        self.state.managed[name] = nil
                        self.state.excluded.remove(name)
                    } else {
                        if self.state.managed[name] != nil
                            || self.fm.fileExists(atPath: self.fontsDir.appendingPathComponent(name).path) {
                            self.state.excluded.insert(name)
                        }
                        self.state.managed[name] = nil
                    }
                } catch {
                    let reason = file.url.path.hasPrefix("/Library/")
                        ? "it's in /Library/Fonts, which needs an administrator. Remove it in Finder."
                        : error.localizedDescription
                    errors.append("Couldn't remove \(name): \(reason)")
                }
            }
            self.saveState()
            self.reconcile()
            DispatchQueue.main.async { completion(items, errors) }
        }
    }

    func restore(_ items: [RemovedItem], completion: @escaping ([String]) -> Void) {
        queue.async {
            var errors: [String] = []
            for item in items {
                do {
                    let url = try self.removedStore.restore(item)
                    let name = item.fileName
                    guard url.deletingLastPathComponent().standardizedFileURL.path
                            == self.userFonts.standardizedFileURL.path else { continue }
                    self.state.excluded.remove(name)
                    if item.allMacs {
                        try? self.fm.removeItem(at: self.removedDir.appendingPathComponent(name + ".json"))
                        if self.config.enabled, (try? self.copyReplacing(url, to: self.fontsDir.appendingPathComponent(name))) != nil {
                            self.state.managed[name] = self.hash(url)
                        }
                    } else if self.fm.fileExists(atPath: self.fontsDir.appendingPathComponent(name).path) {
                        self.state.managed[name] = self.hash(url)
                    }
                } catch {
                    errors.append("Couldn't restore \(item.fileName): \(error.localizedDescription)")
                }
            }
            self.saveState()
            self.reconcile()
            DispatchQueue.main.async { completion(errors) }
        }
    }

    // MARK: Watching

    private func rebuildWatchers() {
        watchers = []
        var dirs = [userFonts]
        if fm.fileExists(atPath: config.root.path) {
            dirs.append(contentsOf: [fontsDir, removedDir])
        }
        for dir in dirs {
            if let w = DirectoryWatcher(url: dir, queue: queue, handler: { [weak self] in self?.schedule() }) {
                watchers.append(w)
            }
        }
    }

    private func startTimer() {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 60, repeating: 60, leeway: .seconds(10))
        t.setEventHandler { [weak self] in self?.reconcile() }
        t.resume()
        timer = t
    }

    /// Waits for a burst of file events to settle before syncing.
    private func schedule() {
        scheduled?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reconcile() }
        scheduled = work
        queue.asyncAfter(deadline: .now() + 2, execute: work)
    }

    // MARK: The sync pass

    private func reconcile() {
        var events: [ActivityItem] = []
        var snapshot = SyncSnapshot()
        snapshot.enabled = config.enabled
        snapshot.excluded = state.excluded

        let local = listLocal()
        snapshot.localSignature = signature(of: local)

        guard config.enabled else {
            publish(snapshot, events)
            return
        }

        // The library's parent (iCloud Drive or the chosen folder) has to exist.
        guard fm.fileExists(atPath: config.root.deletingLastPathComponent().path) else {
            snapshot.error = "The library folder can't be reached. Check that iCloud Drive is turned on."
            publish(snapshot, events)
            return
        }
        let hadRoot = fm.fileExists(atPath: fontsDir.path)
        do {
            for dir in [fontsDir, removedDir, devicesDir] {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        } catch {
            snapshot.error = "Couldn't create the library folder: \(error.localizedDescription)"
            publish(snapshot, events)
            return
        }
        if !hadRoot || watchers.count < 3 { rebuildWatchers() }

        var library = listLibrary()
        var tombstones = listTombstones()
        var localNow = local

        // 1. Fonts removed from all Macs elsewhere.
        for (name, tomb) in tombstones {
            guard let url = localNow[name] else { continue }
            if state.managed[name] != nil {
                let family = FontScanner.faces(at: url).first?.family ?? name
                if (try? removedStore.stash(url, family: family, allMacs: true)) != nil {
                    state.managed[name] = nil
                    localNow[name] = nil
                    events.append(ActivityItem(.removed, "\(family) removed", "Removed on \(tomb.by)"))
                }
            } else if let modified = modificationDate(url), modified > tomb.removedAt {
                // Installed again by hand after the removal, so it's a new add.
                try? fm.removeItem(at: removedDir.appendingPathComponent(name + ".json"))
                tombstones[name] = nil
            }
        }

        // 2. Install library fonts this Mac doesn't have yet.
        var pending = Set<String>()
        for (name, item) in library where localNow[name] == nil && tombstones[name] == nil {
            if state.excluded.contains(name) { continue }
            if state.managed[name] != nil {
                // Synced before but deleted outside Font Loop: treat as removed on this Mac only.
                state.managed[name] = nil
                state.excluded.insert(name)
                continue
            }
            guard item.downloaded else {
                try? fm.startDownloadingUbiquitousItem(at: item.url)
                pending.insert(name)
                continue
            }
            let destination = userFonts.appendingPathComponent(name)
            do {
                try copyReplacing(item.url, to: destination)
                state.managed[name] = hash(destination)
                localNow[name] = destination
                let family = FontScanner.faces(at: destination).first?.family ?? name
                events.append(ActivityItem(.installed, "\(family) installed", "From your library"))
            } catch {
                events.append(ActivityItem(.error, "Couldn't install \(name)", error.localizedDescription))
            }
        }

        // 3. Add this Mac's fonts to the library.
        for (name, url) in localNow where library[name] == nil && tombstones[name] == nil {
            if state.managed[name] != nil {
                // Was in the library, but the library copy was deleted directly. Stop managing it.
                state.managed[name] = nil
                continue
            }
            guard config.autoAdd, !state.excluded.contains(name) else { continue }
            let destination = fontsDir.appendingPathComponent(name)
            do {
                try copyReplacing(url, to: destination)
                state.managed[name] = hash(url)
                library[name] = LibraryItem(url: destination, downloaded: true)
                let family = FontScanner.faces(at: url).first?.family ?? name
                events.append(ActivityItem(.added, "\(family) added", "From \(deviceName)"))
            } catch {
                events.append(ActivityItem(.error, "Couldn't add \(name)", error.localizedDescription))
            }
        }

        // 4. Updates, such as a family fixed on one Mac.
        for (name, url) in localNow {
            guard let item = library[name], let last = state.managed[name] else { continue }
            guard item.downloaded else {
                try? fm.startDownloadingUbiquitousItem(at: item.url)
                continue
            }
            guard let localHash = hash(url), let libraryHash = hash(item.url) else { continue }
            if localHash == libraryHash {
                if last != localHash { state.managed[name] = localHash }
                continue
            }
            let localChanged = localHash != last
            let libraryChanged = libraryHash != last
            let pushLocal: Bool
            if localChanged && !libraryChanged {
                pushLocal = true
            } else if libraryChanged && !localChanged {
                pushLocal = false
            } else {
                pushLocal = (modificationDate(url) ?? .distantPast) > (modificationDate(item.url) ?? .distantPast)
            }
            do {
                if pushLocal {
                    try copyReplacing(url, to: item.url)
                    state.managed[name] = localHash
                } else {
                    try copyReplacing(item.url, to: url)
                    state.managed[name] = libraryHash
                }
                let family = FontScanner.faces(at: url).first?.family ?? name
                events.append(ActivityItem(.updated, "\(family) updated", pushLocal ? "Sent to your other Macs" : "From your library"))
            } catch {
                events.append(ActivityItem(.error, "Couldn't update \(name)", error.localizedDescription))
            }
        }

        // 5. Check in so other Macs can show this one.
        let now = Date()
        writeHeartbeat(DeviceInfo(id: deviceID, name: deviceName, isLaptop: deviceIsLaptop, lastSync: now, fontCount: localNow.count))

        saveState()
        snapshot.libraryNames = Set(library.keys).subtracting(tombstones.keys)
        snapshot.pending = pending
        snapshot.excluded = state.excluded
        snapshot.devices = readDevices()
        snapshot.libraryBytes = library.values.reduce(Int64(0)) { sum, item in
            sum + Int64((try? item.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        snapshot.lastSync = now
        snapshot.localSignature = signature(of: localNow)
        publish(snapshot, events)
    }

    private func publish(_ snapshot: SyncSnapshot, _ events: [ActivityItem]) {
        DispatchQueue.main.async { self.onUpdate?(snapshot, events) }
    }

    // MARK: Listing

    private func listLocal() -> [String: URL] {
        var out: [String: URL] = [:]
        for url in FontScanner.fontFiles(in: userFonts) {
            out[url.lastPathComponent] = url
        }
        return out
    }

    /// Library files, including iCloud files that are still in the cloud.
    private func listLibrary() -> [String: LibraryItem] {
        let keys: [URLResourceKey] = [.ubiquitousItemDownloadingStatusKey, .fileSizeKey]
        let urls = (try? fm.contentsOfDirectory(at: fontsDir, includingPropertiesForKeys: keys, options: [])) ?? []
        var out: [String: LibraryItem] = [:]
        for url in urls {
            var name = url.lastPathComponent
            var fileURL = url
            var downloaded = true
            if name.hasPrefix(".") {
                // Older macOS keeps cloud only files as ".Name.otf.icloud" placeholders.
                guard name.hasSuffix(".icloud") else { continue }
                name = String(name.dropFirst().dropLast(".icloud".count))
                fileURL = fontsDir.appendingPathComponent(name)
                downloaded = false
            } else if let status = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus {
                downloaded = status != .notDownloaded
            }
            guard FontFiles.isFont(name) else { continue }
            out[name] = LibraryItem(url: fileURL, downloaded: downloaded)
        }
        return out
    }

    private func listTombstones() -> [String: Tombstone] {
        let urls = (try? fm.contentsOfDirectory(at: removedDir, includingPropertiesForKeys: nil, options: [])) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var out: [String: Tombstone] = [:]
        for url in urls {
            var fileName = url.lastPathComponent
            if fileName.hasPrefix(".") {
                guard fileName.hasSuffix(".icloud") else { continue }
                fileName = String(fileName.dropFirst().dropLast(".icloud".count))
                try? fm.startDownloadingUbiquitousItem(at: removedDir.appendingPathComponent(fileName))
                // The name alone is enough to act on. An unknown date never lets a local copy override it.
                if fileName.hasSuffix(".json") {
                    out[String(fileName.dropLast(5))] = Tombstone(removedAt: .distantFuture, by: "another Mac")
                }
                continue
            }
            guard fileName.hasSuffix(".json") else { continue }
            let name = String(fileName.dropLast(5))
            if let data = try? Data(contentsOf: url), let t = try? decoder.decode(Tombstone.self, from: data) {
                out[name] = t
            } else {
                out[name] = Tombstone(removedAt: .distantFuture, by: "another Mac")
            }
        }
        return out
    }

    private func writeTombstone(_ name: String) {
        try? fm.createDirectory(at: removedDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(Tombstone(removedAt: Date(), by: deviceName)) {
            try? data.write(to: removedDir.appendingPathComponent(name + ".json"), options: .atomic)
        }
    }

    private func writeHeartbeat(_ info: DeviceInfo) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(info) {
            try? data.write(to: devicesDir.appendingPathComponent(deviceID + ".json"), options: .atomic)
        }
    }

    private func readDevices() -> [DeviceInfo] {
        let urls = (try? fm.contentsOfDirectory(at: devicesDir, includingPropertiesForKeys: nil, options: [])) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var out: [DeviceInfo] = []
        for url in urls {
            let fileName = url.lastPathComponent
            if fileName.hasPrefix(".") {
                if fileName.hasSuffix(".icloud") {
                    let real = String(fileName.dropFirst().dropLast(".icloud".count))
                    try? fm.startDownloadingUbiquitousItem(at: devicesDir.appendingPathComponent(real))
                }
                continue
            }
            guard fileName.hasSuffix(".json"),
                  let data = try? Data(contentsOf: url),
                  let info = try? decoder.decode(DeviceInfo.self, from: data) else { continue }
            out.append(info)
        }
        return out.sorted { a, b in
            if a.id == deviceID { return false }
            if b.id == deviceID { return true }
            return a.name < b.name
        }
    }

    // MARK: Helpers

    var thisDeviceID: String { deviceID }

    private func saveState() {
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    /// Copies through a temporary file so a half written font is never visible.
    private func copyReplacing(_ source: URL, to destination: URL) throws {
        let temp = destination.deletingLastPathComponent()
            .appendingPathComponent(".fontloop-\(UUID().uuidString)-\(destination.lastPathComponent)")
        try fm.copyItem(at: source, to: temp)
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: temp)
        } else {
            try fm.moveItem(at: temp, to: destination)
        }
    }

    private func hash(_ url: URL) -> String? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize,
              let modified = values.contentModificationDate else { return nil }
        if let cached = hashCache[url.path], cached.size == size, cached.modified == modified {
            return cached.hash
        }
        guard let data = try? Data(contentsOf: url) else { return nil }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        hashCache[url.path] = (size, modified, digest)
        return digest
    }

    private func modificationDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private func signature(of files: [String: URL]) -> Int {
        var hasher = Hasher()
        for name in files.keys.sorted() {
            hasher.combine(name)
            hasher.combine(modificationDate(files[name]!))
        }
        return hasher.finalize()
    }

    private static func hardwareModel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }
}
