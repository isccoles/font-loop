import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

enum AppSection: String, CaseIterable, Identifiable {
    case library, recent, fixer, duplicates, remove
    var id: String { rawValue }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct ToastMessage: Identifiable {
    let id = UUID()
    let text: String
    let undoItems: [RemovedItem]
}

@MainActor
final class AppState: ObservableObject {

    // MARK: Paths

    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    static var userFontsURL: URL { home.appendingPathComponent("Library/Fonts", isDirectory: true) }
    static var iCloudDriveURL: URL { home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true) }
    static var supportURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Font Loop", isDirectory: true)
    }
    static var iCloudAvailable: Bool { FileManager.default.fileExists(atPath: iCloudDriveURL.path) }

    /// Set once per launch so the window only follows "open at launch" the first time it appears.
    static var launchHandled = false

    // MARK: Library

    @Published var section: AppSection = .library
    @Published private(set) var families: [FontFamily] = []
    @Published private(set) var plans: [FixPlan] = []
    @Published private(set) var fixedRecords: [FixRecord] = []
    @Published private(set) var duplicates: [DuplicateGroup] = []
    @Published private(set) var removedItems: [RemovedItem] = []
    @Published private(set) var activity: [ActivityItem] = []
    @Published private(set) var snapshot = SyncSnapshot()
    @Published private(set) var isScanning = false
    @Published var toast: ToastMessage?
    @Published var alertMessage: String?

    // MARK: Preview

    @Published var previewText = "Sphinx of black quartz, judge my vow"
    @Published var previewSize: Double = 104
    @Published var selectedFamilyID: String?
    @Published var selectedFaceID: String?
    @Published var searchText = ""
    @Published var category: FontCategory = .all

    // MARK: Settings

    @Published var appearance: AppearanceMode { didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) } }
    @Published var syncEnabled: Bool { didSet { defaults.set(syncEnabled, forKey: Keys.syncEnabled); pushConfig() } }
    @Published var autoAddLocal: Bool { didSet { defaults.set(autoAddLocal, forKey: Keys.autoAdd); pushConfig() } }
    @Published var autoFixOnAdd: Bool { didSet { defaults.set(autoFixOnAdd, forKey: Keys.autoFix) } }
    @Published var customLibraryPath: String? { didSet { defaults.set(customLibraryPath, forKey: Keys.libraryPath); pushConfig() } }
    @Published var windowOpacity: Double { didSet { defaults.set(windowOpacity, forKey: Keys.opacity) } }
    @Published var openWindowAtLaunch: Bool { didSet { defaults.set(openWindowAtLaunch, forKey: Keys.openAtLaunch) } }
    @Published var alwaysShowInDock: Bool { didSet { defaults.set(alwaysShowInDock, forKey: Keys.dock); applyDockPolicy(windowOpen: isMainWindowOpen) } }
    @Published var hasOnboarded: Bool { didSet { defaults.set(hasOnboarded, forKey: Keys.onboarded) } }
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled

    var isMainWindowOpen = false

    private enum Keys {
        static let appearance = "appearance", syncEnabled = "syncEnabled", autoAdd = "autoAddLocal"
        static let autoFix = "autoFixOnAdd", libraryPath = "libraryPath", opacity = "windowOpacity"
        static let openAtLaunch = "openWindowAtLaunch", dock = "alwaysShowInDock", onboarded = "hasOnboarded"
    }

    private let defaults = UserDefaults.standard
    private let removedStore: RemovedStore
    private let engine: SyncEngine
    private var needsRescan = false

    var libraryRootURL: URL {
        if let path = customLibraryPath, !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return Self.iCloudDriveURL.appendingPathComponent("Font Loop", isDirectory: true)
    }

    var libraryLocationName: String {
        customLibraryPath == nil ? "iCloud Drive › Font Loop" : libraryRootURL.path.replacingOccurrences(of: Self.home.path, with: "~")
    }

    init() {
        let d = UserDefaults.standard
        let enabled = d.object(forKey: Keys.syncEnabled) as? Bool ?? false
        let autoAdd = d.object(forKey: Keys.autoAdd) as? Bool ?? true
        let path = d.string(forKey: Keys.libraryPath)
        appearance = AppearanceMode(rawValue: d.string(forKey: Keys.appearance) ?? "") ?? .system
        syncEnabled = enabled
        autoAddLocal = autoAdd
        autoFixOnAdd = d.object(forKey: Keys.autoFix) as? Bool ?? true
        customLibraryPath = path
        windowOpacity = d.object(forKey: Keys.opacity) as? Double ?? 0.72
        openWindowAtLaunch = d.object(forKey: Keys.openAtLaunch) as? Bool ?? true
        alwaysShowInDock = d.object(forKey: Keys.dock) as? Bool ?? false
        hasOnboarded = d.bool(forKey: Keys.onboarded)

        let store = RemovedStore(dir: Self.supportURL.appendingPathComponent("Recently Removed", isDirectory: true))
        store.purge()
        removedStore = store

        let root: URL
        if let path, !path.isEmpty {
            root = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            root = Self.iCloudDriveURL.appendingPathComponent("Font Loop", isDirectory: true)
        }
        engine = SyncEngine(
            userFonts: Self.userFontsURL,
            supportDir: Self.supportURL,
            removedStore: store,
            config: .init(enabled: enabled, root: root, autoAdd: autoAdd)
        )
        removedItems = store.items()

        engine.onUpdate = { [weak self] snapshot, events in
            guard let self else { return }
            Task { @MainActor in
                self.handle(snapshot: snapshot, events: events)
            }
        }
        engine.start()
        refresh()
    }

    // MARK: Derived data

    var visibleFamilies: [FontFamily] {
        var list = families
        if section == .recent {
            let cutoff = Date().addingTimeInterval(-30 * 86_400)
            list = list.filter { $0.added > cutoff }.sorted { $0.added > $1.added }
        }
        if category != .all { list = list.filter { $0.category == category } }
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            list = list.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }
        return list
    }

    var recentCount: Int {
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        return families.filter { $0.added > cutoff }.count
    }

    var fontCount: Int { families.reduce(0) { $0 + $1.faces.count } }

    var selectedFamily: FontFamily? {
        families.first { $0.id == selectedFamilyID } ?? families.first
    }

    var selectedFace: FontFace? {
        guard let family = selectedFamily else { return nil }
        return family.faces.first { $0.id == selectedFaceID } ?? family.primaryFace
    }

    func badge(for family: FontFamily) -> SyncBadge {
        guard syncEnabled else { return .paused }
        let names = family.fileNames
        if names.isSubset(of: snapshot.libraryNames) { return .allMacs }
        if !names.isDisjoint(with: snapshot.excluded) { return .thisMacOnly }
        if !names.isDisjoint(with: snapshot.pending) { return .syncing }
        return autoAddLocal ? .syncing : .thisMacOnly
    }

    var statusLine: String {
        if !syncEnabled { return "Sync paused" }
        if let error = snapshot.error { return error }
        if !snapshot.pending.isEmpty {
            let n = snapshot.pending.count
            return "Downloading \(n) font\(n == 1 ? "" : "s") from iCloud"
        }
        let macs = max(snapshot.devices.count, 1)
        return "Syncing \(macs) Mac\(macs == 1 ? "" : "s") · \(libraryLocationName.hasPrefix("iCloud") ? "iCloud Drive" : "custom folder")"
    }

    var lastSyncText: String {
        guard let date = snapshot.lastSync else { return syncEnabled ? "Not synced yet" : "Sync paused" }
        return "synced " + RelativeDateTimeFormatter().localizedString(for: date, relativeTo: Date())
    }

    // MARK: Engine

    private func pushConfig() {
        engine.update(config: .init(enabled: syncEnabled, root: libraryRootURL, autoAdd: autoAddLocal))
    }

    private func handle(snapshot new: SyncSnapshot, events: [ActivityItem]) {
        let localChanged = new.localSignature != snapshot.localSignature
        snapshot = new
        if !events.isEmpty {
            activity.insert(contentsOf: events.reversed(), at: 0)
            if activity.count > 60 { activity.removeLast(activity.count - 60) }
        }
        removedItems = removedStore.items()
        if localChanged || !events.isEmpty { refresh() }
    }

    func syncNow() { engine.syncNow() }

    // MARK: Scanning

    func refresh() {
        if isScanning {
            needsRescan = true
            return
        }
        isScanning = true
        let userDir = Self.userFontsURL
        Task.detached(priority: .userInitiated) {
            let urls = FontScanner.fontFiles(in: userDir)
            let faces = urls.flatMap { FontScanner.faces(at: $0) }
            let families = FontScanner.families(from: faces)
            let plans = FamilyFixer.detect(urls: urls)
            let duplicates = DuplicateFinder.find(in: [userDir, URL(fileURLWithPath: "/Library/Fonts", isDirectory: true)])
            await MainActor.run {
                self.families = families
                self.plans = plans
                self.duplicates = duplicates
                if let id = self.selectedFamilyID, !families.contains(where: { $0.id == id }) {
                    self.selectedFamilyID = nil
                    self.selectedFaceID = nil
                }
                self.isScanning = false
                if self.needsRescan {
                    self.needsRescan = false
                    self.refresh()
                }
            }
        }
    }

    func select(_ family: FontFamily) {
        selectedFamilyID = family.id
        selectedFaceID = nil
    }

    // MARK: Adding fonts

    func presentAddFonts() {
        let panel = NSOpenPanel()
        panel.title = "Add Fonts"
        panel.prompt = "Add"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.font, .folder]
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        addFonts(panel.urls)
    }

    func addFonts(_ urls: [URL]) {
        var files: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                files.append(contentsOf: FontScanner.fontFilesRecursive(in: url))
            } else if FontFiles.isFont(url.lastPathComponent) {
                files.append(url)
            }
        }
        guard !files.isEmpty else {
            alertMessage = "No font files found. Font Loop installs .otf, .ttf and .ttc files."
            return
        }
        engine.install(files) { [weak self] installed, errors in
            guard let self else { return }
            if !installed.isEmpty {
                self.log(.added, "\(installed.count) font file\(installed.count == 1 ? "" : "s") added", "Installed on this Mac")
            }
            if self.autoFixOnAdd {
                let newPlans = FamilyFixer.detect(urls: installed)
                for plan in newPlans { self.applyFix(plan) }
            }
            if !errors.isEmpty, installed.isEmpty {
                self.alertMessage = errors.joined(separator: "\n")
            }
            self.refresh()
        }
    }

    // MARK: Family Fixer

    func applyFix(_ plan: FixPlan) {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backup = Self.supportURL
            .appendingPathComponent("Originals", isDirectory: true)
            .appendingPathComponent("\(plan.base) \(stamp)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
            var fixed: [(URL, Data)] = []
            for member in plan.members {
                let data = try FamilyFixer.rewrite(member, base: plan.base)
                fixed.append((member.url, data))
            }
            for member in plan.members {
                try FileManager.default.copyItem(at: member.url, to: backup.appendingPathComponent(member.url.lastPathComponent))
            }
            for (url, data) in fixed {
                try data.write(to: url, options: .atomic)
            }
            fixedRecords.insert(FixRecord(plan: plan, backupDir: backup, date: Date()), at: 0)
            log(.fixed, "\(plan.base) fixed", "\(plan.originalFamilies.count) families merged into 1")
            engine.syncNow()
            refresh()
        } catch {
            alertMessage = "Couldn't fix \(plan.base): \(error.localizedDescription)"
        }
    }

    func fixAll() {
        for plan in plans { applyFix(plan) }
    }

    func undoFix(_ record: FixRecord) {
        do {
            for member in record.plan.members {
                let original = record.backupDir.appendingPathComponent(member.url.lastPathComponent)
                let data = try Data(contentsOf: original)
                try data.write(to: member.url, options: .atomic)
            }
            fixedRecords.removeAll { $0.id == record.id }
            log(.restored, "\(record.plan.base) restored", "Original files put back")
            engine.syncNow()
            refresh()
        } catch {
            alertMessage = "Couldn't undo the fix: \(error.localizedDescription)"
        }
    }

    // MARK: Duplicates

    func resolve(_ group: DuplicateGroup, keeping keep: URL) {
        let others = group.copies.filter { $0.url != keep }
        let family = group.face?.family ?? group.displayName
        engine.remove(others.map { (url: $0.url, family: family) }, allMacs: false) { [weak self] items, errors in
            guard let self else { return }
            self.removedItems = self.removedStore.items()
            if !items.isEmpty {
                self.log(.removed, "\(group.displayName) cleaned up", "Removed \(items.count) extra cop\(items.count == 1 ? "y" : "ies")")
            }
            if !errors.isEmpty { self.alertMessage = errors.joined(separator: "\n") }
            self.refresh()
        }
    }

    // MARK: Removing

    func remove(_ families: [FontFamily], allMacs: Bool) {
        let files = families.flatMap { family in family.fileURLs.map { (url: $0, family: family.name) } }
        engine.remove(files, allMacs: allMacs) { [weak self] items, errors in
            guard let self else { return }
            self.removedItems = self.removedStore.items()
            if !items.isEmpty {
                let names = Set(items.map { $0.familyName })
                let label = names.count == 1 ? names.first! : "\(names.count) families"
                let scope = allMacs ? "all your Macs" : "this Mac"
                self.log(.removed, "\(label) removed", "From \(scope)")
                self.toast = ToastMessage(text: "Removed \(label) from \(scope)", undoItems: items)
            }
            if !errors.isEmpty { self.alertMessage = errors.joined(separator: "\n") }
            self.refresh()
        }
    }

    func restore(_ items: [RemovedItem]) {
        engine.restore(items) { [weak self] errors in
            guard let self else { return }
            self.removedItems = self.removedStore.items()
            if !errors.isEmpty {
                self.alertMessage = errors.joined(separator: "\n")
            } else {
                let names = Set(items.map { $0.familyName })
                self.log(.restored, "\(names.count == 1 ? names.first! : "\(names.count) families") restored", "Back on this Mac")
            }
            if self.toast?.undoItems == items { self.toast = nil }
            self.refresh()
        }
    }

    // MARK: Settings actions

    func chooseLibraryFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Library Folder"
        panel.message = "Pick a folder that syncs between your Macs, such as one in Dropbox or Google Drive."
        panel.prompt = "Use Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customLibraryPath = url.appendingPathComponent("Font Loop", isDirectory: true).path
    }

    func useICloudDrive() {
        customLibraryPath = nil
    }

    func revealLibrary() {
        let url = libraryRootURL
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            alertMessage = "Couldn't change the login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func applyDockPolicy(windowOpen: Bool) {
        isMainWindowOpen = windowOpen
        NSApp.setActivationPolicy(windowOpen || alwaysShowInDock ? .regular : .accessory)
        if windowOpen { NSApp.activate() }
    }

    private func log(_ kind: ActivityKind, _ title: String, _ detail: String) {
        activity.insert(ActivityItem(kind, title, detail), at: 0)
        if activity.count > 60 { activity.removeLast(activity.count - 60) }
    }
}
